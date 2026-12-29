import std/[options, os, strutils, tempfiles, unittest]

import merenda/nimkit
import merenda/nimkit/mainthread
import kosmo/services/git/[processes, status, worktrees]
import kosmo
import fixtures/ui

const Images = currentSourcePath().parentDir.parentDir.parentDir / "data"

proc git(root: string, arguments: varargs[string]) =
  let command = runGitCommand(
    root,
    @[
      "-c", "user.name=Tests", "-c", "user.email=tests@example.invalid", "-c",
      "commit.gpgsign=false",
    ] & @arguments,
  )
  if command.exitCode != 0:
    raise newException(IOError, command.output)

proc numbered(prefix: string): string =
  for line in 1 .. 60:
    result.add prefix & " line " & $line & "\n"

proc newRepository(directory: string): tuple[main, linked: string] =
  ## A repository whose linked worktree has its own version of every shared file,
  ## and lacks `src/extra.txt` and `only/here.txt`.
  let directory = canonicalPath(directory)
  result = (directory / "project", directory / "project-topic")
  createDir(result.main / "src")
  createDir(result.main / "only")
  git(result.main, "init", "-q", "-b", "main")
  writeFile(result.main / "src" / "shared.txt", numbered("main"))
  writeFile(result.main / "src" / "other.txt", "main other\n")
  writeFile(result.main / "notes.md", "# Main notes\n")
  copyFile(Images / "kosmo-icon.png", result.main / "icon.png")
  git(result.main, "add", ".")
  git(result.main, "commit", "-qm", "Initial")
  git(result.main, "worktree", "add", "-q", "-b", "topic", result.linked)
  writeFile(result.linked / "src" / "shared.txt", numbered("topic"))
  writeFile(result.linked / "src" / "other.txt", "topic other\n")
  writeFile(result.linked / "notes.md", "# Topic notes\n")
  writeFile(result.main / "src" / "extra.txt", "only in main\n")
  writeFile(result.main / "only" / "here.txt", "only in main\n")

proc reportGit(frontend: KosmoApplication) =
  ## Stand in for the Git service, which these tests leave off.
  for root in frontend.fileTree.rootPaths:
    let top = runGitCommand(root, ["rev-parse", "--show-toplevel"]).output.strip()
    var snapshot = GitStatusSnapshot(
      rootPath: root, isRepository: true, worktrees: readGitWorktrees(root, top)
    )
    for worktree in snapshot.worktrees:
      snapshot.branches.add worktree.branch
      if worktree.current:
        snapshot.branch = worktree.branch
    frontend.fileTree.applyGitStatus(snapshot)

proc chooseBranch(frontend: KosmoApplication, branch: string): bool =
  for item in frontend.fileBrowserPanel.branchButton.menu().items():
    if item.title == branch:
      return item.perform(nil)

proc paths(frontend: KosmoApplication): seq[string] =
  for tab in frontend.editorView.editor.tabs():
    if tab.filePath.isSome:
      result.add tab.filePath.get

proc open(app: Application, root: string): KosmoApplication =
  result = newKosmoApplication(app, root, monitorsGitStatus = false)
  app.addWindow(result.window)
  result.window.setContentView(result.contentView)
  result.contentView.layoutSubtreeIfNeeded()
  app.activateWindow(result.window)

