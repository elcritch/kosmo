## Persisted configuration for the standalone Kosmo editor.

import std/[algorithm, json, jsonutils, os, strutils, tables]
import kosmo/services/remote/projects

import merenda/foundation/atomicfiles
import ./themetargets

const DefaultFileTreeIndentation* = 10.0'f32

type KosmoConfig* = object ## User choices persisted by the standalone editor.
  textThemes*: KosmoTextThemePreferences
  moeTheme*: string
  terminalTheme*: string
  markdownTheme*: string
  gitDiffTheme*: string
  gitHubTheme*: string
  nimLspCommand*: string
  nimdexAutoStart*: bool
  merendaTheme*: string
  merendaFont*: string
  merendaMonoFont*: string
  merendaFontSize*: float32
  merendaInvertScrolling*: bool
  merendaUiScale*: float32
  merendaGlyphPositioning*: string
    ## Merenda Settings glyph positioning; empty keeps the renderer default.
  merendaLcdFiltering*: bool
  merendaTextHinting*: string ## HarfNim glyph hinting; empty uses the default.
  merendaAutoSaveDefaults*: bool
  kosmoTheme*: string
    ## Merenda theme for Kosmo windows only; empty follows the Merenda Settings theme.
  kosmoFont*: string
    ## Interface font for Kosmo windows only; empty follows Merenda Settings.
  kosmoMonoFont*: string
    ## Monospace font for Kosmo windows only; empty follows Merenda Settings.
  kosmoFontSize*: float32
    ## Control text size for Kosmo windows only; zero follows Merenda Settings.
  preferEditorPanes*: bool = true
    ## Open editor tabs in a pane that is not displaying a terminal when available.
  terminalInput*: string = "hybrid"
    ## Terminal Control shortcut routing: "hybrid" or "raw".
  terminalOptionAsMeta*: bool = not (defined(macosx) or defined(macos))
    ## Whether Option/Alt sends the terminal Meta modifier.
  fileTreeIndentation*: float32 = DefaultFileTreeIndentation
    ## Horizontal spacing in points for each file-tree level; zero removes indentation.
  checkForUpdates*: bool = true
    ## Look for a newer release at startup in installer-managed builds.
  justifyMarkdown*: bool
    ## Justify Markdown paragraphs with optimal (Knuth-Plass) line breaking.
  remoteProjects*: Table[string, seq[RemoteProject]]
    ## Recent SSH projects per local workspace, newest first.
  agentCodexHome*: string
    ## Codex account folder for Agent session tabs, such as `~/.codex-personal`;
    ## empty uses `CODEX_HOME` or `~/.codex`.
  agentClaudeDirectory*: string
    ## Claude Code account folder for Agent session tabs; empty uses
    ## `CLAUDE_CONFIG_DIR` or `~/.claude`.

const RecentRemoteProjectLimit* = 10

proc recordRemoteProject*(
    config: var KosmoConfig, root: string, project: RemoteProject, remember = true
) =
  ## A mode change updates the entry for that host and folder.
  var recent = config.remoteProjects.getOrDefault(root)
  for i in countdown(recent.high, 0):
    if recent[i].host == project.host and recent[i].path == project.path:
      recent.delete(i)
  if remember:
    recent.insert(project, 0)
  if recent.len > RecentRemoteProjectLimit:
    recent.setLen(RecentRemoteProjectLimit)
  if recent.len > 0:
    config.remoteProjects[root] = move recent
  else:
    config.remoteProjects.del(root)

proc knownRemoteHosts*(config: KosmoConfig, root: string): seq[string] =
  ## Hosts connected from any workspace, starting with those of `root`.
  for project in config.remoteProjects.getOrDefault(root):
    if project.host notin result:
      result.add project.host
  var others: seq[string]
  for projects in config.remoteProjects.values:
    for project in projects:
      if project.host notin result and project.host notin others:
        others.add project.host
  others.sort(cmpIgnoreCase)
  result.add others

proc recentRemoteProject*(config: KosmoConfig, root, host: string): RemoteProject =
  ## The latest matching project in this workspace, or a remembered folder on
  ## the same host from another workspace. Without a host, use this workspace.
  result = RemoteProject(host: host)
  for project in config.remoteProjects.getOrDefault(root):
    if host.len == 0 or project.host == host:
      return project
  if host.len > 0:
    for projects in config.remoteProjects.values:
      for project in projects:
        if project.host == host:
          return project

proc defaultKosmoConfigPath*(): string =
  ## Return the standalone editor's JSON configuration file path.
  getConfigDir() / "kosmo" / "config.json"

proc loadKosmoConfig*(path: string): KosmoConfig =
  ## Load a JSON configuration file, returning defaults when it is absent or invalid.
  result = KosmoConfig()
  if path.len == 0 or not fileExists(path):
    return
  try:
    var config = KosmoConfig()
    let node = parseJson(readFile(path))
    if node.kind == JObject and node.hasKey("nimdexStopped"):
      node.delete("nimdexStopped")
    # Older builds saved one destination per workspace.
    let projects = node{"remoteProjects"}
    if not projects.isNil and projects.kind == JObject:
      for value in projects.fields.mvalues:
        if value.kind == JObject:
          value = %*[value]
    config.fromJson(node, Joptions(allowMissingKeys: true))
    result = config
  except CatchableError:
    discard

proc saveKosmoConfig*(config: KosmoConfig, path: string): bool =
  ## Atomically replace JSON configuration, creating its parent directory when needed.
  if path.len == 0:
    return
  try:
    createDir(path.parentDir())
    atomicWriteFile(path, config.toJson().pretty())
    result = true
  except CatchableError:
    discard
