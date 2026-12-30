## Build, package or install Kosmo for the current user.

import std/[os, osproc, strutils, tempfiles]
import ../src/kosmo/packageversion

when defined(linux) or defined(bsd) or defined(windows):
  import std/sha1

when defined(windows):
  import std/winlean
else:
  proc lockFile(fd, operation: cint): cint {.importc: "flock", header: "<sys/file.h>".}

const
  app = (
    command: "kosmo",
    name: "Kosmo",
    source: "src/kosmo.nim",
    icon: "data/kosmo-icon.png",
    categories: "Development;TextEditor;",
  )
  nimkitBuild = "deps/merenda/build"

const nimkitLibraryName = "libmerenda_nimkit" & DynlibFormat.splitFile.ext

proc run(tool: string, args: openArray[string], workingDir = "") =
  let process = startProcess(
    tool, workingDir = workingDir, args = args, options = {poParentStreams, poUsePath}
  )
  defer:
    process.close()
  let code = process.waitForExit()
  if code != 0:
    raise newException(IOError, tool & " exited with status " & $code)

proc requireToolVersion(tool, versionPrefix: string, minimum: array[3, int]) =
  let required = $minimum[0] & "." & $minimum[1] & "." & $minimum[2]
  let (output, code) = execCmdEx(tool & " --version")
  if code == 0:
    for line in output.splitLines():
      if line.startsWith(versionPrefix):
        let fields = line[versionPrefix.len .. ^1].splitWhitespace()
        if fields.len > 0:
          let found = fields[0]
          let parts = found.split('-', maxsplit = 1)[0].split('.')
          if parts.len == 3:
            let version =
              (parts[0].parseInt(), parts[1].parseInt(), parts[2].parseInt())
            if version >= (minimum[0], minimum[1], minimum[2]):
              return
            raise newException(
              IOError,
              tool & " requires version " & required & " or later. Found " & found & ".",
            )
  raise newException(
    IOError, "could not verify that " & tool & " is at least version " & required
  )

proc installDirectory(variable, default: string): string =
  let override = getEnv(variable)
  absolutePath(expandTilde((if override.len == 0: default else: override)))

when defined(linux) or defined(bsd) or defined(windows):
  proc installDataDirectory(): string =
    let dataDir = getDataDir()
    if dataDir.isAbsolute:
      dataDir
    else:
      getHomeDir() / ".local" / "share"

proc replaceFile(source, target: string) =
  ## Stage beside the destination so replacement works across filesystems.
  createDir(target.parentDir)
  let stage = createTempDir(".kosmo-", "", target.parentDir)
  defer:
    removeDir(stage)
  let stagedFile = stage / target.extractFilename
  copyFileWithPermissions(source, stagedFile)
  moveFile(stagedFile, target)

when defined(linux) or defined(bsd):
  func desktopExec*(path: string): string =
    ## Exec argument quoting precedes escaping the desktop entry string value.
    var argument = "\""
    for ch in path.replace("%", "%%"):
      if ch in {'"', '\\', '$', '`'}:
        argument.add '\\'
      argument.add ch
    argument.add '"'
    argument.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace(
      "\t", "\\t"
    )

  proc installDesktopEntry(binary, buildDir: string) =
    let
      dataDir = installDataDirectory()
      iconName = "io.github.elcritch." & app.command
      icon = dataDir / "icons" / "hicolor" / "512x512" / "apps" / (iconName & ".png")
      filename = app.name & ".desktop"
      launcher = dataDir / "applications" / filename
      stage = createTempDir("kosmo-desktop-", "")
      entry = stage / filename
    defer:
      removeDir(stage)
    writeFile(
      entry,
      "[Desktop Entry]\nType=Application\nName=" & app.name & "\nExec=" &
        desktopExec(binary) & "\nIcon=" & iconName & "\nTerminal=false\nStartupWMClass=" &
        app.name & "\nCategories=" & app.categories & "\n",
    )
    replaceFile(buildDir / app.icon.extractFilename, icon)
    replaceFile(entry, launcher)
    echo "Installed ", launcher

