# Kosmo

![Kosmo’s robot eating chocolate on a keyboard beside a planet wearing the Nim crown](data/kosmo-banner-orbit-crown.png)

Kosmo aims to be the best code editor in the cosmos! Kosmo already supports a wide
range of features that you've come to expect from VSCode - except without the bloatware and endless notifications.

It's a desktop code editor for people who've done it all. It's for those who work with Vim keys or those who prefer standard editors. It supports terminals as first class tabs but also aims to support convenient GUI interfaces with features like fast memory-efficient realtime Git-diff viewing.

There's built in support for a number of useful features already:

- Support for language syntax using TextMate Grammars with online search
- Full multi-threading for syntax highlighting, file search, etc - stay fast 
- Fast GPU accelerated rendering aiming for > 100Hz FPS
- Git-diff viewer with support for branches, auto refresh, collapsable diffs
- CLI tool to open new files, windows, new intances, etc (see `kosmo --help`)
- Support tmux for seemless persistent remote sessions in the terminal (`kosmo --tmux ...`)
- Fast and smooth Chat UI view for working with Claude and Codex
- Remote agent sessions in Chat UI with `kosmo-remote`
- Classic macOS like sticky notes (?!)
- Plus many more!

Kosmo began as an app in the [Merenda](https://github.com/elcritch/merenda)
repository and split into its own project with version 1.0.0. Written in Nim,
Kosmo still uses Merenda for its desktop interface on macOS, Linux, FreeBSD,
and Windows. [Moe](https://github.com/fox0430/moe) provides the Vim-style
editing engine.

Kosmo is largely agentic written but *not vibe coded*. I continually review the
code, the architecture, and built on many years now trying to build better GUI
library with Nim to enable making better apps. Given the rate of AI model
development, who knows, perhaps that'll actually be more harmful than good but
hey. ;)

Agents allowed me to achieve this by building what I wanted to see
in the core of Merenda/NimKit and Kosmo. Though human collaborators have been very helpful with testing and feedback!

PR's and issues welcome!

## Install

To install the latest Kosmo release on macOS, Linux, or FreeBSD, run

```sh
curl -fsSL https://raw.githubusercontent.com/elcritch/kosmo/main/install.sh | bash
```

For SSH agent sessions, install the `kosmo-remote` helper on the remote host

```sh
curl -fsSL https://raw.githubusercontent.com/elcritch/kosmo/main/install_remote.sh | sh
```

Both installers download and verify the release for the host's platform. Set
`KOSMO_VERSION` to a release tag to install a specific version. See the
[installation guide](docs/releasing-kosmo.md#installing-and-updating) for
installation paths and other options.

## Build and run

Use Nim 2.4.4 or newer and [Atlas](https://github.com/nim-lang/atlas) 0.17.0 or newer.

```sh
git clone https://github.com/elcritch/kosmo.git
cd kosmo
atlas install -tuk
atlas-run build
./kosmo .
```

Run `nim install_kosmo` to install the desktop app and the `kosmo` command for
your user. See the [installation guide](docs/releasing-kosmo.md#installing-and-updating)
for build tools, binary installers, and updates.

It's not regularly tested but `nimble setup` should work as well with Nimble >= 0.28.

## Eye Candy

<img width="1796" height="1147" alt="Screenshot 2026-12-21 at 4 31 54 PM" src="https://github.com/user-attachments/assets/fceb4d11-4b5e-447c-83be-59e974209806" />
<img width="1796" height="1147" alt="Screenshot 2026-12-21 at 4 32 09 PM" src="https://github.com/user-attachments/assets/32bb6060-34fb-49c9-95e1-3e1948e5d3c6" />
<img width="1840" height="1191" alt="Screenshot 2026-12-21 at 4 32 25 PM" src="https://github.com/user-attachments/assets/d45d1b75-5db7-4170-9703-d09d6039171c" />
<img width="1840" height="1191" alt="Screenshot 2026-12-21 at 4 33 06 PM" src="https://github.com/user-attachments/assets/94c0d3ca-270a-48d0-a7a4-1538894c1700" />
<img width="1840" height="1191" alt="Screenshot 2026-12-21 at 4 31 41 PM" src="https://github.com/user-attachments/assets/1f23cbd2-329c-4db0-b0c1-8b861c044fda" />


## Find your way around

Press **Cmd-P** on macOS or **Ctrl-P** elsewhere to open a file by name.
In the same box, type `>split` to find the split commands, or just `>` to
browse all commands and their current shortcuts. You can keep a test beside
its implementation, or open a second project in the same window.

| Action | macOS | Linux, FreeBSD, Windows |
| --- | --- | --- |
| Find in files | Cmd-Shift-F | Ctrl-Shift-F |
| Open a terminal | Cmd-Shift-T | Ctrl-Shift-T |
| Review the Git diff | Cmd-Shift-D | Ctrl-Shift-D |
| Browse GitHub issues and pull requests | Cmd-Shift-H | Ctrl-Shift-H |
| Open agent sessions | Cmd-Shift-K | Ctrl-Shift-K |
| Switch between Markdown source and preview | Cmd-Shift-M | Ctrl-Shift-M |

In the file browser, use `j` and `k` to move and `h` and `l` to collapse and
expand folders. The [shortcut guide](docs/shortcuts.md) covers Vim commands,
pane navigation, and custom bindings.

## Work from the shell

Pass a folder, a file, or a location from a compiler message. Line and column
numbers start at one.

```sh
kosmo .
kosmo src/kosmo.nim:3
kosmo --add ../merenda
```

Pipe a patch into a diff tab, or give Kosmo a command it can rerun when
you refresh the tab. You can also open command output as a text document.

```sh
git diff --staged | kosmo --diff
kosmo --diff -c 'git diff main...HEAD'
git log --oneline -20 | kosmo --file:txt
```

On POSIX systems, `kosmo --tmux work` opens each tmux pane in its own tab.
Add `--ssh me@devbox` to attach on another machine. See the
[workspace guide](docs/kosmo-workspace.md) for tmux, image tabs, SVG and
Mermaid previews, and sticky notes that reopen with a project.

## Work with coding agents

Open **File → Show Agent Sessions** to read the current project’s Codex and
Claude Code history. Local transcripts are readable even when the clients
aren’t running. Expand a command to inspect its output or review the edits
from a turn in the diff viewer.

To start a chat, choose a client and profile, then click **New**. On macOS
and Linux you can also connect to a project over SSH and use the tools and
profiles installed on that host. The [agent guide](docs/agent-sessions.md)
covers client setup, the `kosmo-remote` helper, and reconnecting to a session.

## Tests

Run `atlas-run tests` from the repository root. Select `atlas-run tests kosmo`
for editor tests or `atlas-run tests integrations` for native windows, child
processes, and the SSH helper. The GUI tests require a desktop or Xvfb on Linux.

## License

Kosmo is licensed under [GPL-3.0](LICENSE). See the [bundled font notices](data/FONT-LICENSES.md).
