# Changes

## 1.3.5

- Click GitHub headings to expand or collapse each section. Open the project
  from the top of the view or follow the GitHub link inside each issue or PR.
  Pull requests also link to their current head commit.
- Reuse window icons, keep one copy of the editor's syntax grammar sources,
  and release language server data and command handlers when a project closes.
- Git Diff now uses the right-hand branch's own checkout for `^*`, including
  uncommitted changes in linked worktrees.
- Clear stale Codex activity indicators when a client exits without writing
  a final turn event.
- Release chat history rows when closing a tab and keep chat navigation out of
  the window's undo history.
- Update Merenda to release closed project windows and their view trees. The
  update also reduces memory use when drawing rich text and tables, including
  in Markdown previews.
- Release old Metal drawables after window resizes on macOS while keeping
  redraws synchronized with the window size.
- Keep pull request disclosure controls visible while the GitHub view refreshes.

## 1.3.4

- Fixed a freeze that could leave tab shortcuts, menu actions, and progress
  indicators unresponsive after a background update failed.
- Incomplete hunk headers in piped Git diffs remain readable.
- The file browser skips redundant Git scans when builds change ignored files.
- On macOS, adding and removing watched folders no longer waits for filesystem
  events on the UI thread.

## 1.3.3

- Update Merenda to 0.40.9.
- Fixed a freeze that could leave tab shortcuts and editor content unresponsive
  after opening a Markdown file that ends in a blank line.
- Click a pull request title in the GitHub view to open it on GitHub. Use the
  disclosure arrow to expand or collapse its details.

## 1.3.2

- Markdown previews and agent chats scroll more smoothly under CPU load with
  Merenda 0.40.7.
- Right-click a project root in the file browser and choose **GitHub** to open its
  issues and pull requests.
- Choose **Open Terminal** from a project root’s context menu to start an
  integrated terminal in that directory.

- Choose **Detach Worktree** in the file browser’s Git menu under **Repository**
  to release the checked-out branch while keeping the current commit and local edits.

## 1.3.1

- Windows downloads are paused while its known issues are fixed, and were removed
  from earlier releases.
- Reopen one of your last ten projects from **File → Open Recent Project**.
- Submenus, such as **Window → Focus Panel**, are no longer hidden when the menu
  bar is inside the window, as on Linux and Windows.
- FreeBSD releases have a separate debug symbols download, as on the other
  platforms, which makes the app download smaller.
- Local builds and installs omit debug symbols by default. Pass
  `-d:debugSymbols` for compact symbols with source locations or add
  `-d:fullDebugSymbols` for detailed local variables and types.

## 1.3.0

- Choose a branch checked out in another worktree from the file tree's branch
  menu to switch the window to that worktree. The project folders and open files
  move to its versions, and files it doesn't have stay open. Worktrees without
  a branch are listed too.
- Removing a worktree is no longer refused because an open folder's name starts
  with the worktree's name.
- In Git Diff, choose **fork point** to compare from where a branch left `main`,
  `master`, or `devel`. **Tip** is now `~0` and `^` is now `~1`.
- Claude Code chats are listed again for a project opened through a symlink.
- Agent tabs show a spinner while one of their chats works.
- A chat whose turn ended keeps its spinner while background tasks or subagents
  still run. **Stop** becomes **Stop Background**, with **Send** beside it.
- The file tree shows a spinner beside the branch menu while a Git operation,
  such as a branch switch or pull, runs.
- When an update is available, choose **Install Now and Relaunch** to update and
  reopen your folders and files. Settings → Updates can turn the automatic check
  off.
- `nim install_kosmo` and `nim build_kosmo` download Merenda's prebuilt NimKit
  library instead of compiling it, unless Merenda has local changes or no
  matching release.
- Mermaid and SVG zoom buttons keep their labels in every theme.
- The chat's usage meters no longer cut off "100%".

## 1.2.3

- Update Merenda to 0.40.5.
- Split Markdown previews of the same file share one parsed document in released
  builds.

## 1.2.2

