const
  UpdateOfferInset = 24.0'f32 ## Horizontal padding NimKit gives alert content.
  UpdateOfferButtonGap = 8.0'f32

proc checksForUpdates*(frontend: KosmoApplication): bool =
  ## Return whether Kosmo looks for a newer release when it starts.
  not frontend.isNil and not frontend.xWindowManager.isNil and
    frontend.xWindowManager{}.config.checkForUpdates

proc `checksForUpdates=`*(frontend: KosmoApplication, enabled: bool) =
  ## Apply and persist the automatic update check for every Kosmo window.
  if frontend.isNil or frontend.xWindowManager.isNil:
    return
  let manager = frontend.xWindowManager{}
  manager.config.checkForUpdates = enabled
  for target in manager.frontends:
    if not target.xClosed and not target.xSettingsWindow.isNil:
      target.xSettingsWindow.checksForUpdates = enabled
  discard manager.savePreferences()

proc reopenPaths*(manager: KosmoWindowManager): seq[seq[string]] =
  ## The folders and open files of each window, to reopen them after an update.
  if manager.isNil:
    return
  for frontend in manager.frontends:
    if frontend.xClosed or frontend.dockController.isNil:
      continue
    var paths: seq[string]
    if frontend.hasFileBrowser():
      for root in frontend.fileTree.rootPaths:
        if dirExists(root):
          paths.add root
    let editor = frontend.dockController.editor
    for tab in editor.tabs():
      if tab.filePath.isSome:
        let path = absolutePath(tab.filePath.get, editor.workingDirectory)
        if fileExists(path) and path notin paths:
          paths.add path
    if paths.len > 0:
      result.add paths

proc presentUpdateOffer*(
    manager: KosmoWindowManager,
    version: string,
    onInstall: proc(reopen: Option[seq[seq[string]]]) {.closure.},
): bool {.discardable.} =
  ## Offer a newer release. `onInstall` receives the windows to reopen when the
  ## user chose to relaunch, or none to install after a later exit. Relaunching
  ## quits Kosmo first, so cancelling the review of unsaved editors cancels it.
  let frontend = manager.activeFrontend()
  if frontend.isNil or frontend.window.isNil or
      not manager.application.modalSession().isNil:
    return
  let
    app = manager.application
    alert = nimkit.newAlert(
      "Kosmo update available",
      "Kosmo " & version & " is available.",
      buttons = ["Install Now and Relaunch", "Install on Exit", "Later"],
    )
    installNow = alert.buttonResponse(0)
    installOnExit = alert.buttonResponse(1)
  alert.window.followDialogOwner(frontend.window)
  alert.accessoryView = nimkit.newLabel(
    "Installing now closes terminals and running chats, then reopens your files."
  )
  # Alerts have a fixed width and equally wide buttons, which would cut off
  # these labels.
  let
    content = alert.rebuildAlertView().subviews()[0]
    frame = alert.window.frame()
  var buttonWidth = 0.0'f32
  for button in alert.buttonViews:
    buttonWidth = max(buttonWidth, button.fittingSize().width + UpdateOfferButtonGap)
  let width = max(
    max(content.fittingSize().width, buttonWidth * alert.buttonViews.len.float32) +
      UpdateOfferInset * 2,
    frame.size.width,
  )
  alert.window.frame =
    nimkit.rect(frame.origin, nimkit.initSize(width, frame.size.height))
  discard alert.rebuildAlertView()
  alert.contentView.layoutSubtreeIfNeeded()
  var
    session: nimkit.ModalSession
    weakManager: backrefs.BackRef[KosmoWindowManager]
  weakManager.target = manager
  alert.prepareForModal(
    proc(response: int) =
      if session.isNil:
        return
      app.endModalSession(session)
      alert.window.close()
      let manager = weakManager{}
      if manager.isNil:
        return
      if response == installNow:
        manager.requestQuit(
          quitting = proc() =
            if not weakManager.isNil:
              onInstall(some(weakManager{}.reopenPaths()))
        )
      elif response == installOnExit:
        onInstall(none(seq[seq[string]]))
  )
  session = app.beginModalSheet(frontend.window, alert.window)
  true
