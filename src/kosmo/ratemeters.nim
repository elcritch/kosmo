## Small ring meters for an agent account's remaining five-hour and weekly capacity.
import std/[math, times]
import merenda/nimkit/core as nimkitCore
import
  merenda/nimkit/[accessibility, controls, drawing, text, themes, view, viewgeometry]
import kosmo/services/agentsessions/ratelimits

type RateMeter* = ref object of View
  ring: ProgressIndicator
  label*: Label
  caption: string

const
  RingSide = 14.0'f32
  RingGap = 5.0'f32
  LowCapacity = color(0.93, 0.60, 0.18, 1.0)
  ExhaustedCapacity = color(0.86, 0.26, 0.22, 1.0)

protocol RateMeterLayout of ViewLayoutProtocol:
  method layoutSubviews(meter: RateMeter) =
    let size = meter.bounds().size
    meter.ring.setFrameFromLayout(
      rect(0, (size.height - RingSide) / 2, RingSide, RingSide)
    )
    meter.label.setFrameFromLayout(
      rect(
        RingSide + RingGap,
        0,
        max(0.0'f32, size.width - RingSide - RingGap),
        size.height,
      )
    )

proc newRateMeter*(identifier: string): RateMeter =
  result = RateMeter(ring: newProgressIndicator(), label: newLabel())
  result.initViewFields()
  discard result.withProtocol(RateMeterLayout)
  result.ring.progressIndicatorStyle = pisRing
  result.accessibilityIdentifier = identifier
  result.addSubview(result.ring)
  result.addSubview(result.label)
  result.hidden = true

proc resetDescription(resetsAt, now: int64): string =
  if resetsAt <= now:
    return
  let at = fromUnix(resetsAt).local()
  result = (
    if resetsAt - now < 24 * 60 * 60: "resets at " & at.format("HH:mm")
    else: "resets " & at.format("ddd HH:mm")
  )

proc remaining*(meter: RateMeter): float32 =
  ## The capacity the ring shows, as a fraction from 0 to 1.
  meter.ring.value

proc preferredWidth*(meter: RateMeter): float32 =
  ## The width that fits a full reading, such as "5h 100%", in the current
  ## theme and font. It doesn't change as the capacity runs down.
  let
    label = meter.label
    style = label
      .effectiveAppearance()
      .resolveTextFieldStyle(
        controlStyle(
          srTextField,
          label.widgetStateSet(),
          id = label.styleId,
          classes = label.styleClasses,
        )
      ).text
    text = textNaturalSize(meter.caption & " 100%", style).width
  # Round up so that pixel alignment can't clip the last character.
  ceil(RingSide + RingGap + style.insets.left + text + style.insets.right) + 1

proc showWindow*(
    meter: RateMeter, caption, name: string, window: AgentRateWindow, now: int64
) =
  ## Show the capacity left in `window` as a ring and a percent label, such
  ## as "5h 82%". Hide the meter until a client reports the window.
  meter.hidden = not window.isKnown(now)
  if meter.isHidden:
    return
  meter.caption = caption
  let
    left = window.remainingPercent(now)
    percent = $int(round(left)) & "%"
  meter.ring.value = left / 100
  meter.ring.progressColor = (
    if left <= 10: ExhaustedCapacity
    elif left <= 25: LowCapacity
    else: color(0, 0, 0, 0)
  )
  meter.label.text = caption & " " & percent
  var description = name & ": " & percent & " left"
  let reset = resetDescription(window.resetsAt, now)
  if reset.len > 0:
    description.add ", " & reset
  meter.toolTip = description
  meter.accessibilityLabel = description
