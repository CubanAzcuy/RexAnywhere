# RexAnywhere in a terminal

`rexanywhere` is the app drawn as text: a Rex server's sessions, tabs and terminals as a tree on the left, and the selected
terminal's text on the right, where you reply to it, answer the question it asks, or send it a key. It runs in any terminal, also
inside a Rex terminal, where it shows the server it runs in.

It is the same app as on a phone. The presenters, the Rex protocol, the WebSocket code and the repositories are the ones every
other platform uses, unchanged; only the screens are new, written with
[swift-multiplatform-terminal](https://github.com/CubanAzcuy/swift-multiplatform-terminal).

## Build and run

```sh
platform/terminal/build.sh              # builds and copies the command to ~/.local/bin (or $REXANYWHERE_BIN)
~/.local/bin/rexanywhere                # the server used last, else the Rex this terminal runs in
~/.local/bin/rexanywhere --read-only    # only look: nothing is typed, sent, started or closed
~/.local/bin/rexanywhere --server mac-mini:7777
~/.local/bin/rexanywhere --data ~/somewhere/else
~/.local/bin/rexanywhere --help
```

No keys are needed. The script takes the build lock itself (`~/Library/Caches/sm-build.lock`): don't wrap it in another.
By hand, with the libraries side by side:

```sh
export SWIFT_MULTIPLATFORM_LOCAL=~/Documents/git/sm-work/repos COMPOSE_PLATFORM=terminal
lockf -k ~/Library/Caches/sm-build.lock swift build -j 3 --product rexanywhere
lockf -k ~/Library/Caches/sm-build.lock swift test -j 3          # the terminal's tests (tests/terminal)
COMPOSE_PLATFORM=none swift test                                  # the tests of the logic, as before
```

Without `SWIFT_MULTIPLATFORM_LOCAL` the libraries come from GitHub (private repositories of CubanAzcuy).

## Which server

1. `--server ADDRESS`, which is saved and is the one used from then on;
2. else the server used last;
3. else, in a Rex terminal, the Rex it runs in (`REX_SERVER`), saved as "This computer";
4. else the list of servers, with a field for an address.

The saved servers are one file, `servers.json`, in the terminal's own folder (`~/Library/Application Support/rexanywhere-terminal`
on a Mac, `$XDG_DATA_HOME/rexanywhere-terminal` on Linux, `%LOCALAPPDATA%\rexanywhere-terminal` on Windows), or in `--data FOLDER`.
It never reads or writes the desktop app's settings (`dev.rexanywhere.app`), and refuses that folder when asked for it.

A server behind a proxy that asks for a sign-in is given as `https://name:password@host`. The field does not hide what is typed, and
the password is saved in `servers.json`, which only its owner may read; the list of servers does not show it.

## Keys

| Where | Key | What it does |
|---|---|---|
| Tree | ↑ ↓ PgUp PgDn Home End | Move. The text of the terminal the selection rests on opens beside the tree |
| | Enter, →, Tab | Give the keys to the terminal's panel |
| | `a` | Open the first terminal that needs you |
| | `n`, `N` | A new tab in the selected session; a new session |
| | `r` | Rename the selected tab, or the tab of the selected terminal: Enter renames, Esc leaves it |
| | `x` | Close the selected terminal or session, after asking |
| | `s` | The list of servers |
| | Esc, Esc | Quit |
| Terminal | typing, Enter | A reply: pasted into the terminal, then Enter |
| | `^K` | Send a key the field cannot type: Esc, Tab, arrows, `^C`, … |
| | PgUp PgDn | Read back and forth; at the top, earlier text is fetched |
| | Esc, Tab | Back to the tree |
| A question | ↑ ↓ Enter, or `1`–`9` | Answer it: the answer's digit is sent |
| | `r` | The reply field instead |
| New terminal | ↑ ↓ in Command | Go through `claude`, `codex`, `opencode`, `pi` |
| | Tab, Enter, Esc | Next field; start; back |
| Servers | Enter, `d`, Tab | Connect; forget (after asking); list or field |
| Anywhere | `^C` | Quit |

