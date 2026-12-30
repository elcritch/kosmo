## The project folders opened most recently, shared by every Kosmo process.

import std/[json, os]

import merenda/foundation/atomicfiles

const
  RecentProjectLimit* = 10 ## Folders offered at once.
  RecentProjectHistoryLimit = 30
    ## Folders remembered, so missing ones don't use up the places shown.

func recentProjectsPath*(configPath: string): string =
  ## The history file beside Kosmo's configuration. It is separate so opening a
  ## project never rewrites the user's settings.
  if configPath.len > 0:
    result = configPath.parentDir() / "recent-projects.json"

proc loadRecentProjects*(path: string): seq[string] =
  ## Read the folders, newest first. A missing or invalid file is empty.
  if path.len == 0 or not fileExists(path):
    return
  try:
    for node in parseJson(readFile(path)).getElems():
      if node.kind == JString and node.getStr().isAbsolute and node.getStr() notin result:
        result.add node.getStr()
  except CatchableError:
    result.setLen(0)

proc saveRecentProjects*(projects: openArray[string], path: string): bool =
  ## Atomically replace the history file, creating its directory when needed.
  if path.len == 0:
    return
  try:
    createDir(path.parentDir())
    atomicWriteFile(path, (%projects).pretty())
    result = true
  except CatchableError:
    discard

proc recordRecentProject*(projects: var seq[string], folder: string) =
  ## Move `folder` to the front.
  let
    path = normalizedPath(absolutePath(folder))
    index = projects.find(path)
  if index >= 0:
    projects.delete(index)
  projects.insert(path, 0)
  if projects.len > RecentProjectHistoryLimit:
    projects.setLen(RecentProjectHistoryLimit)

proc availableRecentProjects*(projects: openArray[string]): seq[string] =
  ## The newest folders that exist now. Others return when, for example, their
  ## disk is connected again.
  for path in projects:
    if result.len == RecentProjectLimit:
      break
    if dirExists(path):
      result.add path

proc recentProjectTitles*(projects: openArray[string]): seq[string] =
  ## Folder names, adding the parent folder where names repeat.
  let home = getHomeDir().normalizedPath()
  for index, path in projects:
    var title = path.lastPathPart()
    for other, otherPath in projects:
      if other != index and otherPath.lastPathPart() == title:
        var parent = path.parentDir()
        if parent == home:
          parent = "~"
        elif parent.isRelativeTo(home):
          parent = "~" / parent.relativePath(home)
        title.add " — " & parent
        break
    result.add title
