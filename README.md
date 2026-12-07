# AutoKey

[CI check (should be passing)](https://github.com/BluePaper1122/auto-key/actions/workflows/ci.yml/badge.svg)

A tiny macOS app that **holds down** or **auto-taps** any keys and mouse buttons (Space, W, left/right/middle click…) and turns on/off with a hotkey. Think autoclicker, but for keys too. It can send to one chosen app while you use others, and it keeps your Mac awake while running, so it works while you're AFK.

## Get it

Works on any Mac (Apple Silicon or Intel) with macOS 12 Monterey or newer.

1. **[Download AutoKey.zip](https://github.com/BluePaper1122/auto-key/releases/latest/download/AutoKey.zip)** and double-click it to unzip.
2. Drag **AutoKey** into your **Applications** folder, then open it.
3. The first time, macOS says it can't check AutoKey for malware, because it isn't from the App Store or a paid Apple developer account.
   Close that message, go to **System Settings → Privacy & Security** (on macOS 12: **System Preferences → Security & Privacy**),
   scroll down and click **Open Anyway**. You only do this once.

Updating or reinstalling? Do the [Accessibility fix](#accessibility-is-on-but-autokey-still-asks-for-it) below as well.

**Or build it yourself:**

```sh
xcode-select --install   # only if you don't have Apple's command line tools yet
sh build.sh              # creates AutoKey.app
open AutoKey.app
```

Either way, macOS then asks for **Accessibility** access. Turn AutoKey on under
**System Settings → Privacy & Security → Accessibility**. AutoKey notices within a second.
(If macOS also asks about **Input Monitoring**, allow that too.)

### Accessibility is on, but AutoKey still asks for it (or does nothing)

The switch belongs to an older copy of AutoKey. macOS ties the permission to one exact version of the app and keeps it
even after you delete the app, so this happens after you **update, reinstall or rebuild**. To fix it:

1. Quit AutoKey.
2. Go to **System Settings → Privacy & Security → Accessibility**, select AutoKey and click **−**.
3. Open AutoKey again and turn it on when macOS asks.

Or run this in Terminal, then open AutoKey again:

```sh
tccutil reset Accessibility com.bluepaper1122.autokey
```

(`sh build.sh` does this for you when you build it yourself.)

## Use

| Setting | What it does |
|---|---|
| **Keys** | Click **Set**, press the keys you want (e.g. Space then W), click **Done**. Default: Space + W. |
| **Mouse** | Pick any of **Left**, **Right**, **Middle**. Clicks happen wherever the pointer is. |
| **Toggle key** | Click **Set** and press a key. Default **F6** (on a MacBook: `fn` + F6). |
| **Mode** | **Hold** = everything stays pressed. **Tap** = pressed every N ms. |
| **Send to** | **Front app** = whatever app you're in. Or pick an app (e.g. Roblox) and input goes only to it, even while you use other apps. |

Press the toggle key to start and again to stop. It works from any app.

## Good to know

- With **Front app**, nothing is sent while AutoKey's own window is in front. Switch to your game and it starts.
- Some games ignore input while they're in the background. If your game only reacts while it's in front, keep it in front, or tell me and we'll add a fallback.
- While it's running, the screen won't sleep, dim, lock or show the screen saver. Keep the lid open (a MacBook sleeps when the lid closes) and plug in for long sessions.
- Modifier keys (Shift, Ctrl, Option, ⌘) can't be held.

## Tests and CI/CD

`sh test.sh` runs the tests on your Mac (nothing real gets pressed).

Every push to GitHub runs [`.github/workflows/ci.yml`](.github/workflows/ci.yml):

- **Lint** the shell scripts
- **Unit tests** on macOS 15 and macOS 26 (Apple Silicon) and macOS 15 (Intel): hold and tap timing, mouse buttons, sending to a chosen app, never typing into its own window, keys never left stuck down, choosing keys, the toggle key, bad input, rapid on/off, quitting mid-run, and the AFK keep-awake check
- **Build**, then check the app bundle, its code signature, that it runs on both kinds of Mac, and that it opens on macOS 12+
- **Smoke test**: the app launches and stays open, and it also builds from a folder with spaces in its name
- Failed checks are listed on the run's summary page, so you don't need to open the logs

**Release:** `git tag v1.0 && git push --tags` runs everything above, then builds the app for Apple Silicon and Intel,
checks the zip and publishes it as a GitHub Release. The download link at the top always gets the newest release.
