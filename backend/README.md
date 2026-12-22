# SownteeShell backend

This directory contains the non-visual implementation used by SownteeShell.
QML owns presentation and short-lived UI state; backend code owns blocking,
privileged, stateful, or performance-sensitive work.

[Shell overview](../README.md) · [CLI and IPC](#cli-and-ipc) · [Storage](#storage-and-privacy) · [Installation](#installation-and-lifecycle) · [Build and test](#build-and-test)

[Core](#core-daemon) · [Calendar](#calendar-daemon) · [Lyrics](#lyrics-lookup) · [Website accounts](#wallpaper-website-accounts) · [Displays](#display-rpcs) · [Umbriel settings](#umbriel-settings) · [Troubleshooting](#troubleshooting)

## CLI and IPC

The [CLI](cli/sownteeshell) routes commands to the running shell or to one of
the two Rust clients. These commands inspect an installed session without
changing its settings. `--help` and `ipc methods` work without a running daemon.

```sh
sownteeshell --help
sownteeshell ipc methods core
sownteeshell ipc methods calendar
sownteeshell ipc call core ping
sownteeshell ipc call calendar ping
sownteeshell ipc call core system.info
sownteeshell ipc call core display.umbriel.outputs
sownteeshell ipc call core settings.umbriel.records '{"group":"keybinds"}'
```

| Command | Destination |
| --- | --- |
| `sownteeshell open settings` or `sownteeshell open calendar` | Calls the matching Quickshell `toggle` handler. The desktop entries use these commands. |
| `sownteeshell display rotate …` | Calls Core's [persistent rotation shortcut](#rotation-shortcuts), not the Settings preview. |
| `sownteeshell ipc call core METHOD [JSON]` | Runs `sownteeshell-core request` for one RPC. |
| `sownteeshell ipc call calendar METHOD [JSON]` | Runs `sownteeshell-calendar-daemon request` for one RPC. |

Pass one quoted JSON object, or omit it for `{}`. The CLI prints the result,
not the socket envelope. Invalid CLI syntax returns `2`, a missing backend
executable returns `127`, and backend exit statuses pass through. Some methods
report a feature-specific failure inside the result (`ok: false`); check that
field as well as the process exit status. Prefer the UI for credentials;
command-line arguments can appear in shell history and process listings.

For persistent clients, send one JSON object per line on the appropriate Unix
socket. For example, a Core request looks like this:

```json
{"id":1,"method":"stats.snapshot","params":{"mode":"ram"}}
```

Core replies with the same `id`, `ok` and either `result` or `error`. Events use
`event` and `data`. Methods marked `[stream]` need an open connection; a second
CLI invocation cannot change or unsubscribe a previous connection. Calendar
browser authorization also needs its own connection until it finishes or is
cancelled. See [Calendar](#calendar-daemon) for reconnect and cancellation.

| Environment variable | Default or behavior |
| --- | --- |
| `SOWNTEESHELL_BACKEND_DIR` | `~/.local/lib/sownteeshell`, containing both Rust binaries |
| `SOWNTEE_SHELL_CONFIG` | Config path for `open`; otherwise the CLI uses the most recently launched instance from `quickshell list --all --json` via `jq` |
| `SOWNTEE_CORE_SOCKET` | `$XDG_RUNTIME_DIR/sownteeshell/core/core.sock` |
| `SOWNTEE_CALENDAR_SOCKET` | `$XDG_RUNTIME_DIR/sownteeshell/calendar/calendar.sock` |

For isolated clients, set the socket variables to the same paths as the test
daemons. Changing the binary directory alone does not isolate a running session.

## Storage and privacy

Paths below are relative to the indicated XDG directory. The defaults are
`~/.config`, `~/.local/state`, `~/.cache` and `~/.local/share` respectively.

| Directory | Contents |
| --- | --- |
| `$XDG_CONFIG_HOME/umbriel/` | Source `config.toml` and its includes. The path may resolve to a Dotfiles checkout. |
| `$XDG_STATE_HOME/sownteeshell/` | `umbriel-overrides.toml` when using the supplied service drop-in. Umbriel owns this file. |
| `$XDG_CACHE_HOME/sownteeshell/` | `settings.json`, `wallpaper-engine-properties.json`, schema history, lyrics, previews and Connect caches. **Not all of this directory is disposable.** |
| `$XDG_DATA_HOME/sownteeshell/` | Calendar database, clipboard favorites and private website profiles. Do not publish or sync this directory as Dotfiles. |

Use the scoped cache cleanup in Settings instead of deleting the entire cache
directory. Calendar credentials use Secret Service; [Connect profiles](#wallpaper-website-accounts)
and [clipboard favorites](#core-daemon) are local files, not encrypted vaults.
Do not post raw configuration dumps, environment records or account lists in logs.

## Layout

```text
backend/
├── cli/
│   └── sownteeshell       # User-facing IPC command
├── native/
│   └── bluetooth/          # Small Qt/C++ hardware helpers
├── python/
│   ├── auth/               # Privileged Howdy integration
│   ├── capture/            # Screenshot editor image stitching
│   ├── launcher/           # Generated Emoji/Unicode catalog data
│   ├── portal/             # XDG desktop portal file picker
│   └── wallpaper/          # Isolated Qt WebEngine account UI
├── rust/
│   ├── core-daemon/        # Shared shell and system backend
│   └── calendar-daemon/    # Calendar accounts, events, and synchronization
└── systemd/user/           # Both daemon units and the Umbriel overrides drop-in
```

Python and native helpers are invoked on demand. The two Rust backends are
long-running user services and communicate with QML through private Unix
sockets using newline-delimited JSON.

## Lyrics lookup

`lyrics.lookup` in the Rust Core daemon queries LRCLIB, NetEase, and QQ Music
concurrently using the shared HTTP client. LRCLIB Lyricsfile YAML is parsed with
`yaml-rust2`; aliases, anchors, custom tags and excessively nested documents are
rejected. `unicode-normalization`, `unicode-casefold` and `html-escape` preserve
the previous matching and text-decoding behavior. No Python YAML package is
needed for lyrics. The Music panel passes the MPRIS title, artist,
album, and duration in seconds; no Spotify credentials, audio upload, or manual
LRC import is needed. These track details are sent to the lyric providers.

The RPC returns one final result (`record`, `done`, `failed`). It checks
normalized titles, the primary artist, and duration
before accepting lyrics. If a title search has no word timing, LRCLIB also
searches the artist and album. Censored titles containing `*` can match their
uncensored spelling only with the same album, primary artist, and duration
within one second; masks never span spaces or version suffixes. The existing
bounded `lyrics-v4.json` disk cache and its track keys are retained.
The first matching word-synchronized result is final
and is cached immediately; outstanding provider tasks are cancelled. The backend
retains the best line/plain result while searching for word timing. QML keeps
embedded MPRIS lyrics as a fallback and reveals the result once the search finishes.
Each lookup reveals lyrics once. Late responses from a previous track and
metadata refreshes for an already settled track do not replace the display.

`rust/core-daemon/src/features/lyrics/words.rs` normalizes LRCLIB Lyricsfile YAML, NetEase YRC,
and plaintext QQ QRC/XML into `wordLines` with second-based line/word times.
Missing word ends use the next supplied start or supplied line end; if neither
exists the word highlights at its start without an invented sweep duration.
Malformed segments fall back to line timing. A record can contain a mixture of
word-timed and line-only lyrics; missing word timestamps are never fabricated.
`KaraokeLine.qml` stays loaded for word-timed ListView delegates, with only the
active line sweeping the accent color. This avoids replacing text renderers
when a line is selected. It follows MPRIS position at 33 ms while visible and
playing. Clicking a line updates its position and selection together; an 800 ms
seek guard ignores stale player positions and tolerates timestamp rounding.
After that bound, the player's position wins even if the seek was rejected.
Provider lines using `original^translation` keep only the original lyric; the
translation is not rendered or used for word matching.

NetEase's public v1 endpoint may omit YRC. QQ's public lyric endpoint may return
only LRC; encrypted QRC from its separate endpoint is not decrypted by this
helper. These cases remain line-synced rather than pretending to support
karaoke. Word data availability is song- and endpoint-dependent.

Successful lookups are cached in `$XDG_CACHE_HOME/sownteeshell/lyrics-v4.json`
(default `~/.cache/sownteeshell/lyrics-v4.json`), with at most 48 entries. The new
cache version avoids reusing old records that were never checked for words. Synced
lyrics expire after seven days; plain lyrics after one hour. Provider errors are
not cached as empty results. Requests have individual timeouts and the QML
consumer stops a lookup after 14 seconds. NetEase and QQ Music use public web
endpoints, not a guaranteed API contract: regional restrictions or upstream
changes may make them unavailable. Other providers and plain-text fallback
continue to work independently; no timing is fabricated when timestamps are
missing.

## Core daemon

### Source layout

The Core backend remains one Rust package and one daemon. Source code is grouped
by feature, with shared infrastructure and external integrations kept separate:

```text
rust/core-daemon/src/
  main.rs                  Binary entry point and exit status
  lib.rs                   Library module declarations
  cli/                     Command parsing, RPC clients and CLI output
  runtime/                 Daemon configuration, startup and shutdown signals
  transport/
    client.rs              Cancellable JSONL RPC client
    protocol.rs            Request/response types and bounded message I/O
    server.rs              RPC dispatch and telemetry subscriptions
    socket.rs              Private Unix socket creation and cleanup
  infrastructure/
    command.rs             Bounded subprocesses and process-group cleanup
    job.rs                 Shared job registry and cancellation
    network.rs             Shared HTTP client
    storage.rs             Atomic file writes
  integrations/umbriel/
    client.rs              Compositor socket access
    config.rs              TOML configuration transactions and validation
  features/
    application/ camera/ capture/ clipboard/ diagnostics/ display/
    greeter/ launcher/ lyrics/ settings/ system/ theme/ updates/
    wallpaper/ weather/ wifi/ workspace/
```

Each feature owns its operations and data. Greeter authentication lives in
`features/greeter/auth.rs`; Camera, Workspace and Lyrics each own their request
handler rather than sharing an unrelated helpers module. Workspace focus and
move policy stays in the Workspace feature, separate from Umbriel socket I/O.

`main.rs` composes the binary-only CLI, runtime and transport modules. Features
do not depend on those layers; infrastructure does not depend on features.
The `features::system` telemetry library also builds without the `daemon`
feature. Internal Rust module paths follow this layout; public RPC methods,
CLI commands, sockets and persisted data formats are unchanged.

Tests live alongside their Rust modules, including the private-socket tests in
[`transport/server.rs`](rust/core-daemon/src/transport/server.rs). See
[Build and test](#build-and-test) for isolated build and test commands.

### Responsibilities

`rust/core-daemon` provides the shared backend for:

- system, process, battery, charging, application, and package telemetry;
- clipboard history, persistent favorites and restoration, diagnostics, updates,
  Wi-Fi QR generation, optional QR decoding from existing images, and display integration for Umbriel, DDC/CI, and Sunshine;
- transactional Umbriel output/cursor and SownteeShell settings, synchronized GTK 3/4 and Qt 5/6
  appearance (`settings.gtk.apply`, `settings.general.apply`: application themes, icons,
  cursor theme & size synchronized with Umbriel, interface typography, Kvantum/Fusion widget styles,
  color schemes, standard dialogs, and XSettings broadcast), default applications resolution,
  and greetd profile, session, background, and palette synchronization;
- Weather, Emoji/Unicode, KLIPY, Wallhaven, Steam Workshop, Wallpaper Engine
  project metadata and Scene property extraction, preview generation, and
  bounded media caches.

Shell-owned preferences such as lunar-date visibility stay in persisted shell
settings. Workspace layout defaults are managed by Umbriel, not a shell daemon.

Startup & Services uses `diagnostics.serviceAction` with `name`, `action`
(`start`, `stop`, `restart`, `enable`, or `disable`), and `scope` (`user` by
default, or `system`). System actions use `systemctl --system` and its native
Polkit authorization; neither the shell nor the daemon runs as root. Enable
and disable only change startup configuration, not the running state. Shell
services remain protected. The action timeout allows two minutes for
authorization and completion. Failed or cancelled actions remain visible in
the page instead of being overwritten by background refreshes.

Startup Apps shows both user and system desktop entries but exposes one toggle
per app. User entries are edited in `~/.config/autostart`; disabling a system
entry creates a per-user override in that same directory rather than editing
`/etc/xdg/autostart` or requiring root. Enabling it removes only an override
created by SownteeShell.

`CoreService.qml` maintains shared request and subscription sockets. Feature
services use `CoreRequest.qml` for cancellable work, so closing a provider or
starting a newer search can cancel the previous backend job without spawning a
new helper process for every request.

Clipboard favorites are stored by content hash under
`$XDG_DATA_HOME/sownteeshell/core/clipboard/favorites` (default:
`~/.local/share/sownteeshell/core/clipboard/favorites`). Text and clipboard images
survive history cleanup and backend restarts; copied files retain references to
the original files, not backups of those files. Storage is private to the user
(directories `0700`, files `0600`), but is not encrypted. Unpinning removes the
saved copy without deleting clipboard history.

The daemon uses a four-thread Tokio runtime, moves blocking filesystem work off
the async workers, reuses one bounded HTTP client, limits IPC messages to 1 MiB
requests and 16 MiB responses, and applies feature-level limits to downloads,
command output, and caches. Long-running renderers, SteamCMD, FFmpeg,
ImageMagick, Matugen, and privileged system commands remain separate processes
by design.

For installed Wallpaper Engine Scene projects, Core extracts supported entries
from `general.properties` in `project.json`. The shell builds the settings UI
from that metadata, stores only per-project overrides under
`$XDG_CACHE_HOME/sownteeshell/wallpaper-engine-properties.json`, and supplies
them as `--set-property` arguments when starting or restarting
`linux-wallpaperengine`; resetting a Scene removes its overrides without
modifying the original project.

Wallpaper library removal deletes permanently, with path validation and active
wallpaper protection. Local images/videos use `wallpaper.local.remove`; Wallhaven
and Workshop use their existing removal operations. QML owns the drag animation.

`sownteeshell-core greeter-auth-status <user>` is a standalone, read-only lockout query. It resolves
the local greetd PAM stack and faillock policy, then reads Linux-PAM's native
64-byte tally records to report the current lock and its absolute expiry. It
does not authenticate, reset failures, start a daemon, or require new privileges.
Unreadable tallies, non-local users, conflicting policies, or unsupported data
return `known: false`; the greeter then keeps the PAM-provided notice instead of
guessing. In particular, the system greeter user may lack permission to read
another user's tally. Test Greeter runs as the desktop user and can read their
own tally. Repeated submits during a known lock only refresh this read-only
status; they do not send another password or restart the countdown.

`capture.qr.scan` reads existing images only; it does not take screenshots.
It accepts an absolute image `path` and uses local `zbarimg`
(`zbar`) with cancellation, an 8-second timeout, bounded output, and a 64 MiB
input-file limit. It returns deduplicated `codes` with `text`, `url`, and `host`;
only explicit HTTP/HTTPS links without embedded credentials receive an open
action. Images and QR content are not uploaded or persisted by this operation.
`clipboard.copyText` copies UTF-8 text through `wl-copy` only on user request.

## Calendar daemon

`rust/calendar-daemon` owns calendar accounts, events, and Google Tasks. It supports:

- Google Calendar through OAuth;
- Microsoft Calendar through Microsoft Graph OAuth;
- iCloud Calendar through CalDAV and an app-specific password;
- Google Tasks from all connected Google accounts and task lists, with cached
  snapshots, account-scoped mutations, and live updates in SownteeShell Calendar;
- account enable/disable and account-level visibility, calendar visibility, provider
  metadata, writable/read-only detection, and per-account sync status, last-sync
  timestamps, and errors;
- Google credential-expiry detection and account-specific reauthentication,
  with reconnect restricted to the original Google account;
- cancellable Google/Microsoft browser sign-in on a separate IPC connection:
  Cancel closes the pending authorization listener without blocking calendar
  requests; retries ignore previous replies, and failed/timed-out attempts clear
  the busy state. Cancellation does not undo credentials already saved after
  successful authorization. OAuth requests require their own IPC connection;
  pipelined requests on that connection are rejected during authorization;
- event create/update/delete with title, local start/end date-time, all-day spans,
  location, description, recurrence, availability, visibility, and reminder fields;
- daily, weekly, monthly, and yearly RRULE handling, including intervals, weekly
  `BYDAY`, monthly `BYMONTHDAY`, and `COUNT`/`UNTIL` termination (monthly rules
  retain the event's start day with `BYMONTHDAY`);
- iCalendar (`.ics` / `.ical`) parsing and batch import through
  `events.parseIcs` and `events.importIcs`, with event, recurrence, and supported
  `VALARM` reminder data round-tripped into the selected writable calendar;
- background synchronization, manual account/all-account refresh, live change
  notifications, cached event-range queries, and resilient refresh behavior;
- local SQLite persistence and one cloud-synchronized reminder per event. The
  reminder is written to the selected provider (Google Calendar popup,
  Microsoft Graph reminder, or CalDAV/iCloud `VALARM`); the daemon no longer
  runs a separate local reminder scheduler or creates multiple reminders.

Google Tasks uses the Calendar account's OAuth credentials. Existing Google
connections need to grant the additional Tasks scope by reconnecting in Calendar;
Google Tasks API must also be enabled in the OAuth project's Google Cloud console.
The previous Core Tasks backend and separate Tasks sign-in are no longer used.
Local tasks stay on this device and are never uploaded automatically.

Calendar search filters loaded events and dated tasks in QML; lunar-date display
is also a UI feature, not a separate backend service.

`tasks.list` returns per-account cached tasks and lists, including tasks without a
due date. Calendar renders dated tasks in the all-day lane; tasks without a due
date remain available through `tasks.list`. `tasks.setVisible` only changes Calendar visibility.
Task refresh failures preserve the previous complete snapshot and report a
per-account error without stopping event synchronization.

Google Tasks mutations are account- and list-scoped. The Calendar task editor can
create, update, complete, and delete Google Tasks after selecting the Google account
and task list; it can also create and edit device-only Local Tasks. Local Tasks are
not sent to Google, Microsoft, iCloud, or the calendar daemon. Dated tasks are
exposed to the Calendar UI as all-day entries, while tasks without a due date remain
available only in the task list.

Run `sownteeshell ipc methods calendar` for the account, calendar, event, task,
sync and subscription methods and their parameters. To reconnect an existing
Google account, Calendar sends `accounts.google.reconnect` with just its
`accountId`; it reuses the saved client configuration. A new account uses
`accounts.google.add` instead. `subscribe` accepts an optional `topics` array.

Moving or resizing an event in the Week view is implemented as a normal
`events.update` request. The UI restricts that gesture to editable, timed,
non-recurring events; recurring series, all-day entries, tasks, and read-only
calendars must be edited through their respective editor/provider rules.

The default socket and database are:

```text
$XDG_RUNTIME_DIR/sownteeshell/calendar/calendar.sock
$XDG_DATA_HOME/sownteeshell/calendar/calendar.db
```

OAuth tokens, client secrets, and CalDAV passwords are stored through the
desktop Secret Service rather than in the repository or SQLite database. The
default sync interval is 15 minutes, with a 180-day past window and a 365-day
future window. `events.list` queries default to a 365-day past and 730-day future
window so month and week navigation stays smooth without re-querying. These values can be overridden with:

```text
SOWNTEE_CALENDAR_SYNC_INTERVAL_SECONDS
SOWNTEE_CALENDAR_SYNC_PAST_DAYS
SOWNTEE_CALENDAR_SYNC_FUTURE_DAYS
SOWNTEE_CALENDAR_DB
SOWNTEE_CALENDAR_GOOGLE_CLIENT_ID
SOWNTEE_CALENDAR_GOOGLE_CLIENT_SECRET
SOWNTEE_CALENDAR_MICROSOFT_CLIENT_ID
SOWNTEE_CALENDAR_MICROSOFT_TENANT
```

## One-shot helpers

- `native/bluetooth/airpods_battery_monitor.cpp` reads detailed AirPods left,
  right, case, and charging state over Bluetooth.
- `native/umbriel/app_icon.cpp` provides the `umbriel-app-icon` fallback for
  Recent Windows when a window does not supply its own icon. Umbriel looks
  up the helper on its own `PATH`, not the interactive terminal's.
- `native/umbriel/region_capture.c` requests an [Umbriel region capture](#umbriel-region-capture)
  and encodes the resulting RGBA frame as PNG in memory.
- `python/auth/howdy_face_manager.py` is installed as a privileged bridge for
  face-model and camera management.
- `python/capture/screenshot_stitcher.py` combines existing images via ImageMagick
  when the user stitches layers in the screenshot editor.
- `python/portal/file_picker.py` opens the XDG portal picker while preserving
  the owning SownteeShell window lifecycle.
- `python/launcher/generate_unicode_catalog.py` regenerates the Unicode catalog;
  the generated Emoji and Unicode catalogs are searched by the Core daemon.

Shell integrations remain under `../scripts/`, grouped by feature domain.

## Installation and lifecycle

The external `install/.installconfigtheme` in the parent workspace expects
matching `dotf/` and `sownteeshell/` checkouts. It links the Umbriel configuration,
builds both Rust packages with their lockfiles, installs the [user units](systemd/user/)
and enables them for `graphical-session.target`. It also installs the CLI,
desktop entries, icons and the [Umbriel drop-in](#enabling-persistent-overrides).
It is not required to rerun the OS installer to update the CLI or a daemon.

| User unit | Installed executable |
| --- | --- |
| `sownteeshell-core.service` | `~/.local/lib/sownteeshell/sownteeshell-core` |
| `sownteeshell-calendar.service` | `~/.local/lib/sownteeshell/sownteeshell-calendar-daemon` |

Both services use `Restart=on-failure`. In a normal installed session, systemd
owns their lifecycle, logs, and cgroups, so reloading or closing Quickshell does
not replace either daemon. The repository runners are **not** passive status
checks: they can build binaries and start processes. `run-calendar-daemon` can
also copy its build to the installed location and restart the managed service.
For read-only checks use the [installed CLI](#cli-and-ipc) instead.

### Updating an installation

Run these commands from `sownteeshell/`. For **CLI-only** changes, update the
script without rebuilding Rust or restarting Quickshell. The shell launcher
also copies this script on startup.

```sh
install -Dm755 backend/cli/sownteeshell "$HOME/.local/bin/sownteeshell"
sownteeshell --help
```

For a **Core** update, building alone does not replace the installed service
binary. The following example builds a release, replaces the binary and
restarts **only Core**. Finish any display preview before restarting it.

```sh
(
    set -eu
    build_dir=$(mktemp -d /tmp/sownteeshell-test.XXXXXX)
    target="$HOME/.local/lib/sownteeshell/sownteeshell-core"
    cargo build --release --locked --target-dir "$build_dir" --manifest-path backend/rust/core-daemon/Cargo.toml
    install -m755 "$build_dir/release/sownteeshell-core" "$target.new"
    mv "$target.new" "$target"
    systemctl --user restart sownteeshell-core.service
    sownteeshell ipc call core ping
)
```

For Calendar, use `backend/rust/calendar-daemon/Cargo.toml`, binary
`sownteeshell-calendar-daemon`, unit `sownteeshell-calendar.service` and
`sownteeshell ipc call calendar ping`. Finish or cancel any pending OAuth
request first. Neither procedure updates the separate system greeter.

### Rotation shortcuts

These are **alternative commands**, not a test sequence. Each changes a real
display immediately and requires [persistent overrides](#enabling-persistent-overrides).

```sh
sownteeshell display rotate left
sownteeshell display rotate right
sownteeshell display rotate normal
sownteeshell display rotate left DP-1
```

The optional output is a connector or `config_name`; otherwise the focused enabled
display is used. Left cycles `normal -> 90 -> 180 -> 270 -> normal`, and right
reverses it. Existing mirrored transforms remain mirrored; `normal` resets them.
Each call reads the saved transform under the config lock, so rapid keypresses do
not lose rotations while compositor events are still arriving.

Add bindings to the existing `[keybinds]` table (choose unused keys):

```toml
"Mod+Ctrl+Left" = { action = 'spawn "$HOME/.local/bin/sownteeshell" display rotate left', repeat = false }
"Mod+Ctrl+Right" = { action = 'spawn "$HOME/.local/bin/sownteeshell" display rotate right', repeat = false }
"Mod+Ctrl+Up" = { action = 'spawn "$HOME/.local/bin/sownteeshell" display rotate normal', repeat = false }
```

Use the explicit CLI path in compositor bindings: the compositor's startup PATH
may not contain `~/.local/bin`, even when your interactive terminal can find it.

Rotation uses `display.umbriel.rotate` with `direction` and optional `output`.
Unlike rotation through Settings, this shortcut persists the transform immediately
via `config-overrides`. It refuses to run during a pending display preview or
while temporary output overrides are active.

## Build and test

Run from `sownteeshell/`. Keep test outputs outside the desktop cache, data
directories and repository. The subshell limits these overrides to the checks.

```sh
(
    set -eu
    test_dir=$(mktemp -d /tmp/sownteeshell-test.XXXXXX)
    export XDG_CACHE_HOME="$test_dir/cache" XDG_DATA_HOME="$test_dir/data"
    export TMPDIR="$test_dir" CARGO_TARGET_DIR="$test_dir/target"
    export PYTHONPYCACHEPREFIX="$test_dir/pycache"
    sh -n backend/cli/sownteeshell
    backend/cli/sownteeshell ipc methods core
    backend/cli/sownteeshell ipc methods calendar
    for package in core-daemon calendar-daemon; do
        manifest="backend/rust/$package/Cargo.toml"
        cargo test --locked --manifest-path "$manifest"
        cargo build --release --locked --manifest-path "$manifest"
    done
)
```

Check an installed session without calling the development runners:

```sh
systemctl --user status sownteeshell-core.service sownteeshell-calendar.service
sownteeshell ipc call core ping
sownteeshell ipc call calendar ping
journalctl --user -b -u sownteeshell-core.service -u sownteeshell-calendar.service -n 80
```

## Wallpaper website accounts

Settings > Integrations connects Wallhaven and Steam Community through
`python/wallpaper/web_account.py`, a dedicated PySide6/Qt WebEngine window.
The optional wallpaper package group in `install/.installconfigtheme` includes
`pyside6` and `qt6-webengine`; their Qt versions must match the installed Qt stack.
Opening the normal browser is not sufficient: complete login in this window,
press **Check sign-in** if needed, and then **Use this account**. The user must
complete Steam Guard and any CAPTCHA themselves. No browser profile is imported.

The connection window uses the shell's Matugen `colors.json` (`md3` tokens),
including live updates when the file is rewritten or replaced. It keeps the last
valid palette during incomplete writes and uses a built-in fallback if no theme
is available. The header, website address, progress indicator, and actions are
themed; the official website is not restyled or replaced. The browser receives
the remaining vertical space instead of stretching the instructions. The window
uses the shell's configured `fontName` at launch and provides Reload and Cancel.

The helper identifies its window as **SownteeShell Connect**, with app ID
`sownteeshell-connect` and a bundled link icon with the circular S signature.
The workspace bar, dock, and dock preview use the same Matugen-colored
`SownteeAppIcon` tile, outline, and S badge as Settings. Identity resolution
recognizes this ID without installing a desktop launcher or changing Python's
identity for unrelated applications. Reopen the connection window after updating;
the shell also needs to load the updated workspace service for bar/dock branding.
Compositor window rules can match this app ID to open a floating window
with the same 26px corner radius and background-effect policy as Settings.

The shell keeps a separate profile for each provider under
`$XDG_DATA_HOME/sownteeshell/web-accounts/` (by default
`~/.local/share/sownteeshell/web-accounts/`). Directories use mode 700, account
metadata uses mode 600, and the helper runs with umask 077. Website cookies and
storage grant access to the account: treat this directory as sensitive and do
not sync it to dotfiles or share it. This is filesystem access protection, not
an application-level encrypted vault. Disconnect removes only the shell's local
profile, not remote collections/subscriptions or the browser/SteamCMD login.

Connect's Qt shader/pipeline cache is grouped under
`$XDG_CACHE_HOME/sownteeshell/connect/` (by default
`~/.cache/sownteeshell/connect/`) for both the login window and background
requests. Provider HTTP caches live in its `web-accounts/<provider>/`
subdirectories. Existing HTTP caches next to the saved profiles are moved there
under the provider lock on the next account action; profiles, cookies, and account
metadata stay in the data directory. If a new cache already exists, the old HTTP
cache is discarded instead. Disconnect also removes that provider's HTTP cache.
The desktop app ID remains `sownteeshell-connect`, so compositor and shell icon rules
are unchanged. Temporary test runs must override `XDG_CACHE_HOME` with a directory
under `/tmp` rather than writing to the user's cache.

On shell startup or reload, each account connection restores its saved identity
from local metadata without opening WebEngine or requiring network access.
This restores the linked-account UI, not proof that the website session is still
valid: status checks and every remote operation continue to verify the website
identity. Authentication failures mark the connection unavailable but retain its
saved identity and profile so a later check can recover. Only an explicit
Disconnect removes the stored account; genuinely expired sessions still require
sign-in again.

Shell-launched account helpers use `--watch-stdin` to tie their lifetime to the
owning process's input pipe. Closing that pipe during shell reload or exit
disposes the WebEngine page and profile and releases the provider lock without
deleting account storage. SIGTERM also follows this cleanup path, and a closed
output pipe cannot skip cleanup. Direct CLI
requests without this flag still support piped JSON followed by EOF. Do not
delete a provider lock while its helper is running or automatically retry a
save/subscription mutation interrupted by a reload; check the website first.

Wallhaven's card action posts an unsaved wallpaper directly to the first
available collection of the connected website account; it no longer opens a
collection chooser for every save. Its API username/key remain separate;
API collection views refresh after a save or removal only when
the configured username matches the website account. The saved-state star is
an action: click it to remove the wallpaper from Collection using Wallhaven's
own wallpaper-page `/favorites/delete/<id>` control, not the collection-list
`quickDelete` control. An unrecognized control is an integration error, not proof
that the wallpaper is absent from Collections. Unsaved items use the first
available collection automatically.
Loaded collection pages and confirmed saves also mark matching Browse/Installed
cards for the same account during the shell session. This is not a complete
background sync of all collections; unknown membership keeps the save action.
Membership learned in-session is cleared when the account configuration changes.

Workshop's Subscribe action uses the connected Steam Community session, checks
the item belongs to Wallpaper Engine (431960), submits a subscription, then
reloads its page to verify it. The same button offers Unsubscribe for subscribed
items and Subscribe otherwise; each request explicitly sets the desired state.
SteamCMD downloads and linux-wallpaperengine playback
remain independent. A local Steam manifest is not proof of a new remote write.
Confirmed remote states, including unsubscribed, take precedence over a stale
local manifest during the session and reset when the connected account changes.
Downloaded and In Use remain separate; these actions do not delete local files.

The Workshop tabs are Browse, Subscribed, and Installed, in that order.
All wallpaper tabs show a heart with Wallhaven favorites or Workshop subscriber
counts. Missing counts load in the background and display a dash until known.
`wallpaper.workshop.stats` batches up to 50 IDs without an API key;
`wallpaper.wallhaven.stats` accepts one ID and an optional API key.
Counts share a five-minute in-memory cache across tabs. Installed Wallhaven
lookups are sent in one bounded batch (up to 12 parallel requests); requests
stop when the panel closes.
Subscribed reads the connected account's Wallpaper Engine subscriptions from
Steam Community, with independent pagination and Reload/Connect controls.
The last subscription page is cached for two minutes across tab switches and
panel reopenings; Reload always requests fresh data. Confirmed Unsub actions
remove only that item locally without reloading the full subscription list.
Sub/Unsub clicks are serialized per connected account, with a single spinner
on each pending card; changing accounts discards queued actions.
Background Steam requests skip images, fonts, and media, reuse the private
HTTP cache, and read the subscription page directly instead of loading a
profile page first. Interactive sign-in remains unchanged.
It does not use the public "Most subscribed" ranking or require a Web API key.
Browse results and their sort/filter state remain independent. Unsubscribe
removes the item from the subscription view without deleting local files.
Local/Browse metadata enriches matching cards. The subscription list does not
provide content ratings; missing ratings do not mark a wallpaper as NSFW.
Cards are labeled and blurred as NSFW only when matching metadata flags them.

These are unofficial website integrations, not new permissions on API keys.
Expired sessions, changed accounts, unexpected website markup, missing
dependencies, and rejected writes are errors; the UI must not claim success.
The helper serializes requests per provider and does not automatically retry
mutations after timeouts. Check the website before retrying an uncertain write.

Safe syntax check (no account login or mutation):

```sh
node --check backend/python/wallpaper/web_account.js
```

Manual validation changes real accounts: confirm each displayed identity,
save a wallpaper to the first available Wallhaven collection and remove it,
then subscribe and unsubscribe a Workshop item. Verify both on the websites.
`wallpaper.workshop.subscriptions` reads the **local Steam manifest**, not the
remote subscription page. It cannot verify those writes.

## Umbriel desktop integration

`CompositorService` subscribes to Umbriel windows, workspaces, outputs, and overview
state. `CompositorData.js` normalizes these snapshots for Workspace, Active Client,
and Dock. `workspace.action` in the Core daemon handles focus-preserving moves,
reordering and layout cycling through Umbriel IPC. Mutations are serialized and
check focus before moving; background moves restore the previous focus unless
the user has already focused another window. Floating/fullscreen windows are not
reordered into the scrolling layout. Workspace defaults belong to the compositor;
there is no shell floating-state file or separate layout daemon.

The runtime requires Umbriel. Failure to connect is reported instead of falling back
to another compositor. The greeter defaults to session `umbriel` (`start-umbriel`),
but its generic discovery still lists all installed Wayland/X11 sessions and retains
valid saved choices.

### Camera, workspace and lyrics RPCs

- `camera.controls`: `action` (`list`, `set`, `reset`, `set-values`, `save`, `apply`),
  `device`, optional `name`, `value`, `values`. Uses bounded `v4l2-ctl` calls; no
  driver replacement. Existing profiles in `sownteeshell/camera-controls` keep
  their canonical-device SHA-256 names. Saves are atomic with mode `0600`.
- `workspace.action`: `action` (`move-window`, `focus-workspace`, `toggle-layout`)
  and `request` (the existing window/workspace payload). The command adapter is
  `sownteeshell-core workspace-action <action> <params-json>`.
- `lyrics.lookup`: `title`, `artist`, optional `album`, `duration` (seconds).
  Returns `{record, done, failed}`. Supports job cancellation; old-track results
  are rejected by `CoreRequest` generation checks and the Music panel track key.

These methods run in Core, not the Python helpers. Updating QML alone does not
update the [installed backend](#updating-an-installation). Real hardware, focus
behavior and lyric-provider availability still require manual verification.

### Enabling persistent overrides

Use an Umbriel build with `config-dump`, `config-overrides`, `output-preview`,
`output-confirm` and `output-revert`. The supplied [user service drop-in](systemd/user/umbriel.service.d/50-sownteeshell.conf)
starts Umbriel with `--overrides` and adds `~/.local/lib/sownteeshell` to its
`PATH` for the switcher icon helper. To update an older installation, review
any custom launch flags before replacing the drop-in. From `sownteeshell/`,
build the helper with Qt 6, a C++ compiler and `pkg-config`, then install the drop-in:

```sh
bash backend/native/umbriel/build-app-icon
install -Dm644 backend/systemd/user/umbriel.service.d/50-sownteeshell.conf "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/umbriel.service.d/50-sownteeshell.conf"
systemctl --user daemon-reload
```

Log out and back in via `start-umbriel`. Reloading Quickshell alone does not
update Umbriel's `PATH`. Check `Alt+Tab` and `overrides_path` in `umbriel config dump`.
For a direct launch, pass `--overrides "${XDG_STATE_HOME:-$HOME/.local/state}/sownteeshell/umbriel-overrides.toml"`
to Umbriel. The file need not exist yet. Do not include it in `config.toml`.

### Display RPCs

Use `sownteeshell ipc call core display.umbriel.outputs` to find a connector
(`name`) and its persistent identity (`config_name`). `current_mode` indexes
the `modes` array, or is `-1` when no mode is active. A mode's `refresh_rate`
is in millihertz. `logical` is null for disabled outputs.

- `display.umbriel.outputs`: read and normalize `umbriel outputs --json`.
- `display.umbriel.rotate`: persist `left`, `right`, or `normal` rotation using
  `direction` and optional `output`; defaults to focused, saves without confirmation.
- `display.umbriel.pending`: recover a pending token and remaining time after UI reload.
- `display.umbriel.options`: read effective startup focus and VRR via `config-dump`.
- `display.umbriel.persist`: add missing output overrides using the reported
  position, scale and transform, and current or preferred mode. If all connected outputs
  are disabled in the configuration, re-enable one, preferring the laptop panel.
  Returns `deferred: true` during a pending confirmation; retry after it finishes.
- `display.umbriel.mode`: choose `internal`, `external`, `primary`, `secondary`, or
  `extend`, with optional `preferredExternal` connector. Duplicate uses `wl-mirror`.
- `display.umbriel.apply`: apply an `updates` array. Each entry has `output` and
  optional `enabled`, `mode`, `scale`, `transform`, `position: [x, y]`,
  `focus_at_startup`, or `vrr`. Output identifies a connector or its `config_name`.
- `display.umbriel.setVrr`: set `output` and `mode` to `disabled`, `always`, or
  `fullscreen`; these are Umbriel values, not translated legacy modes.
- `display.umbriel.confirm` / `display.umbriel.revert`: finish a pending change using
  its `confirmationToken` as `token`.

Visibility-affecting `.apply` and `.mode` changes use `output-preview` and return
`confirmationToken` and `secondsRemaining`. An empty token means there is no
preview to confirm. Core maps a nonempty token to Umbriel's preview ID. If the
UI reloads, `.pending` returns the same value as `token` while Core is still
running. Only `output-confirm` saves the preview. `output-revert` cancels
immediately. Umbriel rolls back after 15 seconds even if Core exits. Reconnecting
displays or reloading the compositor configuration cancels the preview. VRR-only,
startup focus, hotplug persistence and explicit rotation shortcuts save immediately
via `config-overrides` outside a preview.

Duplicate is a fullscreen mirror, not a hardware clone. **Fit** preserves the
entire source with bars when needed; **Fill** crops to cover the target.
Duplicate enables the outputs first if needed, then waits for both Umbriel and
Quickshell to report the screens before starting `wl-mirror`. Reverting to
Duplicate follows the same ordering. Each target has its own mirror process;
when one exits, the remaining targets continue mirroring.

Display RPCs send only changed keys and unset overrides when restoring the base
value. They never rewrite `include/outputs.toml` or fall back to editing it if
IPC fails. The optional `configPath` must identify that include if supplied.
**Workspaces → Output profiles** is a separate [source editor](#structured-records)
for non-display fields such as effects. Display writes
require an overrides path and no temporary `output` overrides. Cursor changes
retain the staged validation and reload path for `include/cursor.toml`.

### General Settings

`settings.snapshot`, `settings.quickshell.apply`, `settings.gtk.apply` and
`settings.general.apply` take an absolute `quickshellDir` containing `Config.qml`.
Shell preferences use `settings.json` and do not require a compositor config
directory. For example, from the shell checkout:

```sh
sownteeshell ipc call core settings.snapshot "$(jq -nc --arg dir "$PWD" '{quickshellDir:$dir}')"
```

**Quickshell → Capture** edits Umbriel's `[screenshot]` options through the
same override and promotion APIs as other compositor settings. Only the editor
and recorder preferences live in `settings.json`. Legacy `copy` and `save`
actions map to `silent`; the separate `captureScreenshotDirPath` is retired.

GTK/Qt appearance has its own apply path. Cursor theme and size sync directly
to `[input.cursor]` in `include/cursor.toml`, not through the override editor.

### Umbriel region capture

`Print` shortcuts and `Mod+Shift+S` in Silent mode use native delivery. For
`notification` and `editor`, `scripts/capture/capture-region.sh` reads
`effective.screenshot` from `umbriel config dump --json`. Version 2 of
`umbriel_screen_capture_manager_v1` takes `region_modifier`, `region_border_width`,
`region_dim_opacity`, `show_region_hint` and `show_region_dimensions` in addition
to `confirm_region` and `freeze_screen`. Older sessions use the version 1 request
with just confirmation and freeze. Umbriel owns
the selection UI. With confirmation enabled, `Ctrl+C` copies the PNG directly
to `wl-copy` and `Ctrl+S` saves it without copying. Both skip preview and editing.

`Enter`, `Space` (unless assigned as the modifier) or release without confirmation uses the configured delivery.
`scripts/capture/receive-screenshot.sh` reads `effective.screenshot` and saves a private
PNG using the configured date pattern and a collision suffix, or stages the
preview in `$XDG_RUNTIME_DIR/sownteeshell` if saving is off. The `capture
receiveScreenshot` IPC checks the pending request and copies the original via
`wl-copy` only when enabled. Cancellation does not invoke the receiver.
`captureAutoCopyScreenshot`, export format and quality apply only to edits.
Only recording uses `slurp`.

From the shell root, `bash scripts/capture/capture-region.sh --probe` builds
the client in `$XDG_CACHE_HOME/sownteeshell` (default `~/.cache/sownteeshell`)
and checks the Wayland registry without capturing. The build uses `cc`,
`pkg-config`, `wayland-scanner`, `wayland-protocols` and `libpng`. Exit 0 means
the interface is advertised. Exit 69 is reserved for unavailability before
selection: the shell falls back to `umbriel msg screenshot-region --pipe`
without the two shortcut overrides. A cancelled or failed capture is not retried.

### Umbriel settings

**Settings → Umbriel** has two write paths. An individual option saves a
persistent override. A [structured editor](#structured-records), such as Keybinds,
updates its source TOML on save. **Umbriel → Advanced → Schema** shows the paths,
installed revision and differences since the previous schema. **Check for updates**
refreshes the installed revision, then sends its commit ID or release tag to the
GitHub comparison API for `noctalia-dev/umbriel` against `main`. It lists the
returned commits newest first and links to the full comparison. This is a manual
source check, not a package upgrade. **Refresh** alone does not contact GitHub.

#### Inspect one option

```sh
sownteeshell ipc call core settings.umbriel.snapshot '{"refresh":true}' | \
    jq --arg key 'overview.zoom' '{revision, version, configPath, overridesPath, default: .schema[$key].default, layers: .values[$key]}'
```

`settings.umbriel.snapshot` reads the running compositor's `config-dump`.
**Refresh** also reloads `umbriel config schema --json` and the open record
group, if any. It does not save, reset or restart anything. Core keeps the
catalog in memory and stores schema metadata and the revision comparison in
`$XDG_CACHE_HOME/sownteeshell/umbriel-schema.json`. The schema describes the
installed binary; `values` includes only supported options present at runtime.
For example, standalone screenshot controls require support from both.

| Field | Meaning |
| --- | --- |
| `revision` / `version` | Schema revision / fingerprint of the source files and include graph. Use `version`, not `revision`, for writes. |
| `schema[path].default` | Default declared by the installed Umbriel schema, if provided. |
| `values[path].source`, `saved`, `writable` | Promotion target, explicit value in that file (possibly null), and whether Core permits writing that source. |
| `base` | Value after resolving the source configuration and includes, before overrides. |
| `override` | Persistent value saved via `--overrides`, if any. |
| `runtime` | Temporary override. Its presence blocks editing this key. |
| `effective` | Current compositor value, including overrides. Use this for `expected`. |

#### Change, reset or promote

`settings.umbriel.apply` sends a batch through `config-overrides`. It never
edits the source TOML. `writeMode: "overrides"` identifies this API, but an
actual [overrides path](#enabling-persistent-overrides) is required for writes.
`writable` refers to the source, not permission to save an override. Core
checks types, bounds, supported keys and any supplied concurrency guards.

These are **alternative request bodies**, not commands to run in sequence.
Replace the example values and `version` with those from a fresh snapshot.

| Action | Method | Example JSON parameters |
| --- | --- | --- |
| Change zoom | `settings.umbriel.apply` | `{"set":{"overview.zoom":0.26},"expected":{"overview.zoom":0.45},"version":"<version>"}` |
| Reset zoom | `settings.umbriel.apply` | `{"unset":["overview.zoom"],"expected":{"overview.zoom":0.26},"version":"<version>"}` |
| Write the saved override into Dotfiles | `settings.umbriel.promote` | `{"path":"overview.zoom","expected":0.26,"version":"<version>"}` |

**Reset** inherits `base`. **Restore default** sets the schema default, so it
can create an override if your Dotfiles use a different value. Setting a value
equal to the base removes the override. For example, if your base zoom is `0.45`
and you change it to `0.26`, it persists across login. Reset brings back `0.45`.
Promoting `0.26` instead makes it the new base and clears the override.

**Apply to Dotfiles** appears in the tab header only for editable overrides with
a writable target that differ from both `base` and `saved`. The review shows
the file and old/new values. For several changes, deselect any you want to keep
as overrides. Cancelling the review leaves the overrides in effect.

Settings calls `settings.umbriel.promote` once per selected key using the latest
returned `version`. Core writes the saved override, verifies the reloaded base
and rechecks the override before clearing it. **This is not one transaction for
the whole selection.** A conflict or failure stops subsequent writes. Refresh
to inspect both layers: the file may already be updated even if clearing the
override failed. Reset cannot undo a completed source edit.

#### Source files

The matching `dotf/` configuration loads these files under `~/.config/umbriel/include/`:

| Tab | Source |
| --- | --- |
| General | `general.toml` (including `[screencast]`); login commands stay in `autostart.toml` |
| Quickshell → Capture → Screenshots | `[screenshot]` in `general.toml` |
| Appearance, Colors | `appearance.toml`, `colors.toml` |
| Layout, Workspaces | `layout.toml`, `workspaces.toml`; output profiles stay in `outputs.toml` |
| Input | `input.toml` (including `input.x11_input_allow`), `cursor.toml` |
| Animations, Effects | `animations.toml`, `effects.toml` |
| Overview | `overview.toml` (including `[overview.switcher]` and hot corners) |
| Keybinds, Window Rules, Layer Rules | `keybinds.toml`, `window-rules.toml`, `layer-rules.toml` |
| Scratchpads, Autostart, Environment | `scratchpad.toml`, `autostart.toml`, `environment.toml` |
| Advanced | `security.toml`, `drm.toml`, `switch-events.toml` |

`colors.toml` loads `colors-defaults.toml` and then the optional generated
`~/.cache/matugen/umbriel-colors.toml`. Reset follows Matugen unless a local key
in `colors.toml` takes precedence. After promoting a color, remove that key from
`colors.toml` to follow Matugen again. Settings never edits the generated palette.
For custom layouts, a later declaration takes precedence. Without the mapped
include, Core uses the last declaration or the root file for new keys.

#### List controls

- **Appearance → Title Bar → Buttons** (`appearance.title_bar.buttons`) is an
  ordered array, for example `["minimize","maximize","close"]`. Drag to reorder;
  the change saves on drop. Click to hide or re-add a button, or use Tab, Left/Right
  and Space/Return. Left-side placement mirrors the preview, not the stored order.
- **Layout → Exit fullscreen** (`layout.new_exits_fullscreen`) is a set of
  window types. `[]` means stay in fullscreen. Settings treats `"all"` in TOML
  and any order of all three types as equivalent. Returning to the same selection
  does not offer a redundant Reset or Apply. Refresh does not delete old entries.
  Raw RPC clients must send an array of unique types, never the `"all"` shorthand,
  e.g. `{"set":{"layout.new_exits_fullscreen":["tiled","pinned"]}}`. Use schema
  order or explicitly `unset` to inherit: Core compares arrays in order.
- Extent presets and the six-number tablet calibration use numeric arrays.
  Changing one axis of a shared scroll factor preserves the other axis. Hot
  corners use a fixed action list rather than arbitrary commands.

Section order, navigation and search entries live in [Sections.qml](../widget/settings/umbriel/Sections.qml).
SettingsHub loads the Umbriel view asynchronously on demand. Its ListView
creates shared Settings controls for visible rows and a small scroll buffer.
[UmbrielService](../service/system/UmbrielService.qml) serializes writes and coalesces pending edits by key without
disabling or rebuilding the rest of the view.
New supported scalar keys within those sections are grouped by path. Review
[umbriel.rs](rust/core-daemon/src/features/settings/umbriel.rs) before allowing additional namespaces or types;
use a dedicated editor for structured values rather than sending raw TOML.

### Structured records

`settings.umbriel.records` takes `{"group":"keybinds"}` and returns a version,
ordered rows, source filenames, the default target and write availability. The
keybind editor reads actions from `umbriel msg --help`. Record a chord or type
it manually if the compositor intercepts it. The active submap in a chord is
separate from the optional transition after the action. Application shortcut
overrides do not approve new portal requests.

Keybind rows carry an optional `section` from `## Group name` comments in
`[keybinds]`. Ordinary `#` notes and commented-out bindings are ignored. For
older files without `##` headings, standalone `#` titles are recognized instead.
The UI shows all groups expanded in one list, groups bindings before the first
heading under **General**, and keeps ungrouped files flat. Headers do not count
toward record indices.

| Settings | Record groups |
| --- | --- |
| Keybinds | `keybinds`, `global_shortcuts` |
| Window Rules, Layer Rules, Scratchpads | `window_rule`, `layer_rule`, `scratchpad` |
| Autostart, Environment | `general.autostart`, `environment` |
| Workspaces, Input | `workspace`, `output`, `input.device`, `input` (legacy X11 access editor) |
| Animations, Effects | `animation.beziers`, `animation.springs`, `effects.preset`, `effects.pool` |
| Advanced | `events`, `drm`, `security_context_rule` |
| API only | `include.files`, `include.optional.files` |

`settings.umbriel.edit` takes the same `group`, the returned `version`, and
one operation: `entry` to add, `index` and `entry` to replace, `index` and
`remove:true` to remove, or `index` and `destination` for an adjacent move
within a list in the same file. `index` is zero-based in `rows`; `destination`
is a file-local offset. An `entry` contains `value`, a `key` for named records,
and `app` for global shortcuts. To append a new keybind to a group, pass
`after` alongside `entry` with the group's last key in the target file.
Alternatively, pass `newSection` with the first `entry` to append a named group
and its binding in one edit. Names must be unique (case-insensitive), contain a
letter or number, and use at most 64 characters without `#`, `=` or control
characters. New headings use `##` unless the file already uses legacy `#`
headings. Both options are exclusive to new keybinds; omitting both appends
to the table without a new heading. After a successful edit, fetch the records again
for the new indices and version. The Core binary's `request-stdin` reads one
line of JSON without exposing it in arguments. Do not store credentials in
environment files.

Within `settings.umbriel.*`, only explicit promotions and structured edits change source TOML under
`$XDG_CONFIG_HOME/umbriel` (normally `~/.config/umbriel`), resolving symlinks.
External includes are read-only. The backend checks the include graph before
writing, validates all changes together with the configured overrides, atomically
replaces each changed file and requests one reload. On failure it rolls back
files that have not been modified by another writer. Refresh after an
external change. Conflicting record overrides block structured edits. Pending
display previews block Umbriel edits. Output profiles can only edit existing
entries; they cannot add, rename or remove outputs or bypass Display's mode,
position, scale, transform, startup focus, enabled and VRR controls.
Use the normal login session to test startup commands; Settings never runs
the entered command as a preview. Removing an include only removes its reference.

## Troubleshooting

| Symptom | Check first |
| --- | --- |
| A command is missing from help | Check `command -v sownteeshell`, then compare `sownteeshell --help` with `backend/cli/sownteeshell --help` from the shell checkout. [Refresh the installed script](#updating-an-installation) if they differ. |
| Help lists a method but the daemon rejects it | Help is local, not negotiated with the server. Check the target (`core` or `calendar`), `system.info`, the unit's `MainPID` and the executable behind `/proc/<pid>/exe`. A shell reload does not replace a running daemon. |
| `open` selects the wrong instance | Set `SOWNTEE_SHELL_CONFIG` to the running shell's `config_path` from `quickshell list --all --json`. |
| Umbriel options are read-only | Check `overridesPath`, temporary overrides and pending display confirmation. A new service drop-in takes effect the next time Umbriel starts, not on a QML reload. |
| A saved value is missing from the TOML you opened | Compare `source`, `saved`, `base`, `override` and `effective`. Individual options and Display normally persist outside the source tree. |
| Saving reports a configuration conflict | Refresh, review the changed file or override, and retry with the new `version`. Do not blindly replay a write. |

An isolated build or test does not validate the Arch installation, real displays,
capture, login or sleep/resume. Check those separately on the target machine.
