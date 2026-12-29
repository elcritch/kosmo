## A spinner that runs its own animation in whichever window shows it.

import std/times
import sigils/core
import merenda/nimkit/[accessibility, app, controls, responder, view]

type WorkSpinner* = ref object of ProgressIndicator
  animation: Animation

protocol WorkSpinnerHitTesting of ViewProtocol:
  method pointInside(spinner: WorkSpinner, point: Point): bool =
    # Clicks and drags belong to the control that the spinner sits on.
    false

proc moveAnimation(spinner: WorkSpinner, owner: Responder) {.slot.} =
  # Tabs and panels can be detached or moved to another window during work.
  let previous = spinner.window()
  if spinner.animation.isRunning() and previous of Window:
    discard Window(previous).stopAnimation(spinner.animation)
  if spinner.animating and owner of Window:
    discard Window(owner).startAnimation(spinner.animation)

proc advance(spinner: WorkSpinner, phase: float32) {.slot.} =
  spinner.animationPhase = phase

proc `working=`*(spinner: WorkSpinner, working: bool) =
  ## Show and run the spinner, or stop and hide it.
  if spinner.animating == working:
    return
  spinner.hidden = not working
  if working:
    spinner.startAnimation()
  else:
    spinner.stopAnimation()
  spinner.moveAnimation(spinner.window())

proc newWorkSpinner*(identifier, label: string): WorkSpinner =
  result = WorkSpinner()
  result.initProgressIndicatorFields()
  result.accessibilityIdentifier = identifier
  result.accessibilityLabel = label
  result.progressIndicatorStyle = pisSpinning
  result.indeterminate = true
  result.displayedWhenStopped = false
  result.hidden = true
  discard result.withProtocol(WorkSpinnerHitTesting)
  result.animation = newAnimation(initDuration(seconds = 1), loopCount = -1)
  result.animation.cadence = spinnerCadence()
  result.animation.connect(progressChanged, result, advance)
  result.connect(viewWillMoveToWindow, result, moveAnimation)
