# Kosmo work plan

## Lifecycle

- [ ] **Idle Kosmo sessions.** Reproduce the [idle session test](tests/kosmo/lifetimes.nim)
  on macOS with Nim 2.4.4. On 2026-12-16 it failed both on `43468b33` and
  after the agent-session rebase. The application, manager, window and content
  references survived close and reopen. Check standard-menu targets and native
  dispatch captures with a windowless application under ARC. Preserve menu
  commands between windows and verify native and in-window dispatch.
- [ ] **Long sessions.** Extend the [resource lifetime checks](tests/integrations/resourcelifetimes.nim)
  with multiple windows, terminals, Git refreshes, Markdown and editor tabs.
  Capture descriptor types and the failing allocation for the 0.24.0
  “Too many open files” report. The bounded runs have not reproduced it.
  Compare children, owned workers, descriptors and memory after warmup.
- [ ] **Linux watches.** Exercise dmon on newly created nested directories,
  multiple windows, missed events and shutdown before removing forced polling.
## Kosmo sessions and readers

- [ ] Verify [Codex and Claude Code hooks](docs/agent-sessions.md#optional-live-status)
  with both clients. Open Kosmo mid-turn and simulate missed permission,
  stop and interrupt events. Compare **Working** and **Needs input** with
  Codex transcript events and verify that stale status clears.
- [ ] Investigate the intermittent macOS Nim 2.2.12 timeout in
  `Kosmo Git diff::summary and expanded files share wheel scrolling`.
  Capture repository, patch, highlight, Markdown and layout work pending at
  the first `waitForDiff()`. Keep its deadline. Nine retries and a full Kosmo
  run passed after a rebuild without a behavior change.
