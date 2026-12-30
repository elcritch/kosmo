# The Recent Projects main menu.

proc recentProjects*(manager: KosmoWindowManager): seq[string] =
  ## Return the remembered project folders, newest first.
  if manager.isNil:
    return
  if manager.configPath.len > 0:
    # Other Kosmo processes update the same file.
    manager.recentProjects = loadRecentProjects(manager.configPath.recentProjectsPath())
  manager.recentProjects

proc rememberProject(manager: KosmoWindowManager, path: string) =
  var projects = manager.recentProjects()
  projects.recordRecentProject(path)
  manager.recentProjects = projects
  discard projects.saveRecentProjects(manager.configPath.recentProjectsPath())

proc clearRecentProjects*(manager: KosmoWindowManager) =
  ## Forget every recent project.
  if manager.isNil:
    return
  manager.recentProjects.setLen(0)
  discard
    manager.recentProjects.saveRecentProjects(manager.configPath.recentProjectsPath())

proc openRecentProject*(
    manager: KosmoWindowManager, path: string
): KosmoApplication {.discardable.} =
  ## Show the window whose main folder is `path`, or open a new one.
  if manager.isNil:
    return
  for frontend in manager.frontends:
    if not frontend.xClosed and frontend.hasFileBrowser() and
        frontend.fileTree.rootPath == path:
      manager.rememberProject(path)
      frontend.show()
      return frontend
  result = manager.openProject(path)
  if result.isNil:
    let active = manager.activeFrontend()
    if not active.isNil:
      active.statusLabel.text = "Folder not found: " & path

proc syncRecentProjects(source: KosmoRecentProjectsSource, menu: nimkit.Menu) =
  if source.manager.isNil:
    return
  let
    projects = source.manager{}.recentProjects().availableRecentProjects()
    titles = projects.recentProjectTitles()
  menu.clear()
  for index, path in projects:
    let item = nimkit.newMenuItem(
      titles[index], nimkit.actionSelector(sig"kosmo.openRecentProject")
    )
    item.validates = false
    item.target = nimkit.newActionTarget(item.action, source, path) do(
      source: KosmoRecentProjectsSource, path: string, sender: nimkit.DynamicAgent
    ):
      if not source.manager.isNil:
        source.manager{}.openRecentProject(path)
    discard menu.add(item)
  if projects.len > 0:
    menu.addSeparator()
  let clear = nimkit.newMenuItem(
    if projects.len > 0: "Clear Recent Projects" else: "No Recent Projects",
    nimkit.actionSelector(sig"kosmo.clearRecentProjects"),
  )
  clear.validates = false
  clear.enabled = projects.len > 0
  clear.target = nimkit.newActionTarget(clear.action, source) do(
    source: KosmoRecentProjectsSource, sender: nimkit.DynamicAgent
  ):
    if not source.manager.isNil:
      source.manager{}.clearRecentProjects()
  discard menu.add(clear)

protocol KosmoRecentProjectsMenu of nimkit.MenuDelegateProtocol:
  method menuWillOpen(source: KosmoRecentProjectsSource, menu: nimkit.DynamicAgent) =
    source.syncRecentProjects(nimkit.Menu(menu))

proc installRecentProjectsMenu(manager: KosmoWindowManager) =
  ## Add the menu between Edit and Window, or let `manager` fill the existing one.
  ## It is a main menu because menu bars drawn inside a window clip submenus.
  let mainMenu = manager.application.mainMenu()
  for item in mainMenu.items():
    if item.identifier() == KosmoRecentProjectsMenuIdentifier:
      KosmoRecentProjectsSource(item.submenu().delegate()).manager.target = manager
      return
  let
    source = KosmoRecentProjectsSource()
    menu = nimkit.newMenu("Recent Projects")
    recentItem = nimkit.newMenuItem("Recent Projects")
    items = mainMenu.items()
  source.manager.target = manager
  nimkit.initResponder(source)
  discard source.withProtocol(KosmoRecentProjectsMenu)
  menu.delegate = nimkit.Responder(source)
  source.syncRecentProjects(menu)
  recentItem.identifier = KosmoRecentProjectsMenuIdentifier
  recentItem.submenu = menu
  mainMenu.clear()
  for item in items:
    if item.title() == "Window":
      discard mainMenu.add(recentItem)
    discard mainMenu.add(item)
