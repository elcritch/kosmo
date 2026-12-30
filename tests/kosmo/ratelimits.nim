## Rate-limit meters from synthetic Codex rollouts and Claude Code events.
import std/[json, os, strutils, tempfiles, times, unittest]
from std/unicode import add
import figdraw
import merenda/nimkit
import pkg/kosmo/ratemeters
import pkg/kosmo/services/agentsessions/ratelimits

proc at(day, hour, minute: int): times.Time =
  dateTime(2026, mDec, day, hour, minute, 0, zone = utc()).toTime()

proc stamp(time: times.Time): string =
  time.utc().format("yyyy-MM-dd'T'HH:mm:ss'.000Z'")

proc window(used: float, minutes: int, resets: int64): JsonNode =
  %*{"used_percent": used, "window_minutes": minutes, "resets_at": resets}

proc snapshot(primary: JsonNode, secondary = newJNull(), id = "codex"): JsonNode =
  %*{
    "limit_id": id,
    "limit_name": newJNull(),
    "primary": primary,
    "secondary": secondary,
    "credits": {"has_credits": true, "unlimited": false, "balance": newJNull()},
    "plan_type": "plus",
    "rate_limit_reached_type": newJNull(),
  }

proc tokenCount(time: times.Time, limits: JsonNode): string =
  $(
    %*{
      "timestamp": time.stamp(),
      "type": "event_msg",
      "payload": {"type": "token_count", "info": newJNull(), "rate_limits": limits},
    }
  ) & "\n"

proc writeRollout(home, day, name, text: string, modified: times.Time) =
  let dir = home / "sessions" / day
  createDir(dir)
  writeFile(dir / name, text)
  setLastModificationTime(dir / name, modified)

