## Deliver background results in tests that wait without an application loop.

import sigils/threads
import merenda/nimkit

var poller {.threadvar.}: MarkdownView

proc pollMainThread*() =
  ## Deliver worker results to this thread, then run queued main-thread work.
  ##
  ## A shared NimKit library has its own Sigils scheduler. `pollMarkdownParsing` is
  ## its only public call that polls that scheduler, and it works for any view.
  if poller.isNil:
    poller = newMarkdownView()
  discard getCurrentSigilThread().pollAll(NonBlocking)
  discard poller.pollMarkdownParsing()
