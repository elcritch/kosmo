## Move a window's folders and open files to another worktree of a repository.
## Included by `application_windows`.

type WorktreeTabMove = tuple[previous, replacement: KosmoBufferId]

proc replaceIdentifier(group: KosmoEditorGroup, previous, replacement: string) =
  ## Give a replacement tab the old tab's place, or drop the old tab when the
  ## pane already has the replacement.
  let index = group.tabOrder.find(previous)
  if index >= 0:
    if replacement in group.tabOrder:
      group.tabOrder.delete(index)
    else:
      group.tabOrder[index] = replacement
  if group.selectedTabIdentifier == previous:
    group.selectedTabIdentifier = replacement

proc replaceBuffer(group: KosmoEditorGroup, previous, replacement: KosmoBufferId) =
  ## Show `replacement` where the pane showed `previous`, with the same cursor,
  ## scroll position, and Markdown mode.
  let
    view = group.editorView
    index = view.bufferIds.find(previous)
  if index < 0:
    return
  if replacement in view.bufferIds:
    view.bufferIds.delete(index)
  else:
    view.bufferIds[index] = replacement
    let stateIndex = view.viewStateIndex(previous)
    if stateIndex >= 0:
      view.rememberViewState(
        replacement, view.viewStates[stateIndex].movedTo(replacement)
      )
    if view.markdownMode(previous) == kmmSyntax:
      view.markdownSyntaxBufferIds.add replacement
  if view.selectedBufferId == some(previous):
    view.selectedBufferId = some(replacement)
  group.replaceIdentifier(previous.tabIdentifier, replacement.tabIdentifier)
  view.removeViewState(previous)
  view.forgetMarkdownMode(previous)
  group.pane.removeMarkdownPreview(previous)
  view.lastTabs.setLen(0)

proc moveImageTabs(
    controller: KosmoDockController, move: gitstatus.GitWorktreeMove
): int =
  ## Point image tabs at the target worktree. Return how many it doesn't have.
  for group in controller.groups:
    var index = 0
    while index < group.documents.len:
      let document = group.documents[index]
      inc index
      if not (document.contentView of KosmoImageView):
        continue
      let path = move.counterpart(KosmoImageView(document.contentView).path)
      if path.isNone:
        continue
      if not fileExists(path.get):
        inc result
        continue
      let identifier = path.get.imageTabIdentifier()
      dec index
      if group.documentForIdentifier(identifier).isNil:
        let replacement = controller.newImageDocument(path.get)
        replacement.styleClasses = document.styleClasses
        group.documents[index] = replacement
        inc index
      else:
        group.documents.delete(index)
      group.replaceIdentifier(document.identifier, identifier)
      if group.pane.contentView == document.contentView:
        group.pane.setContentView(group.documentForIdentifier(identifier).contentView)
      discard document.close()
      group.editorView.lastTabs.setLen(0)

proc moveEditorTabs(
    controller: KosmoDockController, move: gitstatus.GitWorktreeMove
): int =
  ## Replace open files with the target worktree's versions. Return how many it
  ## doesn't have; those tabs stay on the old worktree.
  let
    editor = controller.editor
    projected = controller.projectedEditorView.target
  editor.dismissCompletionPopup()
  editor.dismissCommandLine()
  if not projected.isNil:
    projected.saveViewState()
  var moves: seq[WorktreeTabMove]
  for tab in editor.tabs():
    if tab.filePath.isNone:
      continue
    let path = move.counterpart(
      resolvedEditorFilePath(tab.filePath.get, editor.workingDirectory())
    )
    if path.isNone:
      continue
    let replacement = editor.loadReplacementTab(tab.id, path.get)
    if replacement.isNone:
      inc result
    elif replacement.get != tab.id:
      moves.add (tab.id, replacement.get)
  for (previous, replacement) in moves:
    for group in controller.groups:
      group.replaceBuffer(previous, replacement)
  # Show the replacement before closing the file it stands in for, so Moe never
  # falls back to an unrelated buffer.
  if not projected.isNil:
    projected.selectVisibleBuffer(projected.visibleTabs(editor.tabs()))
  for (previous, _) in moves:
    discard editor.closeTab(previous)

proc canSwitchWorktree(
    frontend: KosmoApplication, move: gitstatus.GitWorktreeMove
): bool =
  const title = "Cannot switch worktree"
  if not dirExists(move.target):
    frontend.showGitActionError(
      title, "The worktree folder at " & move.target & " is missing."
    )
    return
  for root in frontend.fileTree.rootPaths:
    if move.inTarget(root):
      frontend.showGitActionError(title, root & " is already open in this window.")
      return
  let editor = frontend.dockController.editor
  for tab in editor.tabs():
    if tab.modified and tab.filePath.isSome:
      let path = resolvedEditorFilePath(tab.filePath.get, editor.workingDirectory())
      if move.counterpart(path).isSome:
        frontend.showGitActionError(
          title, "Save or close unsaved changes to " & tab.title & " first."
        )
        return
  true

proc switchWorktree*(
    frontend: KosmoApplication, root, worktree: string
): bool {.discardable.} =
  ## Show the worktree at `worktree` in place of the one holding the project
  ## folder `root`: its folders in the file tree and its versions of the open
  ## files. Files it doesn't have stay open from the old worktree. Terminals,
  ## agents, and Git tabs also stay.
  if frontend.isNil or frontend.xClosed or frontend.fileTree.isNil or
      frontend.dockController.isNil:
    return
  let planned =
    gitstatus.initGitWorktreeMove(frontend.fileTree.gitWorktrees(root), worktree)
  if planned.isNone or not frontend.canSwitchWorktree(planned.get):
    return
  let
    move = planned.get
    controller = frontend.dockController
    editor = controller.editor
    roots = frontend.fileTree.rootPaths
    focused = controller.activePaneGroup()
    paneHadFocus =
      not focused.isNil and
      focused.window.firstResponder() == focused.preferredPaneResponder()
  proc relocate(path: string): Option[string] =
    result = move.counterpart(path)
    # A project folder the branch lacks becomes the worktree itself.
    if result.isSome and path in roots and not dirExists(result.get):
      result = some(move.target)

  if not frontend.fileTree.replaceRootPaths(relocate):
    return
  let missing = controller.moveEditorTabs(move) + controller.moveImageTabs(move)
  let directory = move.counterpart(editor.workingDirectory())
  if directory.isSome:
    editor.workingDirectory =
      if dirExists(directory.get): directory.get else: move.target
  frontend.updateProjectWindowTitle()
  frontend.syncStickyFolder()
  if not frontend.searchPanel.isNil:
    frontend.searchPanel.rootPaths = frontend.fileTree.rootPaths
  for group in controller.groups:
    group.editorView.refresh()
  if paneHadFocus:
    discard focused.window.makeFirstResponder(focused.preferredPaneResponder())
  var message = "Switched to worktree " & move.target.lastPathPart()
  if missing > 0:
    message.add ". " & $missing & (if missing == 1: " file is" else: " files are") &
      " not in it and stayed open from " & move.source.lastPathPart()
  editor.setHostMessage(message, warning = missing > 0)
  frontend.statusLabel.text = message
  result = true
