## Dmon invalidation delivered on the GUI thread. Callbacks touch only a locked
## inbox, never GUI objects or dmon's watch list (callbacks can hold its lock).

import std/[algorithm, exitprocs, locks, monotimes, os, strutils, tables, times]
import chronicles
import dmon
import sigils/[core, threadProxies, threads]
import merenda/foundation/[backgroundworkers, timerthreads]
import ./workspacechanges

const DefaultWorkspaceReconciliationInterval* = initDuration(minutes = 2)

type
  WorkspaceChanges = object
    rescan: bool
    paths: seq[string]

  WatchRegistration = object
    handles: Table[string, WatchId]
    changed: bool
    reasons, unwatched, errors: seq[string]
    activeCount: int

  WorkspaceWatchFilter = ref object of AgentActor
  WorkspaceWatchTicker = ref object of AgentActor
  WorkspaceWatch* = ref object of Agent
    token: uint
    roots: seq[string]
    folders: seq[string]
    metadata: seq[string]
    directories: seq[string]
    watches: seq[WatchId]
    handles: Table[string, WatchId]
    timer: SigilTimer
    ticker: AgentProxy[WorkspaceWatchTicker]
    filter: AgentProxy[WorkspaceWatchFilter]
    filtering: bool
    active: bool
    fallback: bool
    nativeReady: bool
    when defined(macosx):
      registrationPending: bool
    elapsed: int
    reconciliationInterval: Duration
    lastReconciledMonoTime: MonoTime
    lastReconciledTime: Time
    reconciliationPending: bool

var
  watchUsers: int
  ownsDmon: bool
  nextToken: uint
  inboxLock: Lock
  inbox: Table[uint, WorkspaceChanges]

initLock(inboxLock)

proc startWatchBackend() =
  ## Start dmon without losing its one-shot readiness signal. The upstream
  ## helper creates the thread before entering the condition wait, allowing a
  ## fast monitor thread to signal before the caller is waiting and deadlock
  ## application startup. Holding the mutex across thread creation makes the
  ## wait-and-signal handoff deterministic.
  withLock dmonInst.threadLock:
    createThread(dmonInst.threadHandle, monitorThread)
    wait(dmonInst.threadSem, dmonInst.threadLock)
  for index in 0 ..< dmonInst.freeList.len:
    dmonInst.freeList[index] = dmonInst.freeList.len - index - 1
  dmonInst.initialized = true

proc didChange(
    watchId: WatchId,
    action: DmonAction,
    rootDir, filepath, oldfilepath: string,
    userData: pointer,
) =
  # Some backends can finish a callback after unwatch. Tokens are never reused;
  # removing the inbox makes late notifications harmless without dangling pointers.
  let token = cast[uint](userData)
  withLock inboxLock:
    if token in inbox:
      var changes = addr inbox[token]
      for relative in [filepath, oldfilepath]:
        if relative.len > 0 and not changes[].rescan:
          let path = normalizedPath(absolutePath(relative, rootDir))
          if path notin changes[].paths:
            if changes[].paths.len < 1024:
              changes[].paths.add path
            else:
              changes[] = WorkspaceChanges(rescan: true)
      if filepath.len == 0:
        changes[] = WorkspaceChanges(rescan: true)

proc registerDirectories(
    token: uint, directories: seq[string], handles: var Table[string, WatchId]
): WatchRegistration =
  var removed: seq[string]
  for directory, id in handles:
    if directory notin directories:
      unwatch(id)
      removed.add directory
  for directory in removed:
    handles.del(directory)
  result.changed = removed.len > 0
  when defined(linux):
    # dmon 0.5.0 concatenates absolute event paths when watching newly created
    # directories, asserting in its monitor thread. Do not crash the application.
    if directories.len > 0:
      result.reasons.add "Linux native backend disabled"
      result.unwatched = directories
  else:
    let flags: set[WatchFlags] =
      when defined(macosx):
        {WatchFlags.Recursive}
      else:
        {}
    for directory in directories:
      if directory in handles:
        continue
      var reason: string
      if not dirExists(directory):
        reason = "directory does not exist"
      elif dmonInst.numWatches >= dmonInst.watches.len:
        reason = "process-wide watch limit"
      else:
        try:
          handles[directory] =
            dmon.watch(directory, didChange, flags, cast[pointer](token))
          result.changed = true
          continue
        except CatchableError as error:
          reason = "native registration failed"
          result.errors.add error.msg
      if reason notin result.reasons:
        result.reasons.add reason
      result.unwatched.add directory
  result.handles = handles
  result.activeCount = dmonInst.numWatches