when defined(windows):
  proc compileIcon(buildDir: string): string =
    let
      resourceDir = absolutePath(app.icon.parentDir)
      script = app.command & ".rc"
      resource = buildDir / (app.command & ".res")
    run("windres", ["-O", "coff", script, "-o", resource], workingDir = resourceDir)
    relativePath(resource, getCurrentDir())

  proc installWindowsShortcut(binary: string) =
    putEnv("KOSMO_SHORTCUT_NAME", app.name)
    putEnv("KOSMO_SHORTCUT_TARGET", binary)
    run(
      "powershell.exe",
      [
        "-NoProfile", "-NonInteractive", "-Command",
        """
$ErrorActionPreference = 'Stop'
$programs = [Environment]::GetFolderPath('Programs', 'Create')
$link = Join-Path $programs ($env:KOSMO_SHORTCUT_NAME + '.lnk')
$shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($link)
$shortcut.TargetPath = $env:KOSMO_SHORTCUT_TARGET
$shortcut.IconLocation = $env:KOSMO_SHORTCUT_TARGET + ',0'
$shortcut.Save()
Write-Output ('Installed ' + $link)
""",
      ],
    )

when defined(linux) or defined(bsd) or defined(windows):
  proc splitDebugSymbols(binary: string) =
    ## Move debug information to a `.debug` file beside `binary`, which debuggers
    ## find through the link left in it. Releases are split when packaged.
    let symbols = binary & ".debug"
    run("objcopy", ["--only-keep-debug", binary, symbols])
    run("objcopy", ["--strip-debug", "--add-gnu-debuglink=" & symbols, binary])
    echo "Debug symbols are in ", symbols

type DebugSymbols = enum
  noSymbols
  fullSymbols
  compactSymbols

const debugSymbolFlags: array[DebugSymbols, string] =
  ["", "--full-debug-symbols", "--debug-symbols"]

