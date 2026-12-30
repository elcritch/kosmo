## Compact actions shared by Kosmo's document viewer toolbars.

import sigils/core
import merenda/nimkit/[accessibility, controls, core, drawing, text, themes, view]

const RefreshIconSvg =
  """<svg width="16" height="16" viewBox="0 0 24 24"><path d="M19 4v6h-6l2.4-2.4A6 6 0 1 0 18 12h2a8 8 0 1 1-3.2-6.4L19 4z"/></svg>"""

const SidebarIconSvg =
  """<svg width="16" height="16" viewBox="0 0 24 24"><path fill-rule="evenodd" d="M4 3h16a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zm0 2v14h5V5H4zm7 0v14h9V5h-9z"/></svg>"""

const GearIconSvg =
  """<svg width="16" height="16" viewBox="0 0 24 24"><path fill-rule="evenodd" d="M9.97 4.68L10.24 1.75L13.76 1.75L14.03 4.68L15.75 5.39L18.00 3.51L20.49 6.00L18.61 8.25L19.32 9.97L22.25 10.24L22.25 13.76L19.32 14.03L18.61 15.75L20.49 18.00L18.00 20.49L15.75 18.61L14.03 19.32L13.76 22.25L10.24 22.25L9.97 19.32L8.25 18.61L6.00 20.49L3.51 18.00L5.39 15.75L4.68 14.03L1.75 13.76L1.75 10.24L4.68 9.97L5.39 8.25L3.51 6.00L6.00 3.51L8.25 5.39zM12 8.4a3.6 3.6 0 1 0 0 7.2 3.6 3.6 0 0 0 0-7.2z"/></svg>"""

var gearIcon {.threadvar.}: SvgMtsdfResource
var sidebarIcon {.threadvar.}: SvgMtsdfResource
var refreshIcon {.threadvar.}: SvgMtsdfResource

proc newViewerRefreshButton*(label: string): Button =
  ## Create a compact icon button with a readable accessibility label and tooltip.
  if refreshIcon.len == 0:
    refreshIcon = newSvgMtsdfResource(RefreshIconSvg, "kosmo-viewer-refresh")
  result = newButton(label)
  result.addStyleClass(ToolbarButtonStyleClass)
  result.icon = refreshIcon
  result.accessibilityLabel = label
  result.toolTip = label

proc newViewerSidebarButton*(label: string): Button =
  if sidebarIcon.len == 0:
    sidebarIcon = newSvgMtsdfResource(SidebarIconSvg, "kosmo-viewer-sidebar")
  result = newButton(label)
  result.addStyleClass(ToolbarButtonStyleClass)
  result.icon = sidebarIcon
  result.accessibilityLabel = label
  result.toolTip = label

proc newGearButton*(label: string): Button =
  ## Create a regular button showing a gear.
  if gearIcon.len == 0:
    gearIcon = newSvgMtsdfResource(GearIconSvg, "kosmo-gear")
  result = newButton(label)
  result.icon = gearIcon
  result.accessibilityLabel = label
  result.toolTip = label

proc compactDiagramButtons(textView: View, child: View) {.slot.} =
  # NimKit's shared library doesn't export the diagram view's type.
  let zoom = actionSelector("nimkit.zoomSvg")
  for control in child.subviews():
    if control of Button and Button(control).action == zoom:
      control.addStyleClass(ToolbarButtonStyleClass)

proc useCompactDiagramButtons*(view: MarkdownView) =
  ## Keep the labels of a diagram's zoom buttons visible. NimKit gives the
  ## buttons a small fixed width, which the padding of a regular push button
  ## uses up in most themes. Diagrams join the text view as they scroll in.
  let textView = View(view.textView())
  textView.connect(didAddSubview, textView, compactDiagramButtons)
