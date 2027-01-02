# RexAnywhere

A client for [Rex](https://www.superlogical.com/rex), the terminal server, written with Swift Multiplatform: the same app for iPhone, iPad, Mac, Android
and Linux. It speaks Rex's own protocol to your server and to nothing else.

> [!WARNING]
> **Vibe coded and highly experimental.** Almost all of this code was written by AI, directed by one person. It is not ready for real products:
> expect bugs, missing parts and changes that break your code without notice.

- **Sessions:** every session, tab and terminal on the server, with what each program says it is doing, kept up to date by the server's events.
- **A terminal:** the end of what it shows, as text. A question with numbered answers becomes buttons; a row of keys has what a phone's keyboard lacks.
- **Reply:** type and send; the text goes in as a paste and Enter follows.
- **Attach:** pictures and files of the phone go to the terminal's machine, and the server types their paths into the terminal (50 MB each at most).
- **New:** a shell or a program in a new tab or a new session.
- **Copy:** select from the terminal's text, copy the whole screen, or pick one of the links and paths in it.
- **Notifications:** when a terminal waits for you. On iPhone and iPad only while the app is running.

It is not a terminal emulator yet: the screen is read as text, without colours.

## Connect

Type the server's address: `https://rex.my-tailnet.ts.net`, `http://100.64.0.7:7777`, or on the server's own computer `unix:///path/to/server.sock`.
Started from a Rex terminal on a Mac, the app finds that server by itself. `https` checks the server's certificate against the system's.

## Reaching your server

Rex listens only on a socket of its own computer. To reach it from a phone, one of these has to carry the connection:

- The **same network**: a reverse proxy or a forwarder on that computer (below).
- A **VPN** such as Tailscale, with the same proxy or forwarder bound to the VPN's address, so that the phone reaches it from anywhere.
- On a Mac with the Pangolin Switch menu app: **Forward Port 7777 to Rex** puts Rex on `127.0.0.1:7777` of that computer, for what runs
  or tunnels on it (an Android emulator types `http://10.0.2.2:7777`). Another device still needs a tunnel or a proxy to get there.
- With Caddy as the **reverse proxy**:

  ```
  :7777 {
      bind 192.168.1.20
      reverse_proxy "unix//Users/you/Library/Application Support/rex/server.sock"
  }
  ```

  Then type `http://192.168.1.20:7777` in the app (your computer's address in both places). Write the site as `:7777`, not as
  `http://localhost:7777` or one name: Caddy answers a request for any other name or address with an empty page, and the app says that no
  Rex server is there for this name.

> **Warning:** anyone who can reach such a proxy or forwarder has full access to your terminals. Bind it only to a network you trust.
> A proxy that asks for a sign-in protects it.

- A proxy that serves Rex under a path (Caddy: `handle_path /rex/*`): type the path too, as `https://your.host/rex`.
- A proxy with basic auth (Caddy: `basic_auth`): give the user name and password in their own fields under the address (or in the address itself, as `https://name:password@your.host`, with `/ ? # % @` written `%2F %3F %23 %25 %40`). Use `https`, or a VPN, so that the password is not sent in the clear. The app keeps it apart from its settings file: in the Keychain on
  iPhone, iPad and Mac, encrypted by a key of the Android Keystore on Android, and on Linux in the desktop's keyring through `secret-tool`.
  **Without `secret-tool` the password is not encrypted:** it is in a file beside the settings that only your user can read (mode 0600).
  **A Mac build signed by hand, as below, may not use the Keychain** (it has no app identifier in its signature; seen 2026-12-30): there the
  password stays in the settings file, which only your user can read. A build signed by Xcode with a team has the Keychain.
  If the keystore refuses it (on Linux also when the keyring's own question is cancelled, or not answered within 20 seconds),
  the password stays in the settings file, which only your user can read, so that the app still connects at the next start.

## Build

```sh
export SWIFT_MULTIPLATFORM_LOCAL=~/Documents/git/sm-work/repos     # to use the libraries from disk
COMPOSE_PLATFORM=none swift test            # the logic, on this computer; REX_LIVE=1 also talks to the Rex server here, reading only
swift-multiplatform ios                     # iPhone, iPad and Mac, in Xcode
swift-multiplatform android run
```

### A signed Mac app

macOS gives notifications only to a signed app. This builds it and then signs it with a development identity that is already in the
keychain (`security find-identity -v -p codesigning`); no provisioning profile, no account and nothing registered with Apple:

```sh
xcodebuild -project platform/ios/RexAnywhere.xcodeproj -scheme RexAnywhere -destination 'platform=macOS,variant=Mac Catalyst' \
  -derivedDataPath .build/xcode -skipPackagePluginValidation -skipMacroValidation CODE_SIGNING_ALLOWED=NO build
APP=.build/xcode/Build/Products/Debug-maccatalyst/RexAnywhere.app
for FILE in "$APP"/Contents/MacOS/*.dylib "$APP"; do codesign --force --sign "Apple Development" "$FILE"; done
open "$APP"
```

If the app says notifications are off, turn them on in System Settings → Notifications → RexAnywhere → Allow notifications, then open the
app again. macOS keeps an earlier "no" for the app, also for a newly signed build of it.

## Linux

The screens are Android's Material ones, with two columns in a wide window. Built and run on Ubuntu 24.04, arm64, in a container with a
virtual X display: not yet on a real desktop, on Wayland, on x86_64 or from a Mac over `ssh`.

It needs what `swift-multiplatform linux check` lists (Swift 6.4.4, Skia, SDL for the window, the headers of OpenSSL and zlib, fonts).
From a Mac, name a Linux computer that `ssh` reaches; on Linux itself leave out the `device` line:

```sh
export SWIFT_MULTIPLATFORM_LOCAL=~/Documents/git/sm-work/repos
swift-multiplatform linux device my-box --ssh-config ~/.ssh/config     # only from a Mac
swift-multiplatform linux check
swift-multiplatform linux run                                          # builds and opens the window
COMPOSE_PLATFORM=none swift test                                       # on the Linux computer: the logic
```

The first build takes long, as it compiles the libraries. What has been built is the debug build (`run --debug`): the tool's default, a
release build, was stopped here for lack of disk before it had finished. With Rex running elsewhere, type its address on the Servers page; started from a
Rex terminal (`REX_SERVER`), the app finds that server by itself. Escape is Back.

What the desktop has to bring:

- **Attach:** `zenity` or `kdialog` for the file dialog.
- **A proxy's password:** `secret-tool` (libsecret) keeps it in the keyring; without it, see [Reaching your server](#reaching-your-server).
- **Notifications:** `notify-send` of libnotify 0.8 or newer; a click opens the terminal. Without it there are none.
- **The window's icon:** `assets/icon.png`, which `run` and `package` both find. A desktop that takes a window's icon only from a
  `.desktop` file (GNOME on Wayland) shows a generic one: the app installs no such file.
- **The terminal's font:** read from `platform/android/app/src/main/assets/fonts` when run from this folder. `swift-multiplatform linux
  package` does not take it along: copy that folder to `assets/fonts` first (not tried).

`REX_TLS_ECHO=wss://echo.websocket.org COMPOSE_PLATFORM=none swift test --filter LinuxTls` checks `https` against public servers; it sends
the word `hello` and nothing else.

## Code style

The lint and format checks are shared with our other repositories, in
[swift-multiplatform-tools](https://github.com/CubanAzcuy/swift-multiplatform-tools): put it beside this repository and run
`../swift-multiplatform-tools/lint/check.sh`; `check.sh fix` fixes what it can. `.swift-format` and `.swiftlint.yml` here are copies
of the shared ones: change them there.

## Where things are

| Folder | |
|---|---|
| `source/core/websocket` | A WebSocket client of our own over plain sockets, the same code everywhere |
| `source/core/rex` | The Rex protocol: the control connection, its messages, the model of a server |
| `source/core/prompts` | Finds a numbered question in a terminal's text |
| `source/core/presenter`, `source/core/navigation` | What the screens are built from: presenters, the back stack, toasts and the clipboard |
| `source/core/ui` | Looks and the parts that screens share, such as the terminal's view |
| `source/data` | The connection that is kept open, the saved servers, and what a notification says and when |
| `source/app` | Puts it together, and each platform's navigation and notifications |
| `source/feature` | Servers, sessions, pane, new terminal: a presenter each, and its screen: `ui/apple`, and `ui/material` for Android and Linux |

Ideas for the screens come from [ColliePWA](https://github.com/AltanS/collie) (MIT), [Rexling](https://github.com/shulhi/rexling) and
[RexPocket](https://github.com/leizhiyuan/rexpocket); no code of theirs is in here. Not an official Rex project.

## License

[Apache License 2.0](LICENSE). Not made or endorsed by the makers of Rex. The JetBrains Mono font has [its own license](platform/android/app/src/main/assets/fonts/JetBrainsMono-LICENSE.txt).