proc build(buildDir: string, forRelease = false, debugSymbols = noSymbols) =
  echo "Building ", app.name
  when defined(macosx):
    if not forRelease:
      var args = @["packaging/macos/install-local.sh", "build", "--nimkit-dynlib"]
      if debugSymbols != noSymbols:
        args.add debugSymbolFlags[debugSymbols]
      run("bash", args)
      return

  createDir(buildDir)
  let
    cacheName =
      if forRelease:
        app.command & "-release-" & getEnv("MERENDA_MACOS_ARCH", hostCPU)
      else:
        app.command & "-local-build"
    cacheDir = absolutePath("deps/.nimcache" / cacheName)
    binary = cacheDir / addFileExt(app.command, ExeExt)
  createDir(cacheDir)
  var flags = @["c", "--hints:off"]
  if forRelease:
    flags.add "--opt:size"
    when defined(macosx):
      let arch = getEnv("MERENDA_MACOS_ARCH")
      if arch.len > 0:
        let cpu = (if arch == "x86_64": "amd64" else: arch)
        flags.add ["--cpu:" & cpu, "--passC:-arch " & arch, "--passL:-arch " & arch]
    var version = getEnv("KOSMO_RELEASE_VERSION", KosmoVersion)
    version.removePrefix('v')
    flags.add "-d:KosmoVersion=" & version
    when defined(macosx) or defined(linux) or defined(freebsd):
      # The SSH host only needs the standalone helper, without the GUI library.
      var helperFlags = flags
      when defined(freebsd):
        # SSH hosts may have only the base system libraries.
        helperFlags.add "-d:libbacktraceUseSystemLibs=false"
      helperFlags.add [
        "--nimcache:" & cacheDir & "-remote", "--out:" & (buildDir / "kosmo-remote")
      ]
      helperFlags.add ["--debugger:off", "apps/kosmo_remote/kosmo_remote.nim"]
      run("nim", helperFlags)
    # Release symbols are a separate download, so keep local variables and types.
    flags.add ["--debugger:native", "-d:fullDebugSymbols"]
    let revision = getEnv("GITHUB_SHA")
    flags.add [
      "--lineTrace:off",
      "--stackTrace:off",
      "-d:nimStackTraceOverride",
      "-d:moe.embedded",
      "-d:KosmoGitHashOverride=" & revision[0 ..< min(revision.len, 12)],
    ]
    when defined(windows):
      # MinGW's C++ linker can switch back to a dynamic pthread runtime after
      # -static-libstdc++. Keep all compiler runtimes static for release builds.
      flags.add "--passL:-static"
  else:
    case debugSymbols
    of noSymbols:
      # The linker also drops debug information from the C libraries it adds.
      flags.add ["--debugger:off", "--passL:-Wl,--strip-debug"]
    of fullSymbols:
      flags.add ["-d:debugSymbols", "-d:fullDebugSymbols"]
    of compactSymbols:
      flags.add "-d:debugSymbols"
  flags.add ["--nimcache:" & cacheDir, "--out:" & binary]
  var library: string
  let builtLibrary = nimkitBuild / nimkitLibraryName
  when defined(macosx):
    library = cacheDir / builtLibrary.extractFilename
    flags.add "-d:nativeLibrary=@executable_path/../Frameworks/" &
      library.extractFilename
  elif defined(linux) or defined(bsd) or defined(windows):
    # Local builds use a fingerprint so an update can replace a running app.
    if forRelease:
      library = buildDir / nimkitLibraryName
    else:
      let fingerprint = $secureHashFile(builtLibrary)
      library =
        buildDir / (app.command & "-nimkit-" & fingerprint & builtLibrary.splitFile.ext)
    flags.add "-d:nativeLibrary=" & library.extractFilename
    when defined(linux) or defined(bsd):
      flags.add "--passL:" & quoteShell("-Wl,-rpath,$ORIGIN")
  copyFileWithPermissions(builtLibrary, library)
  flags.add "-d:merenda.nimkitDynlib"
  when defined(windows):
    flags.add ["--cc:gcc", "--passL:" & compileIcon(cacheDir)]
    flags.add "--app:gui"
  when defined(freebsd):
    flags.add "--passL:-L/usr/local/lib -Wl,-rpath,/usr/local/lib"
  flags.add app.source
  run("nim", flags)

  when defined(macosx):
    # The release workflow packages Kosmo's plist, debugger symbols and entitlements.
    moveFile(binary, buildDir / app.command)
  elif defined(linux) or defined(bsd) or defined(windows):
    when defined(linux) or defined(bsd):
      copyFile(app.icon, buildDir / app.icon.extractFilename)
    let docs =
      if forRelease:
        buildDir
      else:
        buildDir / "notices"
    createDir(docs / "text-library-licenses")
    copyFile("LICENSE", docs / "LICENSE")
    copyFile("data/FONT-LICENSES.md", docs / "FONT-LICENSES.md")
    copyDir("data/font-licenses", docs / "font-licenses")
    copyFile("deps/harfnim/LICENSE", docs / "text-library-licenses" / "harfnim.txt")
    let builtBinary = buildDir / binary.extractFilename
    moveFile(binary, builtBinary)
    # Release workflows split the symbols when they package the binaries.
    if not forRelease:
      if debugSymbols != noSymbols:
        splitDebugSymbols(builtBinary)
      else:
        removeFile(builtBinary & ".debug")
    if library.len > 0 and not forRelease:
      writeFile(buildDir / "nimkit-library.txt", library.extractFilename & "\n")
    echo "Built ", builtBinary
  else:
    raise newException(IOError, "unsupported OS: " & hostOS)

