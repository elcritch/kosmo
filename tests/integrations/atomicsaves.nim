import std/[os, sequtils, tempfiles, unittest]

import pkg/kosmo/config

when defined(posix):
  import std/[monotimes, osproc, posix, streams, times]
  import ./fixtures/atomicsavefailure

  proc runSaveFailureProbe(kind, path: string) =
    let process = startProcess(
      getAppFilename(),
      args = @[AtomicSaveFailureProbe, kind, path],
      options = {poStdErrToStdOut},
    )
    try:
      let deadline = getMonoTime() + initDuration(seconds = 60)
      var exitCode = process.peekExitCode()
      while exitCode == -1 and getMonoTime() < deadline:
        sleep(5)
        exitCode = process.peekExitCode()
      doAssert exitCode != -1, "atomic save failure probe timed out"
      let output = process.outputStream().readAll()
      doAssert exitCode == 0, output
    finally:
      if process.peekExitCode() == -1:
        process.kill()
      discard process.waitForExit()
      process.close()

suite "Atomic file saves":
  test "Kosmo creates parent directories and replaces valid configuration":
    let root = createTempDir("merenda-atomic-config-", "")
    defer:
      removeDir(root)
    let path = root / "nested" / "config.json"
    require KosmoConfig(merendaFont: "original").saveKosmoConfig(path)
    let replacement = KosmoConfig(merendaFont: "replacement", merendaFontSize: 18.0)
    check replacement.saveKosmoConfig(path)
    check loadKosmoConfig(path) == replacement
    check toSeq(walkDir(path.parentDir())) == @[(pcFile, path)]

  when defined(posix):
    test "Kosmo preserves saved JSON when a buffered write fails":
      let root = createTempDir("merenda-atomic-config-failure-", "")
      defer:
        removeDir(root)
      let path = root / "config.json"
      let config = KosmoConfig(merendaFont: "original")
      require config.saveKosmoConfig(path)
      let contents = readFile(path)
      runSaveFailureProbe("config", path)
      check readFile(path) == contents
      check loadKosmoConfig(path) == config
      check toSeq(walkDir(root)) == @[(pcFile, path)]