suite "Kosmo worktree switching":
  test "choosing a worktree's branch moves the file tree and open files there":
    let directory = createTempDir("kosmo-worktree-switch-", "")
    let (main, linked) = newRepository(directory)
    let frontend = newApplication("Kosmo Worktrees").open(main)
    defer:
      frontend.close()
      removeDir(directory)
    let editor = frontend.editorView.editor
    frontend.fileTree.expandItem(main / "src")
    frontend.fileTree.expandItem(main / "only")
    require frontend.openPath(main / "src" / "shared.txt")
    require editor.revealLocation(30, 4)
    require frontend.openPath(main / "src" / "extra.txt")
    require frontend.openPath(main / "icon.png")
    frontend.fileTree.onOpenFile()(main / "src" / "other.txt", fodTemporary)
    require frontend.openPath(main / "src" / "shared.txt")
    let cursor = editor.bufferCursor()
    check cursor.line == 30
    require frontend.fileTree.selectItemWithIdentifier(main / "src" / "shared.txt")
    let titles = block:
      var titles: seq[string]
      for model in frontend.documentTabs.models():
        titles.add model.title
      titles
    frontend.reportGit()

    require frontend.chooseBranch("topic")
    check frontend.fileTree.rootPaths == @[linked]
    check frontend.window.title == "Kosmo • project-topic"
    check frontend.searchPanel.rootPaths == @[linked]
    check editor.workingDirectory() == linked
    check frontend.fileTree.isItemExpanded(linked)
    check frontend.fileTree.isItemExpanded(linked / "src")
    check linked / "only" notin frontend.fileTree.expandedItemIdentifiers()
    check frontend.fileTree.selectedItemIdentifier() == linked / "src" / "shared.txt"

    # A file the worktree lacks stays open from the old one.
    check frontend.paths() ==
      @[
        linked / "src" / "shared.txt",
        main / "src" / "extra.txt",
        linked / "src" / "other.txt",
      ]
    check frontend.statusLabel.text.startsWith("Switched to worktree project-topic")
    check "1 file is not in it" in frontend.statusLabel.text
    var movedTitles, tooltips: seq[string]
    for model in frontend.documentTabs.models():
      movedTitles.add model.title
      tooltips.add model.tooltip
    check movedTitles == titles
    check linked / "icon.png" in tooltips
    check main / "icon.png" notin tooltips

    # The selected file keeps its cursor and shows the worktree's text.
    check frontend.documentTabs.selectedItem().title == "shared.txt"
    check editor.bufferCursor() == cursor
    for tab in editor.tabs():
      if tab.title == "shared.txt":
        check tab.active
        check editor.bufferText(tab.id).get.startsWith("topic line 1\n")
      check tab.temporary == (tab.title == "other.txt")
    check readFile(main / "src" / "shared.txt") == numbered("main")

    # Switching back restores the original files.
    frontend.reportGit()
    require frontend.chooseBranch("main")
    check frontend.fileTree.rootPaths == @[main]
    check frontend.paths() ==
      @[
        main / "src" / "shared.txt",
        main / "src" / "extra.txt",
        main / "src" / "other.txt",
      ]
    check frontend.statusLabel.text.split("  ")[0] == "Switched to worktree project"

  test "every pane keeps its own cursor, Markdown mode, and tab selection":
    let directory = createTempDir("kosmo-worktree-panes-", "")
    let (main, linked) = newRepository(directory)
    let frontend = newApplication("Kosmo Worktree Panes").open(main)
    defer:
      frontend.close()
      removeDir(directory)
    let editor = frontend.editorView.editor
    require frontend.openPath(main / "notes.md")
    require frontend.openPath(main / "src" / "shared.txt")
    require editor.revealLocation(10, 0)
    require frontend.window.makeFirstResponder(frontend.editorView)
    # Split the pane, so both show the same file.
    require frontend.window.dispatchKeyDown(
      KeyEvent(key: keyW, keyCode: keyW.ord, modifiers: {kmControl})
    )
    require frontend.window.dispatchKeyDown(KeyEvent(key: keyV, keyCode: keyV.ord))
    require frontend.editorGroups().len == 2
    require editor.revealLocation(40, 0)
    let groups = frontend.editorGroups()
    frontend.reportGit()
    require frontend.chooseBranch("topic")
    check frontend.editorGroups() == groups
    check frontend.paths() == @[linked / "notes.md", linked / "src" / "shared.txt"]
    check editor.bufferCursor().line == 40
    for group in groups:
      check group.pane.documentTabs.selectedItem().title == "shared.txt"
    require frontend.window.makeFirstResponder(groups[0].editorView)
    groups[0].editorView.refresh()
    check editor.bufferCursor().line == 10

  test "an unsaved file stops the switch without changing anything":
    let directory = createTempDir("kosmo-worktree-unsaved-", "")
    let (main, _) = newRepository(directory)
    let app = newApplication("Kosmo Worktree Unsaved")
    let frontend = app.open(main)
    defer:
      frontend.close()
      removeDir(directory)
    require frontend.openPath(main / "src" / "shared.txt")
    require frontend.editorView.editor.handleTextInput("i")
    require frontend.editorView.editor.handleTextInput("unsaved ")
    require frontend.editorView.editor.tabs()[0].modified
    frontend.reportGit()
    var dialogs: seq[string]
    proc dismiss(): bool =
      let dialog = app.modalSession().window
      app.stopModal(PanelResponseCancel)
      dialogs.add dialog.title
      dialog.orderOut()

    scheduleMainThreadWork(dismiss)
    require frontend.chooseBranch("topic")
    check dialogs == @["Cannot switch worktree"]
    check frontend.fileTree.rootPaths == @[main]
    check frontend.paths() == @[main / "src" / "shared.txt"]
    check frontend.editorView.editor.tabs()[0].modified

  test "a project folder the worktree lacks becomes the worktree itself":
    let directory = createTempDir("kosmo-worktree-folders-", "")
    let (main, linked) = newRepository(directory)
    let unrelated = canonicalPath(directory) / "unrelated"
    createDir(unrelated)
    writeFile(unrelated / "keep.txt", "keep")
    let frontend = newApplication("Kosmo Worktree Folders").open(main / "src")
    defer:
      frontend.close()
      removeDir(directory)
    require frontend.openPath(unrelated)
    require frontend.openPath(main / "only")
    require frontend.openPath(unrelated / "keep.txt")
    frontend.fileTree.applyGitStatus(
      GitStatusSnapshot(
        rootPath: main / "src",
        isRepository: true,
        worktrees: readGitWorktrees(main, main),
      )
    )
    require frontend.switchWorktree(main / "src", linked)
    check frontend.fileTree.rootPaths == @[linked / "src", unrelated, linked]
    check frontend.paths() == @[unrelated / "keep.txt"]

  test "a worktree already open in the window is not opened twice":
    let directory = createTempDir("kosmo-worktree-open-", "")
    let (main, linked) = newRepository(directory)
    let app = newApplication("Kosmo Worktree Open")
    let frontend = app.open(main)
    defer:
      frontend.close()
      removeDir(directory)
    require frontend.openPath(linked)
    frontend.reportGit()
    var dialogs: int
    proc dismiss(): bool =
      let dialog = app.modalSession().window
      app.stopModal(PanelResponseCancel)
      inc dialogs
      dialog.orderOut()

    scheduleMainThreadWork(dismiss)
    check not frontend.switchWorktree(main, linked)
    check dialogs == 1
    check frontend.fileTree.rootPaths == @[main, linked]

  test "paths map between worktrees, even when one is stored inside another":
    let directory = canonicalPath(createTempDir("kosmo-worktree-paths-", ""))
    defer:
      removeDir(directory)
    let
      main = directory / "project"
      nested = main / ".worktrees" / "topic"
      sibling = directory / "project-two"
    for path in [main / "src", nested / "src", sibling]:
      createDir(path)
    writeFile(main / "src" / "a.txt", "")
    writeFile(nested / "src" / "a.txt", "")
    proc list(current: string): seq[GitWorktreeInfo] =
      for path in [main, nested, sibling]:
        result.add GitWorktreeInfo(
          path: path, main: path == main, current: path == current
        )

    let outward = initGitWorktreeMove(list(main), nested).get
    check outward.counterpart(main) == some(nested)
    check outward.counterpart(main / "src" / "a.txt") == some(nested / "src" / "a.txt")
    check outward.counterpart(main / "gone" / "b.txt") == some(
      nested / "gone" / "b.txt"
    )
    check outward.counterpart(nested / "src" / "a.txt").isNone
    check outward.counterpart(sibling / "a.txt").isNone
    # A folder outside every worktree whose name starts like one.
    check outward.counterpart(directory / "project-notes" / "a.txt").isNone
    check outward.inTarget(nested / "src")
    check not outward.inTarget(main)
    let inward = initGitWorktreeMove(list(nested), main).get
    check inward.counterpart(nested / "src" / "a.txt") == some(main / "src" / "a.txt")
    check inward.counterpart(main / "src" / "a.txt").isNone
    check inward.inTarget(main / "src")
    check not inward.inTarget(nested)
    check pathWithin(main, main)
    check pathWithin(main / "src", main)
    check not pathWithin(sibling, main)
    check initGitWorktreeMove(list(main), main).isNone
    check initGitWorktreeMove(list(""), main).isNone
    when defined(posix):
      createSymlink("a.txt", main / "src" / "link.txt")
      createSymlink(main, directory / "alias")
      check outward.counterpart(main / "src" / "link.txt") ==
        some(nested / "src" / "link.txt")
      check outward.counterpart(directory / "alias" / "src") == some(nested / "src")
