# The File menu's recent projects.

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

proc syncRecentProjects(source: KosmoRecentProjectsSource, menu: Menu) =
  if source.manager.isNil:
    return
  let
    projects = source.manager{}.recentProjects().availableRecentProjects()
    titles = projects.recentProjectTitles()
  menu.clear()
  for index, path in projects:
    let item = newMenuItem(titles[index], actionSelector(sig"kosmo.openRecentProject"))
    item.validates = false
    item.target = newActionTarget(item.action, source, path) do(
      source: KosmoRecentProjectsSource, path: string, sender: DynamicAgent
    ):
      if not source.manager.isNil:
        source.manager{}.openRecentProject(path)
    discard menu.add(item)
  if projects.len > 0:
    menu.addSeparator()
  let clear = newMenuItem(
    if projects.len > 0: "Clear Recent Projects" else: "No Recent Projects",
    actionSelector(sig"kosmo.clearRecentProjects"),
  )
  clear.validates = false
  clear.enabled = projects.len > 0
  clear.target = newActionTarget(clear.action, source) do(
    source: KosmoRecentProjectsSource, sender: DynamicAgent
  ):
    if not source.manager.isNil:
      source.manager{}.clearRecentProjects()
  discard menu.add(clear)

protocol KosmoRecentProjectsMenu of MenuDelegateProtocol:
  method menuWillOpen(source: KosmoRecentProjectsSource, menu: DynamicAgent) =
    source.syncRecentProjects(Menu(menu))

proc newRecentProjectsItem(manager: KosmoWindowManager): MenuItem =
  ## A submenu that lists the recent projects each time it opens.
  let
    source = KosmoRecentProjectsSource()
    menu = newMenu("Open Recent Project")
  source.manager.target = manager
  initResponder(source)
  discard source.withProtocol(KosmoRecentProjectsMenu)
  menu.delegate = Responder(source)
  source.syncRecentProjects(menu)
  result = newMenuItem("Open Recent Project")
  result.identifier = KosmoRecentProjectsMenuIdentifier
  result.submenu = menu

proc showSubmenusInWindow(menuBar: MenuBar) =
  ## A menu in its own popup window clips its submenus, so draw menus that have
  ## them inside the Kosmo window. Native menu bars don't use these buttons.
  for view in menuBar.subviews():
    if view of PopupMenuButton:
      let button = PopupMenuButton(view)
      if not button.menu().isNil and button.menu().items().anyIt(not it.submenu().isNil):
        button.popupPresentation = ppInline
