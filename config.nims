--define:
  useMalloc
--mm:
  arc
--threads:
  on
--define:
  release
--mangle:
  cpp
--debugger:
  native
--exceptions:
  goto
--stacktrace:
  off
--path:
  "src/"
--nimcache:
  "deps/.nimcache"
when defined(ios):
  # libbacktrace builds for the host. Keep iOS binaries self-contained.
  switch("stackTrace", "on")
  switch("lineTrace", "on")
  # The iOS arm64 baseline does not promise the CRC instructions used by zippy.
  switch("define", "zippyNoSimd")
elif defined(windows) and defined(vcc):
  # Use the configured Developer shell directly; vccexe expands response files
  # into command lines that exceed Windows' limit for large applications.
  switch("vcc.exe", "cl.exe")
  switch("vcc.linkerexe", "cl.exe")
  # MSVC emits PDBs; GNU libbacktrace expects DWARF and a GNU unwinder.
  switch("stackTrace", "on")
  switch("lineTrace", "on")
else:
  switch("define", "nimStackTraceOverride")
  # Merenda's config, which Nim also reads for the NimKit build, adds this import.
  when not defined(merendaBuildingNimkit):
    switch("import", "libbacktrace")

when defined(windows) and defined(gcc):
  # The C linker needs libstdc++ for libbacktrace's demangler. Select the
  # static archives explicitly: -static-libstdc++ only affects g++'s own link.
  switch("passL", "-static-libgcc")
  switch("passL", "-Wl,-Bstatic -lstdc++ -lwinpthread -Wl,-Bdynamic")

when defined(freebsd):
  --define:
    libbacktraceUseSystemLibs

when defined(linux) and defined(gcc):
  # GCC 15 promotes Siwin's generated typed-empty-sequence pointer warning to an error.
  switch("passC", "-Wno-error=incompatible-pointer-types")

when defined(debugSymbols) and defined(noDebugSymbols):
  quit "Choose either -d:debugSymbols or -d:noDebugSymbols"

when defined(noDebugSymbols):
  switch("debugger", "off")
elif not defined(debugSymbols) and not defined(library) and
    not defined(merendaBuildingNimkit) and not compileOption("noMain"):
  # Keep native line information for stack traces.
  for key in ["clang.options.debug", "clang.cpp.options.debug"]:
    put(key, get(key) & " -gline-tables-only")
  for key in ["gcc.options.debug", "gcc.cpp.options.debug"]:
    put(key, get(key) & " -g1")
  when defined(macosx) and not defined(ios):
    switch("passL", "-Wl,-dead_strip")
  elif defined(linux):
    switch("passC", "-ffunction-sections -fdata-sections")
    switch("passL", "-Wl,--gc-sections -Wl,--compress-debug-sections=zlib")

# FigDraw owns Vulkan dispatch and loads the driver lazily. Disable the Vulkan
# bindings' process-wide eager loader so missing drivers can fall back to OpenGL.
switch("define", "vkCustomLoader")

# Give bounded TextMate regex probes room for generated native declarations.
switch("define", "MatterTimedRegexStepLimit=100000")

when not defined(ios) and not defined(figdrawTextBackend):
  when defined(harfbuzzyStatic) or defined(features.harfbuzzy.static):
    # FigDraw defaults static builds to Pixie; retain shaping in bundled builds.
    switch("define", "figdrawTextBackend=harfbuzzy")
  else:
    switch("define", "figdrawTextBackend=harfnim")

switch("define", "moe.embedded")
switch("define", "features.moe.matter")

import std/[os, strutils]
when fileExists("deps/merenda/src/merenda/build/tasks.nims"):
  include "deps/merenda/src/merenda/build/tasks.nims"

when defined(macosx) and defined(figdraw.moltenvkBrew):
  let moltenVkPrefix = gorgeEx("brew --prefix molten-vk").output.strip()
  if moltenVkPrefix.len == 0:
    quit "figdraw.moltenvkBrew requires Homebrew molten-vk"
  switch("passL", "-Wl,-rpath," & moltenVkPrefix & "/lib")

proc localAppTask(action: string) =
  var flags = (when defined(skipAtlas): " --skip-atlas" else: "")
  when defined(skipBuild):
    flags.add " --skip-build"
  when defined(debugSymbols):
    flags.add " --debug-symbols"
  elif defined(noDebugSymbols):
    flags.add " --no-debug-symbols"
  exec(
    quoteShell(getCurrentCompilerExe()) &
      " r --skipParentCfg --hints:off --nimcache:deps/.nimcache/local-apps" &
      " packaging/install_local.nim " & action & flags
  )

task build_kosmo, "build Kosmo in build/kosmo":
  localAppTask("build")

task install_kosmo, "build and install Kosmo for the current user":
  localAppTask("install")

when defined(nimkitTerminalTrace):
  switch("define", "terminexTrace")

when defined(merenda.devControl):
  switch("define", "figdraw.vulkanReadback=on")