proc applyRegistration(watch: WorkspaceWatch, registration: sink WatchRegistration) =
  let wasFallback = watch.fallback
  watch.fallback = registration.unwatched.len > 0
  watch.handles = move registration.handles
  watch.watches.setLen(0)
  for id in watch.handles.values:
    watch.watches.add id
  if watch.fallback and (not wasFallback or registration.changed):
    warn "Workspace watcher using periodic fallback",
      roots = watch.roots,
      reasons = registration.reasons,
      paths = registration.unwatched,
      errors = registration.errors,
      requestedNativeWatches = watch.handles.len + registration.unwatched.len,
      activeNativeWatches = registration.activeCount,
      nativeWatchLimit = dmonInst.watches.len
  elif wasFallback and not watch.fallback:
    info "Workspace watcher registered all native paths", roots = watch.roots
  if registration.changed:
    withLock inboxLock:
      inbox[watch.token] = WorkspaceChanges(rescan: true)

when defined(macosx):
  # dmon holds its mutex across CFRunLoopRunInMode for up to 500 ms. Serialize
  # all watch/unwatch calls on one thread. Never take that mutex under inboxLock:
  # dmon delivers callbacks with its own mutex held.
  var
    registrar: Thread[void]
    registrarStarted, registrarStopping: bool
    registrationReady: Cond
    pendingRegistrations: OrderedTable[uint, seq[string]]
    completedRegistrations: Table[uint, WatchRegistration]

  proc registrationLoop() {.thread.} =
    {.cast(gcsafe).}:
      var subscriptions: Table[uint, Table[string, WatchId]]
      while true:
        var
          token: uint
          directories: seq[string]
        withLock inboxLock:
          while pendingRegistrations.len == 0 and not registrarStopping:
            wait(registrationReady, inboxLock)
          if registrarStopping:
            return
          for key in pendingRegistrations.keys:
            token = key
            break
          discard pendingRegistrations.pop(token, directories)

        var registration = registerDirectories(
          token, directories, subscriptions.mgetOrPut(token, initTable[string, WatchId]())
        )
        if directories.len == 0:
          subscriptions.del(token)
        withLock inboxLock:
          # Replaced and closed requests still own their native handles here.
          # The next request reconciles them, even if the GUI never polls again.
          if token in inbox and token notin pendingRegistrations:
            completedRegistrations[token] = move registration

  proc queueRegistration(token: uint, directories: sink seq[string]) =
    withLock inboxLock:
      completedRegistrations.del(token)
      pendingRegistrations[token] = move directories
      signal(registrationReady)

proc stopWatchBackend() {.noconv.} =
  when defined(macosx):
    if registrarStarted:
      withLock inboxLock:
        registrarStopping = true
        signal(registrationReady)
      joinThread(registrar)
      deinitCond(registrationReady)
      registrarStarted = false
  if ownsDmon and dmonInst.initialized:
    deinitDmon()
    ownsDmon = false