A row is named as in the rest of the app: by its Rex tab's name, else the terminal's own, else its program's title. After a given
name comes the task, so a long row loses the end of the task first. A split tab's name is on its own row, with the tasks under it.

A window narrower than 80 columns shows one panel at a time: the tree, and after Enter the terminal; Esc goes back.

## The terminal it runs in

Started inside a Rex terminal, `rexanywhere` finds itself in the tree, marked "you are here". That terminal is never opened: its
text would hold this very screen, and a reply would be typed into it. It can't be closed from inside itself either. Rex gives the
terminal's id in `REX_BLOCK`.

## A server that is in use

Everything here acts on real terminals. A reply is typed into a real program, `x` ends one. To look at a server without any of
that, start with `--read-only`: the repository is wrapped in one that connects, lists and reads, and refuses every call that
types, presses, pastes, uploads, scrolls a program, or makes, renames or closes something (`ReadOnlyRex`), and the screens leave
those keys out. The tests of this render run over a server in memory and never touch a real one.

## Where things are

A build is a render on a platform (`Package.swift`). The render is what draws the screens: `native` (a module's folder `ui`),
`terminal` (a module's folder `terminal`), `none` for the tests of the logic. Renders never borrow each other's screens. The
platform is where it runs: the folders `android`, `apple`, `linux` and `windows`. `COMPOSE_PLATFORM=terminal` is the terminal
render on the platform the computer is.

| Feature | Folder | Route (public) | Presenter (shared) |
|---|---|---|---|
| Servers | `source/feature/servers/impl/terminal` | `ServersRoute` | `ServersPresenter` |
| Sessions, the tree | `source/feature/sessions/impl/terminal` | `SessionsRoute` | `SessionsPresenter` |
| A terminal | `source/feature/pane/impl/terminal` | `PaneRoute` | `PanePresenter`, `TerminalSender` |
| A new terminal | `source/feature/newterminal/impl/terminal` | `NewTerminalRoute` | `NewTerminalPresenter` |

A route alone makes its presenter; the panels beside it take the state and the event sink, draw the one and call the other.

| Folder | Module | What's in it |
|---|---|---|
| `source/core/terminalui` | `CoreTerminalUI` | Shared controls: a terminal's coloured text cut to a width, the confirm box, the notice line, which panel has the keys |
| `source/core/host/api`, `impl/{apple,linux,windows}` | `CoreHostApi`, `CoreHostImpl` | What the terminal asks of the computer: where an app's data folder is, per platform |
| `source/data/servers/file` | `DataServersFile` | `ServersRepository` in a file of the terminal's folder |
| `source/data/rex/readonly` | `DataRexReadOnly` | `RexRepository` that only reads |
| `source/app/terminal` | `SharedApp` (terminal) | Wiring only: start-up, the back stack beside each other, key → route |
| `platform/terminal` | `rexanywhere` | `main.swift`, this file, `build.sh` |
| `tests/terminal` | `TerminalTests` | The app drawn as text over a server in memory |

Navigation is the app's own: the same `NavBackStack` and `BackStackNavigator` as the native render, with a terminal's text as the
detail beside the list.

## What is not here yet

- Uploading files, selecting and copying text (`PaneText`), quick replies, the wrap switch.
- Editing a saved server, and hidden fields for a proxy's user name and password.
- Scrolling a full-screen program's own history (the wheel): PgUp reads what was already seen.
- Notifications when a terminal waits (the desktop app's `DataAlerts`).
- Windows: the folders are there, but `CoreWebSocket` has no Windows connection yet, so it does not build there. Linux is
  written and not yet built.
- The forms (narrow and wide) are chosen in `RexAnywhereTerminal` by the window's width. Hour Glass has a tool,
  `tools/swift/screen-fallback`, that writes one chooser per screen from files in folders `narrow` and `wide` and falls back to the
  general screen; when a screen here gets a layout of its own per form, that tool goes in `tools/swift/` and its plugin on the
  features' terminal targets.