proc install(buildDir: string, debugSymbols: DebugSymbols) =
  let buildFirst = "run nim build_kosmo first"
  when defined(macosx):
    let builtBundle = buildDir / (app.name & ".app")
    if not dirExists(builtBundle):
      raise newException(IOError, "missing " & builtBundle & "; " & buildFirst)
    var args = @["packaging/macos/install-local.sh", "install"]
    if debugSymbols != noSymbols:
      args.add debugSymbolFlags[debugSymbols]
    run("bash", args)
  elif defined(linux) or defined(bsd) or defined(windows):
    let
      binary = buildDir / addFileExt(app.command, ExeExt)
      manifest = buildDir / "nimkit-library.txt"
    if not fileExists(binary):
      raise newException(IOError, "missing " & binary & "; " & buildFirst)
    if not fileExists(manifest):
      raise newException(IOError, "missing " & manifest & "; " & buildFirst)
    let
      libraryName = readFile(manifest).strip()
      library = buildDir / libraryName
    if libraryName != libraryName.extractFilename or not fileExists(library):
      raise newException(
        IOError, "missing NimKit library in " & buildDir & "; " & buildFirst
      )
    when defined(windows):
      let defaultDir = getEnv("LOCALAPPDATA") / "Programs" / "Kosmo" / "bin"
    else:
      let defaultDir = getHomeDir() / ".local" / "bin"
    let
      installDir =
        installDirectory(app.command.toUpperAscii() & "_INSTALL_DIR", defaultDir)
      installed = installDir / binary.extractFilename
      installedLibrary = installDir / libraryName
      symbols = binary & ".debug"
      installedSymbols = installed & ".debug"
    if debugSymbols != noSymbols and not fileExists(symbols):
      raise newException(
        IOError,
        "missing " & symbols & "; rebuild Kosmo with the requested debug symbols",
      )
    let builtDocs = buildDir / "notices"
    let docs =
      installDirectory("KOSMO_DOC_DIR", installDataDirectory() / "doc" / app.command)
    replaceFile(builtDocs / "LICENSE", docs / "LICENSE")
    replaceFile(builtDocs / "FONT-LICENSES.md", docs / "FONT-LICENSES.md")
    copyDir(builtDocs / "font-licenses", docs / "font-licenses")
    replaceFile(
      builtDocs / "text-library-licenses" / "harfnim.txt",
      docs / "text-library-licenses" / "harfnim.txt",
    )
    if not fileExists(installedLibrary):
      replaceFile(library, installedLibrary)
    replaceFile(binary, installed)
    if debugSymbols != noSymbols:
      replaceFile(symbols, installedSymbols)
    else:
      # Symbols from an earlier install don't match this executable.
      removeFile(installedSymbols)
    echo "Installed ", installed
    when defined(windows):
      installWindowsShortcut(installed)
    else:
      installDesktopEntry(installed, buildDir)
  else:
    raise newException(IOError, "unsupported OS: " & hostOS)

proc installDependencies() =
  requireToolVersion("atlas", "version: ", [0, 16, 1])
  try:
    run("atlas", ["install", "-tk"])
  except IOError:
    stderr.writeLine "Atlas install failed, retrying with dependency updates"
    run("atlas", ["install", "-tuk"])

proc needsNimkitBuild(buildRoot: string): bool =
  let
    library = buildRoot / nimkitLibraryName
    bindings = buildRoot / "libmerenda_nimkit_bindings"
  if not fileExists(library) or not fileExists(bindings / "merenda_nimkit_abi.nim"):
    return true
  # Builds without the terminal feature still export file link helpers.
  let terminal = bindings / "merenda_nimkit_terminal.nim"
  if not fileExists(terminal) or "TerminalView" notin readFile(terminal):
    return true

  # A checkout can change the exported API without removing the old bindings.
  # Only changes to the producer should invalidate an otherwise usable library.
  let src = buildRoot.parentDir / "src" / "merenda"
  for path in [src / "nimkit.nim", src / "build" / "dynlib.nim"]:
    if fileNewer(path, library):
      return true
  for path in walkDirRec(src / "nimkit"):
    if path.splitFile.ext in [".nim", ".css", ".json"] and fileNewer(path, library):
      return true

