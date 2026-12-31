## Keep errors from Kosmo's queued work inside the executable's Nim runtime.
## With shared NimKit, the library can run many more callbacks before app.run
## returns to the client and notices an exception left pending by a closure.

import std/times
import pkg/chronicles
import merenda/nimkit/mainthread

proc reportFailure(operation: string) =
  let failure = getCurrentException()
  error "Kosmo UI callback failed", operation = operation, kind = $failure.name,
    detail = failure.msg, trace = failure.getStackTrace()

proc scheduleUiWork*(operation: string, work: proc(): bool {.closure.}) =
  ## Drop only the failed continuation. A successful chunk chooses whether
  ## to run again, just as it would when queued directly with NimKit.
  scheduleMainThreadWork do() -> bool:
    try:
      result = work()
    except CatchableError, Defect:
      reportFailure(operation)
      result = false

proc scheduleUiTimer*(
    operation: string, delay: Duration, fire: proc() {.closure.}
): proc() {.closure.} =
  ## Preserve NimKit's cancellation handle and contain failures at the call
  ## site. A panic in code compiled with --panics:on is still fatal.
  result = scheduleMainThreadTimer(delay) do():
    try:
      fire()
    except CatchableError, Defect:
      reportFailure(operation)
