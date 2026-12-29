## Document tabs that show a spinner while their document works.

import sigils/core
import merenda/nimkit/core as nimkitCore
import merenda/nimkit/[accessibility, app, containers, controls, themes, view]
import merenda/nimkit/viewgeometry
import ./workspinner

const
  SpinnerSide = 10.0'f32
  SpinnerGap = 2.0'f32
  TabInset = 12.0'f32 ## NimKit's smallest inset between a tab's edge and title.
  CloseButtonReserve = 23.0'f32 ## A leading close button and its spacing.

type
  TabSpinner = tuple[identifier: string, view: WorkSpinner]

  KosmoActivityTabs* = ref object of DocumentTabs
    spinners: seq[TabSpinner]

func workingTabs*(tabs: KosmoActivityTabs): seq[string] =
  ## Identifiers of the tabs that show a spinner.
  for spinner in tabs.spinners:
    result.add spinner.identifier

proc spinner*(tabs: KosmoActivityTabs, identifier: string): WorkSpinner =
  ## The spinner of a working tab, or nil.
  for spinner in tabs.spinners:
    if spinner.identifier == identifier:
      return spinner.view

proc titleLayout(
    tabs: KosmoActivityTabs, index: int
): tuple[inset: float32, color: Color] =
  ## The space before the title, as NimKit's tabs lay it out, and its color.
  let
    item = tabs[index]
    appearance = tabs.effectiveAppearance()
    context = controlStyle(
      srDocumentTab,
      (
        # On this subtype, a bare `selectedIndex` finds the combo box selector.
        if index == DocumentTabs(tabs).selectedIndex: {ssSelected}
        else: {}
      ),
      id = (if item.styleId.len > 0: item.styleId else: tabs.styleId),
      classes = tabs.styleClasses & item.styleClasses,
    )
    text = appearance.resolveTextStyle(context, color(0.2, 0.2, 0.2, 1), insets(0.0))
  result.color = text.color
  result.inset = max(
    TabInset,
    max(appearance.resolveTabViewStyle(context).tabHorizontalPadding, text.insets.left),
  )
  if tabs.allowsClosing() and item.closeable() and
      appearance.resolveKeyword(context, StyleCloseButtonPosition, "right") in
      ["left", "leading"]:
    result.inset += CloseButtonReserve

proc placeSpinners(tabs: KosmoActivityTabs) =
  ## Center each spinner in the inset before its tab's title.
  let viewport = tabs.viewportRect()
  for (identifier, view) in tabs.spinners:
    let index = tabs.find(identifier)
    var frame = Rect()
    if index >= 0:
      let
        tab = tabs.tabRect(index)
        title = tabs.titleLayout(index)
      view.progressColor = title.color
      frame = rect(
        tab.minX + title.inset - SpinnerSide - SpinnerGap,
        tab.minY + (tab.size.height - SpinnerSide) / 2,
        SpinnerSide,
        SpinnerSide,
      )
    # A tab scrolled partly under a scroll button hides its spinner there.
    view.hidden = index < 0 or frame.minX < viewport.minX or frame.maxX > viewport.maxX
    if not view.isHidden:
      view.setFrameFromLayout(frame)

proc tabsScrolled(tabs: KosmoActivityTabs, offset: float32) {.slot.} =
  tabs.placeSpinners()

proc `workingTabs=`*(tabs: KosmoActivityTabs, identifiers: openArray[string]) =
  ## Show a spinner in exactly these tabs.
  if tabs.workingTabs == @identifiers:
    return
  var spinners: seq[TabSpinner]
  for identifier in identifiers:
    var view = tabs.spinner(identifier)
    if view.isNil:
      view = newWorkSpinner("kosmo.tab.working", "Agent working")
      view.working = true
      tabs.addSubview(view)
    spinners.add (identifier, view)
  for spinner in tabs.spinners:
    if spinner.identifier notin identifiers:
      spinner.view.working = false
      spinner.view.removeFromSuperview()
  tabs.spinners = move spinners
  tabs.placeSpinners()

proc initActivityTabsFields*(tabs: KosmoActivityTabs) =
  tabs.initDocumentTabsFields()
  tabs.connect(documentTabsDidScroll, tabs, tabsScrolled)
  let layoutTabs = tabs.localMethod(layoutSubviews())
  let layoutMethod: DynamicMethod = proc(
      self: DynamicAgent, invocation: var Invocation
  ) =
    layoutTabs(self, invocation)
    KosmoActivityTabs(self).placeSpinners()
  discard tabs.replaceMethod(layoutSubviews(), layoutMethod)
