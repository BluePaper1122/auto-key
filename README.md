# AutoKey

![CI](https://github.com/BluePaper1122/auto-key/actions/workflows/ci.yml/badge.svg)

A tiny macOS app that **holds down** or **auto-taps** any keys and mouse buttons (Space, W, left/right/middle click…) and turns on/off with a hotkey. Think autoclicker, but for keys too. It can send to one chosen app while you use others, and it keeps your Mac awake while running, so it works while you're AFK.

## Get it

**Download:** grab `AutoKey.zip` from [Releases](https://github.com/BluePaper1122/auto-key/releases), unzip it and open AutoKey.
The first time, macOS says it can't verify the developer: go to **System Settings → Privacy & Security** and click **Open Anyway**.

**Or build it yourself:**

```sh
xcode-select --install   # only if you don't have Apple's command line tools yet
sh build.sh              # creates AutoKey.app
open AutoKey.app
```

Either way, macOS then asks for **Accessibility** access. Turn AutoKey on under
**System Settings → Privacy & Security → Accessibility**. AutoKey notices within a second.
(If macOS also asks about **Input Monitoring**, allow that too.)

**Still says to turn on Accessibility, even though it's on?** That entry belongs to an older build.
Select AutoKey in that list, click **−** to remove it, then open AutoKey again and turn it back on.
(`sh build.sh` now clears old entries for you.)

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
- **Unit tests** on macOS 15 and macOS 26: hold and tap timing, mouse buttons, sending to a chosen app, never typing into its own window, keys never left stuck down, choosing keys, the toggle key, bad input, rapid on/off, quitting mid-run, and the AFK keep-awake check
- **Build**, then check the app bundle and its code signature
- **Smoke test**: the app launches and stays open, and it also builds from a folder with spaces in its name

**Release:** `git tag v1.0 && git push --tags` builds the app and attaches `AutoKey.zip` to a GitHub Release.
