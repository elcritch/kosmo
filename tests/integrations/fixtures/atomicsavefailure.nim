## Dispatch before integration suites so file-size limits affect only this child.

when defined(posix):
  import std/[os, posix, strutils]

  import pkg/kosmo/config

  const AtomicSaveFailureProbe* = "--merenda-atomic-save-failure"

  var fileSizeLimit {.importc: "RLIMIT_FSIZE", header: "<sys/resource.h>".}: cint

  proc probeFailedSave(kind, path: string) =
    var limit: RLimit
    doAssert getrlimit(fileSizeLimit, limit) == 0
    limit.rlim_cur = 64
    doAssert setrlimit(fileSizeLimit, limit) == 0
    discard signal(SIGXFSZ, SIG_IGN)

    case kind
    of "config":
      let config = KosmoConfig(merendaFont: "replacement")
      doAssert not config.saveKosmoConfig(path)
    else:
      doAssert false, "unknown atomic save probe: " & kind

  if paramCount() == 3 and paramStr(1) == AtomicSaveFailureProbe:
    probeFailedSave(paramStr(2), paramStr(3))
    quit(0)
