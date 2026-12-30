when defined(macosx) or defined(linux):
  import std/[json, os, osproc, tempfiles, unittest]

  suite "Compact debug symbols":
    test "Nim selects the native debug and linker flags for each toolchain":
      let root = createTempDir("kosmo-compact-symbols-", "")
      defer:
        removeDir(root)
      const repoRoot = currentSourcePath().parentDir.parentDir.parentDir

      for (osName, compiler, debugFlag, linkerFlag) in [
        ("macosx", "clang", "-gline-tables-only", "-Wl,-dead_strip"),
        ("linux", "gcc", "-g1", "-Wl,--gc-sections"),
      ]:
        for mode in ["default", "debugSymbols", "noDebugSymbols"]:
          let cache = root / osName / mode
          var args = @[
            "nim",
            "c",
            "--compileOnly",
            "--hints:off",
            "--os:" & osName,
            "--cc:" & compiler,
            "--nimcache:" & cache,
          ]
          if mode != "default":
            args.add "-d:" & mode
          args.add "packaging/install_local.nim"
          let (output, exitCode) =
            execCmdEx(quoteShellCommand(args), workingDir = repoRoot)
          checkpoint output
          require exitCode == 0
          let plan = parseFile(cache / "install_local.json")
          require plan["compile"].len > 0
          let command = plan["compile"][^1][1].getStr().parseCmdLine()
          let linkCommand = plan["linkcmd"].getStr().parseCmdLine()
          check (debugFlag in command) == (mode == "default")
          check (linkerFlag in linkCommand) == (mode == "default")
          if mode != "default":
            check ("-g" in command or "-g3" in command) == (mode == "debugSymbols")
          if osName == "linux" and mode == "default":
            check "-ffunction-sections" in command
            check "-fdata-sections" in command
            check "-Wl,--compress-debug-sections=zlib" in linkCommand
