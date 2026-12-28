## Observable command completion for tests of the asynchronous terminal API.
import std/[monotimes, os, strutils, times, unittest]
import sigils/threads
import terminex/termscreen
import merenda/nimkit
import ./nimkitexports

proc screenText*(session: TerminalViewSession): string =
  ## Scrollback and screen text, without trailing blank lines.
  var lines: seq[string]
  for row in 0 ..< session.screenInfo().totalLineCount:
    var text = ""
    for cell in session.lineAtAbsolute(row):
      if not cell.cellContinuation:
        text.add(if cell.cellText.len > 0: cell.cellText else: " ")
    lines.add text.strip(leading = false, chars = {' '})
  while lines.len > 0 and lines[^1].len == 0:
    lines.setLen(lines.len - 1)
  lines.join("\n")

when HasTerminalSessionState:
  proc waitForCommands*(session: TerminalViewSession) =
    let deadline = getMonoTime() + initDuration(seconds = 10)
    while session.pendingCommands() > 0 and getMonoTime() < deadline:
      discard getCurrentSigilThread().pollAll(NonBlocking)
      discard session.poll()
      sleep(1)
    require session.pendingCommands() == 0

  proc pollSettled*(view: TerminalView): TerminexPollResult =
    view.session().waitForCommands()
    view.poll()

  proc closeAndWait*(session: TerminalViewSession) =
    session.close()
    session.waitForCommands()