- Update Merenda to 0.40.2 and Moe to its current development version.
- Add Windows 11 and GTK4 themes, each with a dark variant.
- Double-click selects a word and triple-click selects a paragraph in terminals,
  including across wrapped lines. Wrapped terminal links stay clickable.
- Menus and submenus adjust their placement near window edges.
- On macOS, Control-A and Control-E move to the ends of the logical line in
  multiline text fields such as the chat draft.
- Linux and FreeBSD builds need OpenSSL 3. `kosmo-remote` does not.
- Restore the release builds that failed for 1.2.1.
- Pin Moe to a tested commit, so `nim install_kosmo` works in source checkouts
  that already have an older Moe.
- CI builds the Windows tests on Linux under Wine and runs them on Windows.
- CI reuses compiler output from the latest `main` build.

## 1.2.1

- Keep the chat options menu inside the chat panel near the right window edge.

## 1.2.0

- About Kosmo shows the Merenda NimKit version and links to its repository.
- In Git Diff, choose Root and Tip on the same branch to see all its committed
  changes. Use `^`, `~2`, and `~3` to select earlier commits.
- Keep Claude Code background subagents active across follow-up messages.
  Update `kosmo-remote` on SSH hosts to get the same fix there.
- Request background windows for native tests when Merenda supports it.
- Claude Code shows five-hour and weekly account usage when available.
- Steering uses the Claude ACP adapter's live steering request when supported.
  Native Claude Code shows when it has queued a follow-up.
- Active chats check for replies more often. Compatible Claude Code chats
  keep the client ready for the next message.
- The session menu identifies SSH hosts and lets you change a new or idle
  chat's working directory. Update `kosmo-remote` to use this over SSH.
- The editor shows pending Vim keys and clickable fold arrows. Moe's
  `:picker grep_string` opens Find in Files. Unchanged grid cells skip redraw
  in the native view.

## 1.1.0

- Git services, workspace discovery, and project file search now live in Kosmo.
- Editing earlier lines in a long chat draft keeps the viewport steady.
- Markdown toolbar buttons match the height of the other viewer toolbars.
- Settings buttons keep their natural size as the window is resized.

## 1.0.1

- Document the desktop and remote helper installers.
- Release builds use the prebuilt NimKit library and bindings from the matching
  Merenda release instead of compiling NimKit on each platform.

## 1.0.0

- Kosmo now builds and releases independently of Merenda. Agent sessions and SSH projects are available under `kosmo/services`.

## 0.38.6

- Kosmo can run Claude Code and Codex [over SSH](docs/agent-sessions.md#chats-over-ssh)
  on macOS and Linux. Remote chats use the host's profiles and can reconnect
  to active turns and approvals. Direct mode is available when the host
  cannot keep a persistent helper running. The agent menu lists SSH aliases
  and recent remote projects without polling hosts.
- Run `install_remote.sh` on macOS, Linux or FreeBSD to install
  `kosmo-remote` from the matching release archive.
- Windows releases now ship a single amd64 app archive and its debug symbols.

- Drag queued messages in Kosmo to change their send order. Select a row
  and click **Edit** to change its text or settings in the composer.
- Kosmo runs several chats at once, each with its own client. A Codex chat
  can start while a Claude Code turn runs.
- Codex subagents and background commands keep running after the turn that
  started them ends. Kosmo used to end the client and interrupt them. The
  composer shows what still runs, and a follow-up reuses the same client.
- Right-click a chat in Kosmo's history to open it, continue it in a
  terminal, stop its turn or background work, copy its ID, resume command or
  transcript path, or show its transcript in Finder.
- Choose Claude Code or Codex and a profile in the toolbar, then click
  **New** to start a chat. Both agents are available regardless of the
  history filter. Rings beside Send show the displayed account's remaining
  five-hour and weekly limits.
  [Agent sessions](docs/agent-sessions.md#accounts)
- Kosmo keeps chat settings above the progress and send controls at every
  pane width. Codex chats offer Standard and Priority processing.
- Kosmo uses ACPort for live chats when a Codex or Claude ACP adapter is
  installed. Local transcripts and Git snapshots still power history and diffs.
- Links in Kosmo chats open local files in the editor and web pages in the
  default browser.
