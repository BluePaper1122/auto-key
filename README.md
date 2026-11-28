# AutoKey

![CI](https://github.com/BluePaper1122/auto-key/actions/workflows/ci.yml/badge.svg)

A tiny macOS app that **holds down** or **auto-taps** any keys (Space, W, anything) and turns on/off with a hotkey. Think autoclicker, but for keys. It keeps your Mac awake while running, so it works while you're AFK.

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
**System Settings → Privacy & Security → Accessibility**, then quit and reopen AutoKey.
(If macOS also asks about **Input Monitoring**, allow that too.)

## Use

| Setting | What it does |
|---|---|
| **Keys** | Click **Set**, press the keys you want (e.g. Space then W), click **Done**. Default: Space + W. |
| **Toggle key** | Click **Set** and press a key. Default **F6** (on a MacBook: `fn` + F6). |
| **Mode** | **Hold** = keys stay pressed. **Tap** = keys are pressed every N ms. |

Switch to your game or app and press the toggle key to start, then press it again to stop.

## AFK notes

- While it's running, the screen won't sleep, dim, lock or show the screen saver.
- Keep the lid open (a MacBook sleeps when the lid closes) and plug in for long sessions.
- Modifier keys (Shift, Ctrl, Option, ⌘) can't be held.
- If you rebuild the app, remove AutoKey from the Accessibility list and add it again.

## Tests and CI/CD

`sh test.sh` runs the tests on your Mac (no real keys get pressed).

Every push to GitHub runs [`.github/workflows/ci.yml`](.github/workflows/ci.yml):

- **Lint** the shell scripts
- **Unit tests** on macOS 15 and macOS 26: hold and tap timing, keys never left stuck down, choosing keys, the toggle key, bad input, rapid on/off, quitting mid-run, and the AFK keep-awake check
- **Build**, then check the app bundle and its code signature
- **Smoke test**: the app launches and stays open, and it also builds from a folder with spaces in its name

**Release:** `git tag v1.0 && git push --tags` builds the app and attaches `AutoKey.zip` to a GitHub Release.