proc nativeWatchesReady(watch: WorkspaceWatch): bool =
  ## macOS creates FSEvents streams synchronously but schedules and starts them
  ## later on dmon's monitor thread. Other supported backends finish
  ## registration before `watch` returns (or use our polling fallback).
  if watch.nativeReady:
    return true
  when defined(macosx):
    if watch.registrationPending:
      var registration: WatchRegistration
      withLock inboxLock:
        if not completedRegistrations.pop(watch.token, registration):
          return
      watch.registrationPending = false
      watch.applyRegistration(move registration)
    if not dmonInst.initialized:
      return
    # The backend holds this mutex while its CoreFoundation loop polls for up
    # to half a second. Never make the GUI timer wait for it.
    if not tryAcquire(dmonInst.threadLock):
      return
    defer:
      release(dmonInst.threadLock)
    var failedDirectories: seq[string]
    block:
      for id in watch.watches:
        let index = int(uint32(id)) - 1
        if index < 0 or index >= dmonInst.watches.len or dmonInst.watches[index].isNil or
            not dmonInst.watches[index].init:
          return
        if not dmonInst.watches[index].started:
          failedDirectories.add dmonInst.watches[index].rootDirUnmod
    if failedDirectories.len > 0:
      watch.fallback = true
      warn "Workspace watcher using periodic fallback after FSEvents startup failure",
        roots = watch.roots, paths = failedDirectories
  watch.nativeReady = true
  result = true

proc workspaceWatchChanged*(watch: WorkspaceWatch) {.signal.}
proc workspaceWatchIgnoredChange*(watch: WorkspaceWatch) {.signal.}
proc workspaceWatchPulse*(watch: WorkspaceWatch) {.signal.}
proc pulsed(ticker: WorkspaceWatchTicker) {.signal.}
proc pulse(ticker: WorkspaceWatchTicker) {.slot.} =
  emit ticker.pulsed()

proc setRoots*(
  watch: WorkspaceWatch, roots: openArray[string], folders: openArray[string] = []
)

proc filterChanges(
  worker: AgentProxy[WorkspaceWatchFilter],
  paths: seq[string],
  roots: seq[string],
  metadata: seq[string],
) {.signal.}

proc changesFiltered(worker: WorkspaceWatchFilter, relevant: bool) {.signal.}

proc filterChanges(
    worker: WorkspaceWatchFilter,
    paths: seq[string],
    roots: seq[string],
    metadata: seq[string],
) {.slot.} =
  emit worker.changesFiltered(hasRelevantRepositoryChanges(paths, roots, metadata))

proc notifyChanged(watch: WorkspaceWatch) =
  # A .git file can appear or change targets after the project was opened.
  watch.setRoots(watch.roots, watch.folders)
  emit watch.workspaceWatchChanged()

proc changesFiltered(watch: WorkspaceWatch, relevant: bool) {.slot.} =
  watch.filtering = false
  if watch.active:
    if relevant:
      watch.notifyChanged()
    else:
      emit watch.workspaceWatchIgnoredChange()

proc deliver(watch: WorkspaceWatch) {.slot.} =
  if not watch.active:
    return
  watch.elapsed = min(watch.elapsed + 1, 30)
  let watchesReady = watch.nativeWatchesReady()
  var changes: WorkspaceChanges
  if watchesReady and not watch.filtering:
    withLock inboxLock:
      # Keep setup and native events queued until the backend is listening and
      # the previous batch has finished filtering on the worker.
      changes = move inbox[watch.token]
      inbox[watch.token] = WorkspaceChanges()
  # A timer drains notifications, not the filesystem. Fall back only when
  # native coverage cannot be established (including dmon's Linux recursion bug).
  let
    reconciliationInterval = watch.reconciliationInterval
    reconciliationDue =
      not watch.reconciliationPending and reconciliationInterval.inNanoseconds > 0 and (
        getMonoTime() - watch.lastReconciledMonoTime >= reconciliationInterval or
        getTime() - watch.lastReconciledTime >= reconciliationInterval
      )
  if changes.rescan or reconciliationDue or (watch.fallback and watch.elapsed >= 30):
    watch.elapsed = 0
    if reconciliationDue:
      watch.reconciliationPending = true
    watch.notifyChanged()
  elif changes.paths.len > 0:
    watch.elapsed = 0
    watch.filtering = true
    emit watch.filter.filterChanges(changes.paths, watch.roots, watch.metadata)
  emit watch.workspaceWatchPulse()