suite "Agent rate limits":
  test "Codex windows are classified by length, not by slot":
    let weeklyOnly = snapshot(window(6.0, 10080, 1_798_324_158)).codexRateLimits(1_000)
    check not weeklyOnly.fiveHour.known
    check weeklyOnly.weekly.known
    check weeklyOnly.weekly.usedPercent == 6
    check weeklyOnly.weekly.resetsAt == 1_798_324_158
    check weeklyOnly.planType == "plus"
    check weeklyOnly.observedAt == 1_000

    # Older rollouts report 299 and 10079 minutes for the same windows.
    let both =
      snapshot(window(12.5, 299, 10), window(40.0, 10079, 20)).codexRateLimits(1_000)
    check both.fiveHour.usedPercent == 12.5
    check both.fiveHour.windowMinutes == 299
    check both.weekly.usedPercent == 40

    check snapshot(window(0.0, 0, 10)).codexRateLimits(1_000).isEmpty
    check snapshot(window(5.0, 300, 10), id = "codex_other")
      .codexRateLimits(1_000).isEmpty

  test "the rollout reader takes the newest snapshot across recent date folders":
    let home = createTempDir("codex-limits-", "")
    defer:
      removeDir(home)
    check readCodexRateLimits(home).isEmpty

    # A session started two days ago is still the most recent to report limits.
    # Its padding puts the start of the 256 KiB tail inside a record.
    let padding = $(%*{"type": "response_item", "text": "token_count ".repeat(30_000)})
    writeRollout(
      home,
      "2026/12/18",
      "rollout-long.jsonl",
      tokenCount(at(18, 9, 0), snapshot(window(90.0, 300, 1))) & padding & "\n" &
        tokenCount(
          at(20, 11, 30), snapshot(window(40.0, 300, 2), window(30.0, 10080, 3))
        ),
      at(20, 11, 30),
    )
    writeRollout(
      home,
      "2026/12/19",
      "rollout-day.jsonl",
      tokenCount(at(19, 9, 0), snapshot(window(10.0, 300, 4))) &
        tokenCount(at(20, 11, 0), snapshot(window(25.0, 300, 5))),
      at(20, 11, 0),
    )
    # The newest rollout has a cut-off first record, a token count without
    # limits and a record still being written.
    let writing = tokenCount(at(20, 12, 6), snapshot(window(99.0, 300, 6)))
    writeRollout(
      home,
      "2026/12/20",
      "rollout-new.jsonl",
      "\"type\":\"token_count\",\"rate_limits\":{\"primary\":{}}}}\n" &
        tokenCount(at(20, 12, 5), newJNull()) & writing[0 ..< writing.len - 40],
      at(20, 12, 6),
    )

    let limits = readCodexRateLimits(home)
    check limits.observedAt == at(20, 11, 30).toUnix()
    check limits.fiveHour.usedPercent == 40
    check limits.fiveHour.resetsAt == 2
    check limits.weekly.usedPercent == 30

  test "app-server snapshots merge sparse updates window by window":
    let response = %*{
      "rateLimits": {
        "limitId": "codex",
        "primary": {"usedPercent": 12, "windowDurationMins": 300, "resetsAt": 100},
        "secondary": {"usedPercent": 40, "windowDurationMins": 10080, "resetsAt": 200},
        "planType": "pro",
      },
      "rateLimitsByLimitId": newJNull(),
    }
    var limits = response.codexRateLimits(1_000)
    check limits.fiveHour.usedPercent == 12
    check limits.weekly.usedPercent == 40
    check limits.planType == "pro"

    let update = %*{
      "rateLimits": {
        "primary": {"usedPercent": 15, "windowDurationMins": 300, "resetsAt": 100},
        "secondary": newJNull(),
      }
    }
    check limits.merge(update.codexRateLimits(1_100))
    check limits.fiveHour.usedPercent == 15
    check limits.weekly.usedPercent == 40
    check limits.planType == "pro"
    check limits.observedAt == 1_100

    # A snapshot read before the current one only fills missing windows.
    var stale = AgentRateLimits(observedAt: 900)
    stale.fiveHour = AgentRateWindow(known: true, usedPercent: 80, windowMinutes: 300)
    check not limits.merge(stale)
    check limits.fiveHour.usedPercent == 15
    check limits.observedAt == 1_100

  test "Claude rate limit events update the five-hour and weekly windows":
    proc event(kind, status: string, utilization: JsonNode, resets: int64): JsonNode =
      %*{
        "type": "rate_limit_event",
        "rate_limit_info": {
          "status": status,
          "rateLimitType": kind,
          "utilization": utilization,
          "resetsAt": resets,
        },
        "uuid": "u",
        "session_id": "s",
      }

    var limits: AgentRateLimits
    check limits.applyClaudeRateLimitEvent(
      event("five_hour", "allowed", %0.42, 1_800), 1_000
    )
    check limits.applyClaudeRateLimitEvent(
      event("seven_day", "allowed_warning", %1, 9_000), 1_001
    )
    check limits.fiveHour.usedPercent == 42
    check limits.fiveHour.windowMinutes == 300
    check limits.weekly.usedPercent == 100
    check limits.weekly.windowMinutes == 10080
    check not limits.applyClaudeRateLimitEvent(
      event("seven_day_opus", "rejected", %1.0, 9_000), 1_002
    )
    check not limits.applyClaudeRateLimitEvent(
      event("five_hour", "allowed", %0.42, 1_800), 1_003
    )

    check limits.applyClaudeRateLimitEvent(
      event("five_hour", "rejected", newJNull(), 1_800), 1_004
    )
    check limits.fiveHour.known
    check limits.fiveHour.remainingPercent(1_004) == 0

    # Without a utilization, a later reset only marks a new period.
    check limits.applyClaudeRateLimitEvent(
      event("five_hour", "allowed", newJNull(), 19_800), 20_000
    )
    check not limits.fiveHour.known
    check limits.fiveHour.resetsAt == 19_800
    check limits.weekly.usedPercent == 100

  test "Claude combines plan windows even when the named limit omits usage":
    var limits: AgentRateLimits
    let event = %*{
      "rate_limit_info": {
        "status": "allowed",
        "rateLimitType": "five_hour",
        "resetsAt": 1800,
        "unifiedWindows": {
          "five_hour": {"utilization": 0.21},
          "seven_day": {"utilization": 0.17, "resetsAt": 9000},
          "seven_day_opus": {"utilization": 0.9},
        },
      }
    }
    check limits.applyClaudeRateLimitEvent(event, 1000)
    check limits.fiveHour.remainingPercent(1000) == 79
    check limits.fiveHour.resetsAt == 1800
    check limits.weekly.remainingPercent(1000) == 83
    check limits.weekly.resetsAt == 9000
    check limits.applyClaudeRateLimitEvent(
      %*{"unified_windows": {"seven_day": {"status": "rejected"}}}, 1001
    )
    check limits.weekly.remainingPercent(1001) == 0
    check limits.fiveHour.remainingPercent(1001) == 79

  test "a window whose reset has passed reports its full capacity":
    let window =
      AgentRateWindow(known: true, usedPercent: 70, windowMinutes: 300, resetsAt: 500)
    check window.isKnown(499)
    check window.remainingPercent(499) == 30
    check window.remainingPercent(500) == 100
    check not AgentRateWindow(windowMinutes: 300).isKnown(500)
    check AgentRateWindow(resetsAt: 500).isKnown(500)

  test "full meters show every character in every theme":
    for (caption, name) in [("5h", "Five-hour limit"), ("wk", "Weekly limit")]:
      let
        host = newView(frame = rect(0, 0, 400, 28))
        meter = newRateMeter("meter")
      host.addSubview(meter)
      meter.showWindow(
        caption,
        name,
        AgentRateWindow(known: true, windowMinutes: 300, resetsAt: 500),
        100,
      )
      for theme in SettingsTheme:
        checkpoint theme.themeIdentifier()
        host.appearance = initAppearance(initThemeByName(theme.themeIdentifier()))
        meter.frame = rect(0, 0, meter.preferredWidth(), 28)
        host.layoutSubtreeIfNeeded()
        var texts: seq[string]
        for node in buildRenders(host)[DefaultDrawLevel].nodes:
          if node.kind == nkText:
            var text = ""
            for index in 0 ..< node.textLayout.glyphCount():
              text.add node.textLayout.displayRune(index)
            texts.add text
        check texts == @[caption & " 100%"]
