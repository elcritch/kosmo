## NimKit functions that tests need but its shared library does not export yet.
##
## Add these to Merenda's `nimkit/bindings/*_dynlib.json`. Each check looks for
## the functions, so its tests start running again once Merenda exports them.
import std/unittest
import merenda/nimkit

const
  ## Whether the tests use Merenda's shared library instead of its source.
  UsesSharedNimKit* = defined(merendaNimkitDynlib)
  ## `poll`, `pendingCommands`, `state`, `running` and `exitCode` from
  ## `terminex/threaded` for `TerminalViewSession`.
  HasTerminalSessionState* = compiles(
    block:
      let session = default(TerminalViewSession)
      discard session.poll()
      discard session.pendingCommands()
      discard session.state()
      discard session.running()
      discard session.exitCode()
  )
  ## `nativeWindowOrNil` from `merenda/nimkit/app/windows`.
  HasNativeWindowAccess* = compiles(default(Window).nativeWindowOrNil())
  ## FigDraw's `hasImage` and `clearImageCache` for the library's own image cache.
  ## Importing FigDraw reaches a separate cache that the library never fills.
  HasImageCache* = not UsesSharedNimKit

template testNeeding*(exported: static bool, name: string, body: untyped) {.dirty.} =
  ## Report the test as skipped when NimKit does not export what it needs.
  test name:
    when exported:
      body
    else:
      skip()
