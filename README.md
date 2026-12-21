# Kosmo

Kosmo is a desktop code editor for people who work with Vim keys, a shell,
and Git. Open a project and put your source, a running terminal, and the diff
you’re reviewing in the same window. You can also follow a Codex or Claude Code
session alongside the files it changes.

Say a test fails and prints a stack trace. Press **Shift-F6** in the terminal.
Kosmo labels the file locations on screen. Type a label to jump to that line,
fix the code, then switch back to the terminal to rerun the test. The same
hints let you open a URL with **F6** or copy a word with **Alt-F6**.

Kosmo began as an app in the [Merenda](https://github.com/elcritch/merenda)
repository and split into its own project with version 1.0.0. Written in Nim,
Kosmo still uses Merenda for its desktop interface on macOS, Linux, FreeBSD,
and Windows. [Moe](https://github.com/fox0430/moe) provides the Vim-style
editing engine.

## Build and run

Use Nim 2.4.4 or newer and [Atlas](https://github.com/nim-lang/atlas).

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
