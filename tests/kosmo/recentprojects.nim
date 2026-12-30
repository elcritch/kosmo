import std/[options, os, sequtils, tempfiles, unittest]

import merenda/nimkit
import kosmo
import kosmo/recentprojects

proc recentMenu(app: Application): Menu =
  ## The submenu as it appears when the user opens it.
  for item in app.mainMenu()[1].submenu().items():
    if item.identifier() == KosmoRecentProjectsMenuIdentifier:
      result = item.submenu()
      result.open()
      result.close()

proc titles(menu: Menu): seq[string] =
  for item in menu.items():
    if not item.isSeparatorItem():
      result.add item.title()

suite "Kosmo recent projects":
  setup:
    let
      root = createTempDir("kosmo-recent-projects-", "").expandFilename()
      configPath = root / "config" / "config.json"
      historyPath = configPath.recentProjectsPath()
      alpha = root / "alpha"
      beta = root / "beta"
    defer:
      removeDir(root)
    for folder in [alpha, beta]:
      createDir(folder)

  test "history keeps the newest folders once each":
    var projects: seq[string]
    for index in 1 .. 40:
      projects.recordRecentProject(root / $index)
    projects.recordRecentProject(root / "35" & "/")
    check projects.len == 30
    check projects[0 .. 2] == @[root / "35", root / "40", root / "39"]
    check projects.count(root / "35") == 1

  test "history survives invalid files and skips missing folders":
    check loadRecentProjects(historyPath).len == 0
    createDir(historyPath.parentDir())
    for text in ["{", "3", "{\"a\": 1}", "[1, \"relative\", null]"]:
      writeFile(historyPath, text)
      check loadRecentProjects(historyPath).len == 0
    require [root / "gone", alpha].saveRecentProjects(historyPath)
    check loadRecentProjects(historyPath) == @[root / "gone", alpha]
    check loadRecentProjects(historyPath).availableRecentProjects() == @[alpha]
    check not [alpha].saveRecentProjects("")

  test "repeated folder names show their parent folder":
    let home = getHomeDir().normalizedPath()
    check recentProjectTitles(
      ["/a/app", "/b/app", home / "src" / "app", home / "app", "/c/other"]
    ) == @["app — /a", "app — /b", "app — ~/src", "app — ~", "other"]

  test "the File menu reopens and clears recent projects":
    let
      app = newApplication("Recent projects")
      manager = newKosmoWindowManager(app, configPath = configPath)
    defer:
      manager.close()
    let first = newKosmoApplication(manager, alpha, monitorsGitStatus = false)
    var menu = app.recentMenu()
    require not menu.isNil
    check menu.titles() == @["No Recent Projects"]
    check not menu[0].enabled()

    let opened = manager.openProject(alpha)
    require not opened.isNil
    require not manager.openProject(beta).isNil
    menu = app.recentMenu()
    check menu.titles() == @["beta", "alpha", "Clear Recent Projects"]
    check loadRecentProjects(historyPath) == @[beta, alpha]
    check not fileExists(configPath)

    # An open project is shown again instead of opening twice.
    let windows = manager.managedWindows().len
    first.close()
    check manager.managedWindows().len == windows - 1
    require menu[1].perform(Responder(app))
    check manager.managedWindows().len == windows - 1
    check app.recentMenu().titles() == @["alpha", "beta", "Clear Recent Projects"]

    # A closed one opens in a new window.
    opened.close()
    check manager.managedWindows().len == windows - 2
    require app.recentMenu()[0].perform(Responder(app))
    check manager.managedWindows().len == windows - 1
    check manager.managedWindows()[^1].fileTree.rootPath == alpha

    # Another Kosmo process shares the history.
    require [beta].saveRecentProjects(historyPath)
    check app.recentMenu().titles() == @["beta", "Clear Recent Projects"]
    removeDir(beta)
    check app.recentMenu().titles() == @["No Recent Projects"]
    createDir(beta)

    menu = app.recentMenu()
    require menu[menu.len - 1].title() == "Clear Recent Projects"
    require menu[menu.len - 1].perform(Responder(app))
    check app.recentMenu().titles() == @["No Recent Projects"]
    check loadRecentProjects(historyPath).len == 0

  test "the menu follows another session when its own closes":
    let
      app = newApplication("Recent project sessions")
      manager = newKosmoWindowManager(app, configPath = configPath)
      other = newKosmoWindowManager(app, configPath = root / "other" / "config.json")
    defer:
      other.close()
    require not manager.openProject(alpha).isNil
    require not other.openProject(beta).isNil
    check app.recentMenu().titles() == @["beta", "Clear Recent Projects"]
    require not manager.openProject(alpha).isNil
    check app.recentMenu().titles() == @["alpha", "Clear Recent Projects"]
    manager.close()
    check app.recentMenu().titles() == @["beta", "Clear Recent Projects"]

  test "menus with submenus open inside the window":
    let
      manager = newKosmoWindowManager(newApplication("Submenu presentation"))
      frontend = newKosmoApplication(manager, alpha, monitorsGitStatus = false)
    defer:
      manager.close()
    var inlineMenus: seq[string]
    for view in frontend.contentView.menuBar().subviews():
      let button = PopupMenuButton(view)
      if button.popupPresentation() == ppInline:
        inlineMenus.add button.title()
    check "File" in inlineMenus
    check "Window" in inlineMenus
    check "Edit" notin inlineMenus

  test "files and editor windows don't become recent projects":
    let
      app = newApplication("Recent project files")
      manager = newKosmoWindowManager(app, configPath = configPath)
      file = alpha / "note.txt"
    defer:
      manager.close()
    writeFile(file, "note")
    require manager.openCliRequestForTesting(
      KosmoCliOpenRequest(kind: kcrOpenPaths, paths: @[file])
    ).errors.len == 0
    check manager.recentProjects().len == 0
    require manager.openCliRequestForTesting(
      KosmoCliOpenRequest(kind: kcrOpenPaths, paths: @[beta, file])
    ).errors.len == 0
    check manager.recentProjects() == @[beta]