proc downloadNimkit(): bool =
  ## Install the library and bindings from Merenda's release. The script checks
  ## that they were built from the resolved Merenda commit with this Nim version.
  let merenda = nimkitBuild.parentDir
  let (changes, code) = execCmdEx(
    "git -C " & quoteShell(merenda) & " status --porcelain --untracked-files=no"
  )
  if code != 0 or changes.strip().len > 0:
    echo "Merenda has local changes, so its release library can't be used"
    return false
  echo "Downloading the NimKit shared library"
  putEnv("NIM_VERSION", NimVersion)
  try:
    run("bash", [".github/scripts/fetch-nimkit.sh"])
    result = not needsNimkitBuild(nimkitBuild)
  except CatchableError:
    result = false
  if not result:
    echo "No matching NimKit release library is available"

proc buildKosmo(buildRoot: string, skipAtlas: bool, debugSymbols: DebugSymbols) =
  requireToolVersion("nim", "Nim Compiler Version ", [2, 4, 4])
  if not skipAtlas:
    installDependencies()

  if needsNimkitBuild(nimkitBuild) and not downloadNimkit():
    echo "Building the NimKit shared library from source"
    run("nim", ["buildDynlib"])
  build(buildRoot / app.command, debugSymbols = debugSymbols)

proc runKosmoTask(
    action, buildRoot: string, skipAtlas, skipBuild: bool, debugSymbols: DebugSymbols
) =
  # Hold the workspace lock while publishing or reading app artifacts.
  createDir(buildRoot)
  let lockPath = buildRoot / ".local-apps.lock"
  when defined(windows):
    var handle: Handle
    while true:
      handle = createFileW(
        newWideCString(lockPath),
        GENERIC_WRITE,
        0,
        nil,
        OPEN_ALWAYS,
        FILE_ATTRIBUTE_NORMAL,
        Handle(0),
      )
      if handle != INVALID_HANDLE_VALUE:
        break
      let error = osLastError()
      if error != OSErrorCode(32): # ERROR_SHARING_VIOLATION
        raiseOSError(error, lockPath)
      sleep(100)
    defer:
      discard closeHandle(handle)
  else:
    let lock = open(lockPath, fmAppend)
    defer:
      lock.close()
    const lockExclusive = 2.cint # LOCK_EX
    if lockFile(lock.getFileHandle(), lockExclusive) != 0:
      raiseOSError(osLastError(), lockPath)

  if not skipBuild:
    buildKosmo(buildRoot, skipAtlas, debugSymbols)
  if action == "install":
    install(buildRoot / app.command, debugSymbols)

when isMainModule:
  if paramCount() == 1 and paramStr(1) == "release":
    build(absolutePath("build/release"), forRelease = true)
    quit(QuitSuccess)
  const usage =
    "Usage: install_local build|install [--skip-atlas] " &
    "[--debug-symbols|--full-debug-symbols] [--skip-build (install only)]"
  if paramCount() < 1 or paramStr(1) notin ["build", "install"]:
    quit(usage, QuitFailure)
  let action = paramStr(1)
  var skipAtlas, skipBuild: bool
  var debugSymbols = noSymbols
  for index in 2 .. paramCount():
    case paramStr(index)
    of "--skip-atlas":
      skipAtlas = true
    of "--skip-build":
      if action != "install":
        quit(usage, QuitFailure)
      skipBuild = true
    of "--debug-symbols", "--full-debug-symbols":
      let mode =
        (if paramStr(index) == "--full-debug-symbols": fullSymbols else: compactSymbols)
      if debugSymbols notin {noSymbols, mode}:
        quit(usage, QuitFailure)
      debugSymbols = mode
    else:
      quit(usage, QuitFailure)
  try:
    runKosmoTask(action, absolutePath("build"), skipAtlas, skipBuild, debugSymbols)
  except CatchableError as error:
    quit(action & "_kosmo: " & error.msg, QuitFailure)