proc metadataDirectories(root: string): seq[string] =
  var current = root
  while current.len > 0:
    let marker = current / ".git"
    var gitDir: string
    if dirExists(marker):
      gitDir = marker
    elif fileExists(marker):
      try:
        let content = readFile(marker).strip()
        if content.startsWith("gitdir: "):
          gitDir = normalizedPath(absolutePath(content[8 ..^ 1], current))
      except OSError, IOError:
        discard
    if gitDir.len > 0:
      result.add gitDir
      if fileExists(gitDir / "commondir"):
        try:
          result.add normalizedPath(
            absolutePath(readFile(gitDir / "commondir").strip(), gitDir)
          )
        except OSError, IOError:
          discard
      return
    let parent = current.parentDir()
    if parent == current:
      return
    current = parent

proc watchedMetadataDirectories(root: string): seq[string] =
  for metadata in metadataDirectories(root):
    if metadata notin result:
      result.add metadata
    # HEAD/index live directly in the Git directory. Shallow backends need
    # separate refs watches; FSEvents consolidates these into the parent stream.
    var pending = @[metadata / "refs"]
    var visited: int
    while pending.len > 0 and result.len < 16 and visited < 64:
      let directory = pending.pop()
      if dirExists(directory):
        result.add directory
        try:
          for kind, path in walkDir(directory):
            if visited >= 64:
              break
            inc visited
            if kind == pcDir:
              pending.add path
        except OSError:
          discard

proc nativeWatchDirectories(directories: seq[string]): seq[string] =
  when defined(macosx):
    # FSEvents covers descendants without enumerating their contents. Register
    # each tree once rather than spending dmon's process-wide slots on children.
    # Resolve symlinks so a linked folder outside its parent keeps its own stream.
    var candidates: seq[tuple[path, resolved: string]]
    for path in directories:
      let resolved =
        try:
          expandFilename(path)
        except OSError:
          path
      candidates.add (path: path, resolved: resolved)
    candidates.sort(
      proc(a, b: tuple[path, resolved: string]): int =
        result = cmp(a.resolved, b.resolved)
        if result == 0:
          result = cmp(a.path, b.path)
    )
    var covered: seq[string]
    for candidate in candidates:
      var hasAncestor: bool
      for parent in covered:
        if candidate.resolved == parent or candidate.resolved.isRelativeTo(parent):
          hasAncestor = true
          break
      if not hasAncestor:
        covered.add candidate.resolved
        result.add candidate.path
  else:
    result = directories

proc setRoots*(
    watch: WorkspaceWatch, roots: openArray[string], folders: openArray[string] = []
) =
  ## Bound project and Git metadata coverage to 64 paths. macOS consolidates
  ## descendant paths into recursive FSEvents streams; other backends stay shallow.
  ## Filesystem roots are never watched.
  if not watch.active:
    return
  var
    directories: seq[string]
    metadataPaths: seq[string]
    uniqueRoots: seq[string]
  for root in roots:
    let path = normalizedPath(absolutePath(root))
    if path in uniqueRoots:
      continue
    uniqueRoots.add path
    if path.parentDir().len > 0 and path.parentDir() != path:
      if path notin directories and directories.len < 64:
        directories.add path
      for metadata in watchedMetadataDirectories(path):
        if metadata notin directories and directories.len < 64:
          directories.add metadata
          metadataPaths.add metadata
  for folder in folders:
    let path = normalizedPath(absolutePath(folder))
    if path.parentDir().len > 0 and path.parentDir() != path and path notin directories and
        directories.len < 64:
      directories.add path
  directories.sort()
  metadataPaths.sort()
  watch.roots = uniqueRoots
  watch.folders = @folders
  let
    nativeDirectories = nativeWatchDirectories(directories)
    coverageChanged =
      directories != watch.directories or metadataPaths != watch.metadata
  if not coverageChanged:
    when defined(macosx):
      if watch.registrationPending:
        return
    when defined(linux):
      return
    else:
      # Missing paths or exhausted global capacity may recover later. A failed
      # FSEvents start still has a handle and remains on the periodic fallback.
      if watch.handles.len == nativeDirectories.len:
        var registered = true
        for directory in nativeDirectories:
          if directory notin watch.handles:
            registered = false
            break
        if registered:
          return
  watch.metadata = metadataPaths
  watch.directories = directories
  watch.nativeReady = false
  if coverageChanged:
    withLock inboxLock:
      inbox[watch.token] = WorkspaceChanges(rescan: true)
  when defined(macosx):
    watch.registrationPending = true
    queueRegistration(watch.token, nativeDirectories)
  else:
    watch.applyRegistration(
      registerDirectories(watch.token, nativeDirectories, watch.handles)
    )

