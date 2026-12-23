## The model, effort and permissions last chosen for new agent chats, kept per
## device and client.
##
## These live outside the main configuration because every Kosmo process
## rewrites that file from memory, which would undo choices made elsewhere.
import std/[json, jsonutils, os, tables]
import merenda/foundation/atomicfiles
import kosmo/services/agentsessions/[models, types]

type
  DeviceDefaults = Table[string, Table[string, TurnSettings]]

  AgentDefaults* = object
    ## Locates one device's choices. A plain value, so a chat tab that keeps it
    ## retains nothing else. Without a path, nothing is read or saved.
    path*: string
    host*: string ## The SSH destination, or empty for this computer.

func deviceKey(host: string): string =
  ## Separate this computer from an SSH alias that happens to be named `local`.
  if host.len == 0:
    "local"
  else:
    "ssh:" & host

func providerKey(provider: AgentProvider): string =
  case provider
  of apClaude: "claude"
  of apCodex: "codex"

func agentDefaultsPath*(configPath: string): string =
  ## The defaults stored beside a configuration file, or empty without one.
  if configPath.len > 0:
    result = configPath.parentDir() / "agent-defaults.json"

proc readDefaults(path: string): DeviceDefaults =
  if path.len == 0 or not fileExists(path):
    return
  try:
    var saved: DeviceDefaults
    saved.fromJson(
      parseFile(path), Joptions(allowMissingKeys: true, allowExtraKeys: true)
    )
    result = move saved
  except CatchableError:
    discard # Unreadable defaults leave every option up to the client.

proc load*(defaults: AgentDefaults, provider: AgentProvider): TurnSettings =
  ## Read the choices last saved for `provider`.
  result = defaults.path
    .readDefaults()
    .getOrDefault(defaults.host.deviceKey())
    .getOrDefault(provider.providerKey())
  # Never pass on a permission level the client would not recognize.
  var known = false
  for choice in provider.accessChoices():
    known = known or choice.id == result.access
  if not known:
    result.access = ""

proc save*(
    defaults: AgentDefaults, provider: AgentProvider, settings: TurnSettings
): bool {.discardable.} =
  ## Replace the choices for one device and client, keeping all others.
  if defaults.path.len == 0:
    return
  try:
    var saved = defaults.path.readDefaults()

    saved.mgetOrPut(defaults.host.deviceKey(), initTable[string, TurnSettings]())[
      provider.providerKey()
    ] = settings
    createDir(defaults.path.parentDir())
    atomicWriteFile(defaults.path, saved.toJson().pretty())
    result = true
  except CatchableError:
    discard
