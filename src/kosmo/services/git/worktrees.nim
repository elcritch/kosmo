## List, create, and remove the linked worktrees of a Git repository.

import std/[options, os, strutils]
import ./processes

const LocalBranchPrefix = "refs/heads/"

type
  GitWorktreeInfo* = object
    path*, head*, branch*: string
    detached*, bare*, locked*, prunable*: bool
    main*: bool ## The repository's main worktree, which Git cannot remove.
    current*: bool ## The worktree that contains the monitored root.

  GitWorktreeRequest* = object
    ## Check out `branch` in a new worktree at `path`. With `createBranch`,
    ## first create `branch` at `base`, or at `HEAD` when `base` is empty. An
    ## empty `path` selects `defaultWorktreePath`.
    path*, branch*, base*: string
    createBranch*: bool

  GitWorktreeMove* = object ## Maps paths in one worktree to the same places in another.
    source*, target*: string
    worktrees: seq[string] ## Every worktree of the repository.

proc canonicalPath*(path: string): string =
  ## Resolve links the way Git reports worktree paths. A missing file or folder
  ## keeps its name below its resolved parent.
  try:
    result = expandFilename(path)
  except OSError:
    result = normalizedPath(absolutePath(path))
    let parent = result.parentDir()
    if parent.len > 0 and parent != result:
      result = parent.canonicalPath() / result.lastPathPart()

func pathWithin*(path, directory: string): bool =
  ## Whether `path` is `directory` or below it, for two canonical paths.
  path == directory or (
    path.startsWith(directory) and
    (directory.endsWith(DirSep) or path[directory.len] == DirSep)
  )

proc initGitWorktreeMove*(
    worktrees: openArray[GitWorktreeInfo], target: string
): Option[GitWorktreeMove] =
  ## Plan a move from the current worktree to `target`, or none when either is
  ## unknown or they are the same.
  var move = GitWorktreeMove(target: canonicalPath(target))
  for worktree in worktrees:
    let path = canonicalPath(worktree.path)
    move.worktrees.add path
    if worktree.current:
      move.source = path
  if move.source.len > 0 and move.source != move.target and move.target in move.worktrees:
    result = some(move)

func owner(move: GitWorktreeMove, path: string): string =
  ## The innermost worktree holding a canonical path. One may contain others.
  for worktree in move.worktrees:
    if worktree.len > result.len and path.pathWithin(worktree):
      result = worktree

proc inTarget*(move: GitWorktreeMove, path: string): bool =
  ## Whether the target worktree already holds `path`.
  move.owner(canonicalPath(path)) == move.target

proc counterpart*(move: GitWorktreeMove, path: string): Option[string] =
  ## Where `path` is in the target worktree, or none when it is outside the
  ## source worktree. The result may not exist.
  let full =
    if dirExists(path):
      canonicalPath(path)
    else:
      # A linked file keeps its own name rather than its target's.
      canonicalPath(path.parentDir()) / path.lastPathPart()
  if move.owner(full) == move.source:
    result = some(move.target / full[move.source.len .. ^1])

func worktreeBranchSuffix(branch: string): string =
  for character in branch:
    result.add(if character in {'/', '\\', ':', ' '}: '-' else: character)

func defaultWorktreePath*(mainWorktree, branch: string): string =
  ## Place a branch's worktree beside the main worktree, as `<repo>-<branch>`.
  mainWorktree.parentDir() /
    (mainWorktree.lastPathPart() & "-" & branch.worktreeBranchSuffix())

proc parseGitWorktreeList*(output: string, currentPath = ""): seq[GitWorktreeInfo] =
  ## Parse `git worktree list --porcelain -z` records.
  var worktree: GitWorktreeInfo
  for field in output.split('\0'):
    if field.len == 0:
      if worktree.path.len > 0:
        worktree.main = result.len == 0
        worktree.current = worktree.path == currentPath
        result.add worktree
      worktree = GitWorktreeInfo()
      continue
    let
      separator = field.find(' ')
      key =
        if separator < 0:
          field
        else:
          field[0 ..< separator]
      value =
        if separator < 0:
          ""
        else:
          field[separator + 1 .. ^1]
    case key
    of "worktree":
      worktree.path = value
    of "HEAD":
      worktree.head = value
    of "branch":
      worktree.branch =
        if value.startsWith(LocalBranchPrefix):
          value[LocalBranchPrefix.len .. ^1]
        else:
          value
    of "detached":
      worktree.detached = true
    of "bare":
      worktree.bare = true
    of "locked":
      worktree.locked = true
    of "prunable":
      worktree.prunable = true
    else:
      discard

proc readGitWorktrees*(root: string, currentPath = ""): seq[GitWorktreeInfo] =
  ## List worktrees; older Git builds without `-z` support report none.
  let response = runGitCommand(root, ["worktree", "list", "--porcelain", "-z"])
  if response.exitCode == 0:
    result = parseGitWorktreeList(response.output, currentPath)

proc localBranchExists(root, branch: string): bool =
  let reference = LocalBranchPrefix & branch
  runGitCommand(root, ["check-ref-format", reference]).exitCode == 0 and
    runGitCommand(root, ["show-ref", "--verify", "--quiet", reference]).exitCode == 0

proc failure(message: string): GitCommandResult =
  GitCommandResult(exitCode: 1, output: message)

proc createGitWorktree*(root: string, request: GitWorktreeRequest): GitCommandResult =
  if request.branch.len == 0 or
      runGitCommand(root, ["check-ref-format", "--branch", request.branch]).exitCode != 0:
    return failure("“" & request.branch & "” is not a valid branch name.")
  if request.createBranch == root.localBranchExists(request.branch):
    return
      if request.createBranch:
        failure("A local branch named " & request.branch & " already exists.")
      else:
        failure("The selected local branch no longer exists.")
  let worktrees = readGitWorktrees(root)
  for worktree in worktrees:
    if worktree.branch == request.branch:
      return
        failure(request.branch & " is already checked out in " & worktree.path & ".")
  var path = request.path
  if path.len == 0:
    if worktrees.len == 0:
      return failure("Git did not report the repository's main worktree.")
    path = defaultWorktreePath(worktrees[0].path, request.branch)
  path = absolutePath(path, root)
  # A full ref name would detach HEAD, so name local branches by their short name.
  var arguments = @["worktree", "add"]
  if request.createBranch:
    arguments.add ["-b", request.branch, "--", path]
    if request.base.len > 0:
      arguments.add request.base
  else:
    arguments.add ["--", path, request.branch]
  result = runGitCommand(root, arguments, timeoutMilliseconds = 120_000)
  if result.exitCode == 0:
    result.output = path

proc removeGitWorktree*(
    root: string, requested: GitWorktreeInfo, force: bool
): GitCommandResult =
  ## Revalidate that `requested` is still a removable linked worktree first.
  let currentPath = runGitCommand(root, ["rev-parse", "--show-toplevel"]).output.strip()
  for worktree in readGitWorktrees(root, currentPath):
    if worktree.path != requested.path:
      continue
    if worktree.main:
      return failure("Git cannot remove the repository's main worktree.")
    if worktree.current:
      return failure("The worktree contains the open folder.")
    if worktree.head != requested.head or worktree.branch != requested.branch:
      return failure("The worktree changed since the menu was opened.")
    var arguments = @["worktree", "remove"]
    if force:
      arguments.add "--force"
    arguments.add ["--", worktree.path]
    return runGitCommand(root, arguments, timeoutMilliseconds = 120_000)
  failure("The worktree no longer exists.")