proc newWorkspaceWatch*(
    reconciliationInterval = DefaultWorkspaceReconciliationInterval
): WorkspaceWatch =
  ## Own a subscription; all lifecycle calls belong on the GUI thread.
  if watchUsers == 0 and not dmonInst.initialized:
    initDmon()
    startWatchBackend()
    ownsDmon = true
    # Keep dmon's global backend at application lifetime, like the worker pool.
    # Windows only own watches, avoiding backend reinitialization on every close.
    addExitProc(stopWatchBackend)
  when defined(macosx):
    if not registrarStarted:
      initCond(registrationReady)
      createThread(registrar, registrationLoop)
      registrarStarted = true
      if not ownsDmon:
        addExitProc(stopWatchBackend)
  inc watchUsers
  inc nextToken
  result = WorkspaceWatch(
    active: true,
    token: nextToken,
    reconciliationInterval: reconciliationInterval,
    lastReconciledMonoTime: getMonoTime(),
    lastReconciledTime: getTime(),
  )
  withLock inboxLock:
    inbox[result.token] = WorkspaceChanges(rescan: true)
  var filter = WorkspaceWatchFilter()
  result.filter = filter.moveToThread(backgroundWorkerPool())
  connectThreaded(result.filter, filterChanges, result.filter, filterChanges)
  connectThreaded(
    result.filter, changesFiltered, result, WorkspaceWatch.changesFiltered()
  )
  let timerThread = backgroundTimerThread()
  var ticker = WorkspaceWatchTicker()
  result.ticker = ticker.moveToThread(timerThread)
  result.timer = newSigilTimer(initDuration(milliseconds = 100))
  connectThreaded(result.timer, timeout, result.ticker, WorkspaceWatchTicker.pulse())
  connectThreaded(result.ticker, pulsed, result, WorkspaceWatch.deliver())
  result.timer.start(timerThread)

proc usesPollingFallback*(watch: WorkspaceWatch): bool =
  watch.fallback

proc markReconciled*(watch: WorkspaceWatch) =
  ## Restart the backup deadline after a full workspace snapshot was accepted.
  if not watch.isNil and watch.active:
    watch.lastReconciledMonoTime = getMonoTime()
    watch.lastReconciledTime = getTime()
    watch.reconciliationPending = false

proc close*(watch: WorkspaceWatch) =
  if watch.isNil or not watch.active:
    return
  watch.active = false
  watch.timer.cancel(backgroundTimerThread())
  withLock inboxLock:
    inbox.del(watch.token)
  when defined(macosx):
    queueRegistration(watch.token, @[])
  else:
    for id in watch.watches:
      unwatch(id)
  watch.watches.setLen(0)
  watch.handles.clear()
  dec watchUsers
  watch.timer = nil
  watch.ticker = nil
  watch.filter = nil

type WatchBackendLifetime = object

proc `=destroy`(lifetime: WatchBackendLifetime) {.raises: [].} =
  # On a normal return ARC destroys module globals *before* exit hooks run.
  # Join both threads while their queues and dmon's event storage still exist.
  # Keep the idempotent exit hook for explicit quit() paths.
  stopWatchBackend()

var
  watchBackendLifetime {.used.}: WatchBackendLifetime
  workspaceWatchWorkerLifetime {.used.}: BackgroundWorkerLifetime
