# dirtymac

A native macOS menu bar utility that temporarily locks your keyboard so you can clean it without triggering keys. The cursor keeps moving, and scrolling and clicks are ignored while it is locked, except on dirtymac itself.

<p align="center">
  <img src="assets/demo.gif" alt="dirtymac demo" width="420">
</p>

## Why

Wiping crumbs out of a MacBook keyboard usually means dragging a Finder window full of garbage characters and accidentally launching apps. dirtymac suppresses every keystroke at the system event-tap level until you click stop. The cursor keeps moving the entire time, but a palm on the trackpad scrolls and clicks nothing.

## Features

- One-click keyboard lock from the menu bar
- Blocks every keyboard input: regular keys, modifiers, **and** brightness / volume / media / F-key controls (see [Troubleshooting](#troubleshooting) for the one case macOS does not allow)
- **Basic mode**: blocks every key. With **Block mouse & trackpad** off, the cursor stays live and so does the menu bar icon: click it to release. Scrolling, gestures and clicks elsewhere are ignored (Settings → While locked → Ignore scrolling and clicks)
- **Advanced mode**: optionally freeze the mouse & trackpad too, choose which key classes to block, and set an auto-unlock timer (30 seconds up to 24 hours, any length you type or a time of day to unlock at, always required while the mouse is frozen). A lock over an hour first asks for a confirmation that says when it ends
- Universal hold-Esc emergency exit (3 seconds) — works even in full lockdown, and finishes when you let go so no stray Esc reaches your app
- Warns when another app holds Secure Input (password fields, Terminal's Secure Keyboard Entry) and keys get past the lock
- The lock ends by itself when the Mac sleeps, the screen locks or users switch. To keep that from happening in the middle of a cleaning, the screen is kept awake while the keyboard is locked (Settings → While locked, on by default)
- The panel suggests turning the screen brightness down or off before you lock. dirtymac itself never changes how the screen looks while locked
- **Keep screen awake** without locking anything: pick 15 minutes up to 8 hours in the panel or in the right-click menu, and the screen does not dim, sleep or start the screen saver until the time is up or you stop it
- Optional sound cues for lock, the Esc hold, the last seconds before auto-unlock, and unlock
- VoiceOver announces the lock, the countdowns and the unlock, and Reduce motion is respected
- Optional start delay (3, 5 or 10 seconds, cancellable) so you can take your hands off the keyboard before it locks
- Global shortcut (⌃⌥⌘K by default, configurable) opens the panel from any app
- Spotlight and Shortcuts actions — lock the keyboard (optionally for a number of minutes) or open the panel even when dirtymac isn't running
- Optional open at login, offered during onboarding
- One-time What's New window after each update
- Guided first-launch onboarding with live Accessibility-permission status
- Status item: single-click opens the popover, right-click shows an Open / Lock for (1 min to 8 hours) / Keep screen awake for (15 min to 8 hours) / Quit menu
- Live elapsed-time display and auto-unlock countdown while locked, in the panel and beside the menu bar icon, and a 3-2-1 countdown while you hold Esc to unlock
- Auto re-enables the event tap if macOS times it out
- Settings with light / dark override and 17-language UI (runtime switching, no relaunch)
- No Dock icon (`LSUIElement`)
- Optional update checks, **off by default**: turn them on in Settings and dirtymac tells you when a new version is out, with an **Update** button that installs it. If you leave them off, it reminds you every 60 days to look for one yourself
- No network access unless you turn on update checks, no analytics, no background daemons

## Install

### Homebrew (recommended)

```bash
brew install --cask erenmalkoc/tap/dirtymac
```

Homebrew 6.0 and later require third-party taps to be trusted before anything can be installed from them. If the command above stops with `Refusing to load cask … from untrusted tap`, trust the tap once and retry:

```bash
brew trust erenmalkoc/tap
```

### Manual download

Grab the latest signed & notarized DMG from [Releases](https://github.com/erenmalkoc/dirtymac/releases/latest), then drag `dirtymac.app` to `/Applications`.

### Troubleshooting

**dirtymac asks for Accessibility again after an update, although it's switched on in System Settings** — macOS no longer honours the old entry: it belongs to the copy the update replaced (or to a build run from Xcode). Click **Grant Access** in the panel: from 1.3.1 on it removes the old entry first, so the prompt appears and the switch works again. On older versions, select dirtymac in System Settings → Privacy & Security → Accessibility, remove it with **−**, and grant access again. Since 1.3.1 a copy that was left running while an update replaced it also restarts itself into the new version the next time you open it.

**"… is using secure input, so macOS won't let dirtymac block keys"** — while a password field is focused or Terminal's Secure Keyboard Entry is on, macOS delivers keystrokes past every event tap; no app can block them. Switch away from that app or quit it; locking and unlocking the screen also clears it. Full lockdown won't start while this is on, because hold-Esc could not get through either.

**Letters act as shortcuts after a lock** — macOS missed a modifier key coming up, most likely Fn (🌐), and takes it for still pressed. Press that key once and let go. From 1.5.3 on dirtymac looks for this after every lock, tries to clear it and otherwise names the key in the panel.

**`Refusing to load cask … from untrusted tap`** — Homebrew 6.0's trust check, not a problem with the app. Run `brew trust erenmalkoc/tap` and install again.

**`brew upgrade` says the latest version is already installed, although a newer release is out** — Homebrew looks for new versions in a third-party tap once a day at most, unless the command names the tap. The full name makes it check again (if the last check is more than five minutes old) and then upgrade:

```bash
brew upgrade --cask erenmalkoc/tap/dirtymac
```

Running `brew update` first works too.

**"macOS cannot verify that this app is free from malware"** — affects **1.1.1 and earlier only**. Those builds stapled the notarization ticket to the DMG but not to the app inside it, and `brew install --cask` copies the app out of the DMG — so macOS had to reach Apple over the network at first launch and refused the app whenever that check couldn't complete (offline, VPN, or a proxy that blocks Apple's notary endpoints). Upgrading is the fix:

```bash
brew upgrade --cask erenmalkoc/tap/dirtymac
```

From 1.1.2 on, both the app and the DMG carry their own stapled ticket, so the installed copy verifies with no network at all. To confirm your copy is a good one:

```bash
xcrun stapler validate /Applications/dirtymac.app   # → The validate action worked!
```

If you're stuck on an affected build and can't upgrade, clearing the download flag lets it open:

```bash
xattr -dr com.apple.quarantine /Applications/dirtymac.app
```

## Requirements

- macOS 14 (Sonoma) or later
- Xcode 26 or later (to build from source)

## Build from source

```bash
git clone https://github.com/erenmalkoc/dirtymac.git
cd dirtymac
open dirtymac.xcodeproj
```

Build and run the `dirtymac` scheme (`⌘R`) targeting *My Mac*. Run the unit tests with `⌘U`, or:

```bash
xcodebuild test -project dirtymac.xcodeproj -scheme dirtymac -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
```

## Permissions

dirtymac needs **Accessibility** access to intercept keyboard events. On first launch:

1. Click the menu bar icon, then **Grant Access** in the popover.
2. Allow dirtymac in **System Settings → Privacy & Security**:
   - **macOS 27.3 and later:** add dirtymac under **System & App Protection Override** and choose **Override System Protections**. With **Choose Apps** some input may get through during a lock. The list now called Accessibility is only for assistive apps.
   - **macOS 14 to 27.2:** switch dirtymac on under **Accessibility** (called **Device Control and Data Access** in macOS 27.0 to 27.2).
3. Reopen the popover.

The accessibility tap only swallows events; nothing is recorded, logged, or forwarded.

## How it works

dirtymac creates a `CGEventTap` at the session level (`.cgSessionEventTap`). The mask is built from the active lock configuration: `keyDown` and `keyUp` are always present; `flagsChanged`, `kCGEventSystemDefined` (subtype 8 — the aux-control channel that brightness, volume, and media keys use), and the mouse / trackpad / scroll types are added when the matching Advanced toggles are on. Full lockdown also adds trackpad gestures (NSEvent type 29). The callback returns `nil` for events that are meant to be blocked, removing them from the system input queue. With **Block mouse & trackpad** off plain mouse movement is not in the mask, so the cursor keeps moving. Clicks, drags, scrolling and gestures are, as a pointer guard: a `PointerGuard` swallows them unless a button goes down over one of dirtymac's own windows (found with `CGWindowListCopyWindowInfo`, the first window of the front-to-back list that holds the cursor), and then follows that press through its drags to its release. That keeps the click that opens the menu and disables the lock working, while a palm on the trackpad does nothing. The Ignore scrolling and clicks setting turns the guard off. Full lockdown, in either mode, adds movement; the universal hold-Esc (3 s) emergency exit and a mandatory auto-unlock timer (30 seconds to 24 hours) guarantee the lock can always be released. With the mouse frozen, only those two exits exist, so a lock longer than 5 minutes first asks you to hold Esc for 3 seconds. That proves the exit works on the keyboard in front of you before anything is locked, and `KeyboardBlocker.start` refuses such a lock without it. The power (Touch ID) button (`systemDefined` subtype 1) and the sleep event (subtype 11) are swallowed if a Mac delivers them, but on macOS 27 a press of the button never reaches an event tap, so it cannot be blocked: pressing it still sleeps the Mac and ends the lock. Restart and shutdown requests (subtypes 12 and 13) are let through, and the long press that shuts the Mac down is hardware.

Two more things sit beside the taps, because on macOS 27 trackpad scrolling reaches apps without passing any event tap and the system swipes (Mission Control, Spaces) are handled by the Dock. A nearly invisible window (`ScreenShield`, level just below the menu bar) covers every screen during a lock and takes scrolls and clicks, and the trackpad's gesture settings are switched off for the lock and put back after (`GestureSuppressor`, which writes the original values down first so a crash cannot leave them off).

If macOS disables the tap (timeout or excessive callback latency), dirtymac re-enables it automatically.

While any process holds Secure Event Input, macOS sends keystrokes past every event tap. dirtymac checks `IsSecureEventInputEnabled()` every second and says so in the panel instead of claiming the keys are blocked.

## Project layout

```
dirtymac/
├── dirtymacApp.swift          # @main + AppDelegate: NSStatusItem, popover, windows
├── KeyboardBlocker.swift      # lock lifecycle: hold-Esc, auto-unlock, secure input, sounds
├── LockCore.swift             # pure rules: event mask, what the tap does with each event
├── LockPlatform.swift         # the real CGEventTap, Accessibility check, timers
├── SecureInput.swift          # Secure Event Input detection and policy
├── SessionWatcher.swift       # ends the lock on sleep, screen lock, user switch
├── SoundFeedback.swift        # sound cues
├── Sounds/                    # their files, made by scripts/make-sounds.py
├── GlobalHotKey.swift         # Carbon hot-key presets
├── LaunchAtLogin.swift        # SMAppService login item
├── AppIntents.swift           # Spotlight / Shortcuts actions
├── UpdateCheck.swift          # pure rules for update checks and reminders, the one request
├── UpdateChecker.swift        # observable state behind the panel notice and Settings
├── UpdateInstaller.swift      # the Update button: progress and Sparkle's callbacks
├── WhatsNew.swift             # one-time release notes window
├── MenuBarPopoverView.swift   # popover root: navigation, preferences, appearance + locale
├── MainView.swift             # keyboard lock control + inline full-lockdown confirmation
├── SettingsView.swift         # preference models + settings UI (mode, appearance, language)
├── OnboardingView.swift       # 3-step first-launch guided setup
├── GlassComponents.swift      # PowerButton, AppIconView
└── Localizable.xcstrings      # 17-language string catalog
```

## Releasing

Tag-driven. The `release` workflow builds and signs the app, notarizes and staples **both the `.app` and the DMG**, and publishes on every `v*.*.*` tag push. The app's own ticket is the one that matters — Homebrew copies the bundle out of the DMG, so a ticket that only lives on the DMG never reaches `/Applications`.

```bash
git tag v1.2.3 && git push origin v1.2.3
```

Before tagging: add the version's What's New entry (if it has user-visible changes), move the CHANGELOG's Unreleased notes under a dated `## [x.y.z] - YYYY-MM-DD` heading, set `MARKETING_VERSION`, and wait for CI on main to be green. The workflow runs the tests again and refuses a tag that doesn't match the app version or the CHANGELOG. Afterwards bump `version` and `sha256` in `Casks/dirtymac.rb` of erenmalkoc/homebrew-tap (the sha256 is attached to the release).

Required GitHub Secrets:

| Secret | What it is |
|---|---|
| `APPLE_TEAM_ID` | Your Apple Developer Team ID |
| `DEVELOPER_ID_P12_BASE64` | `base64 -i devid.p12 \| pbcopy` |
| `DEVELOPER_ID_P12_PASSWORD` | Password you set when exporting the .p12 |
| `NOTARY_KEY_BASE64` | `base64 -i AuthKey_XXXX.p8 \| pbcopy` |
| `NOTARY_KEY_ID` | Key ID from App Store Connect → Users and Access → Keys |
| `NOTARY_ISSUER_ID` | Issuer ID from the same page |
| `SPARKLE_PRIVATE_KEY` | Private EdDSA key that signs updates, exported with Sparkle's `generate_keys --account dirtymac -x <file>` |

The release also carries `appcast.xml`, made by [`scripts/make-appcast.sh`](scripts/make-appcast.sh). The **Update** button reads it from the latest release, so every release needs it. Keep a backup of the private key: without it, installed copies refuse new updates for a while.

For local releases, run [`scripts/release.sh`](scripts/release.sh) with the same env vars (cert can stay in your login keychain).

## Privacy

dirtymac runs entirely on your Mac:

- No network connections, unless you turn on **Settings → Updates → Check for updates**. It is off by default. When on, dirtymac asks GitHub once a day for the number of the latest release (`api.github.com/repos/erenmalkoc/dirtymac/releases/latest`) and nothing else. No identifier, cookie or usage data is sent, and nothing is stored by the request. As with any web request, GitHub can see your IP address. Turning it off stops all requests at once
- The **Update** button (not shown for Homebrew installs) downloads the list of versions and the new disk image from this repository's GitHub releases, only when you click it. The request names dirtymac and its version, nothing about you or your Mac
- With update checks off, a notice every 60 days (60, 120, 180 …) suggests looking for a new version yourself. It is computed from the date you installed this version and needs no connection. Its **View releases** button opens GitHub in your browser only when you click it
- No telemetry, analytics, or crash reporting
- No background processes — quitting the app fully releases the keyboard

The hardened runtime is enabled. The app is unsandboxed because the system event tap requires it.

## Contributing

Issues and pull requests welcome. Please keep changes scoped — the goal is to stay a small, focused utility.

## License

[MIT](LICENSE) © 2026 erenium.tech
