# QuickLaunch

A tiny, fast, keyboard-only app launcher for macOS — a minimal Spotlight replacement that does exactly one thing: **search apps and launch them.**

- **Native Swift / AppKit**, no dependencies, ~450 lines in a single file.
- **~80 MB resident** — lighter than Alfred, ~3× lighter than Raycast.
- **Smoked-glass HUD**: monospace, hairline borders, one phosphor-green accent used only for the live cursor and the letters your query matched.
- **Frecency ranking** — the apps you open most float to the top.
- **No icons, no chrome, no telemetry.** It's on screen for under a second; it shows you names and gets out of the way.

```
  ›  saf
  ────────────────────────────────
   ▍ Safari            ← matched letters glow green
     Safari Technology Preview
```

## Build & install

Requires macOS 12+ and the Xcode command-line tools (`xcode-select --install`).

```bash
git clone git@github.com:MichaelTendoSsemwanga/quicklaunch.git
cd quicklaunch
./install.sh
```

`install.sh` compiles the app and registers a per-user **LaunchAgent** so it starts automatically at login and is always ready. By default the hotkey is **⌥Space (Option+Space)** — this never collides with anything.

To uninstall: `./uninstall.sh`.

## Usage

| Key | Action |
|-----|--------|
| **⌥Space** | Open / close the launcher |
| Type | Fuzzy-search apps (matched letters glow green) |
| **↑ / ↓** | Move selection |
| **⏎** | Launch the selected app |
| **Esc** | Dismiss |
| Click away | Dismiss |

The launcher also listens on **⌘Space** — that only takes effect if you free it from Spotlight (see Scenario A below). Until then, ⌘Space stays Spotlight and ⌥Space is your QuickLaunch key.

---

## Choosing your shortcut — two scenarios

### Scenario A — Replace Spotlight (use ⌘Space for QuickLaunch)

Disable Spotlight's ⌘Space so it goes to QuickLaunch instead. ⌥Space keeps working too.

```bash
./spotlight-off.sh
```

> **Note:** Spotlight registers ⌘Space at login, so the change may not fully take effect until you **log out and back in once**. After that, ⌘Space opens QuickLaunch cleanly.

To revert (give ⌘Space back to Spotlight):

```bash
./spotlight-on.sh
```

### Scenario B — Alongside Spotlight (keep both)

Do nothing. **⌘Space stays Spotlight**, and **⌥Space opens QuickLaunch**. This is the default after `install.sh` — no extra steps.

---

## How it works

- Indexes `.app` bundles from `/Applications`, `/System/Applications`, their `Utilities`, `/System/Library/CoreServices/Applications`, and `~/Applications` at launch.
- Fuzzy subsequence matching with bonuses for word-starts and consecutive runs, blended with a **frecency** score (frequency × recency) persisted to `~/Library/Application Support/QuickLaunch/frecency.json`.
- A borderless `NSPanel` with an `NSVisualEffectView` blur (the "glass") — the blur is done by the macOS compositor on the GPU, so it costs the app almost nothing.
- The global hotkeys use Carbon `RegisterEventHotKey`, which needs no Accessibility permission.

## Files

| File | Purpose |
|------|---------|
| `main.swift` | The entire app |
| `Info.plist` | Bundle metadata (`LSUIElement` → no Dock icon) |
| `build.sh` | Compiles `QuickLaunch.app` |
| `install.sh` | Build + register the login LaunchAgent |
| `uninstall.sh` | Stop and remove the LaunchAgent |
| `spotlight-off.sh` / `spotlight-on.sh` | Toggle Spotlight's ⌘Space (Scenario A) |

## License

MIT — see [LICENSE](LICENSE).
