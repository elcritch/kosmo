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
        let cache = root / osName
        let (output, exitCode) = execCmdEx(
          quoteShellCommand(
            [
              "nim",
              "c",
              "--compileOnly",
              "--hints:off",
              "--os:" & osName,
              "--cc:" & compiler,
              "--nimcache:" & cache,
              "-d:compactDebugSymbols",
              "packaging/install_local.nim",
            ]
          ),
          workingDir = repoRoot,
        )
        checkpoint output
        require exitCode == 0
        let plan = parseFile(cache / "install_local.json")
        require plan["compile"].len > 0
        for compile in plan["compile"]:
          let command = compile[1].getStr().parseCmdLine()
          check debugFlag in command
          if osName == "linux":
            check "-ffunction-sections" in command
            check "-fdata-sections" in command
        let linkCommand = plan["linkcmd"].getStr().parseCmdLine()
        check linkerFlag in linkCommand
        if osName == "linux":
          check "-Wl,--compress-debug-sections=zlib" in linkCommand
