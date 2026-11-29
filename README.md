# GlanceSwitch

hey! this is a SandBox_epmi project. GlanceSwitch is a Mac app that switches your keyboard focus to whatever screen you're looking at. (and it was way harder than I thought it would be lol)

## What is it?

If you have more than one monitor, you look at one screen, but you have to click on it before you can type. GlanceSwitch uses your webcam to figure out which screen your face is pointing at and moves the focus there. So you just look and then type!

It's still a V0, so check the [known problems](#known-problems) before you blame your webcam.

## What you need

- a Mac with macOS 14 (Sonoma) or newer
- at least 2 screens (otherwise it's kind of pointless)
- a webcam, the built-in one is fine
- Xcode with Swift 5.10 or newer (free on the Mac App Store)

## How to install it

There's no download button yet, so you have to build it yourself.it's just a few commands.

**1. Get the code from git.

**2. Open Terminal in the project

**3. Build it:**

```bash
./scripts/build_app.sh release
```

If it dont work
**4. Sign it** (skip this if step 3 ended with `done`):

```bash
codesign --force --deep --sign - build/GlanceSwitch.app
```

**5. Open it:**

```bash
open build/GlanceSwitch.app
```

You should see a little **eye icon** in the menu bar at the top. There's no Dock icon, so don't look for one.

## First time setup

1. **Say yes to the camera**, so it can see which way you're facing.
2. **Say yes to Accessibility** (System Settings → Privacy & Security → Accessibility), so it can change the focus for you.
3. **Calibrate it:** click the eye → **Run Calibration…** and follow the red dot, about 20 seconds per screen. Turn your **head**, not just your eyes!
4. **Use a window on each screen:** click a window on one screen, then a window from a *different app* on the next one. That's how it learns what to focus.

Now turn your head and start typing :)

## How to use it

Just look at a screen for a moment (0.3 s by default). It won't switch while you're typing or using the mouse, because that would be SO annoying.

- **Pause / resume:** ⇧⌘G, or click the eye → **Paused**
- **Recalibrate:** eye → **Run Calibration…**
- **Settings:** eye → **Settings…**
- **Quit:** eye → **Quit Glance Switch**


## Is it spying on me?!!! 

Ofc Not !!! ur not that intresting and lowkey i dont want to see u nude lol
but really 

- the video stays on your Mac and is never recorded or uploaded (it runs locally with no internet )
- there's no networking code in the app at all
- it knows *that* you pressed a key (so it doesn't switch while you type) and checks for ⇧⌘G, but it doesn't store what you type
- it only saves your settings, and it forgets the calibration when you quit

## If it doesn't work

- **The build fails:** open Xcode once so it finishes installing, run `sudo xcode-select -s /Applications/Xcode.app`, then build again.
- **"No face detected":** check that the camera is allowed and not covered, and turn on a light.
- **Nothing happens when I turn my head:** calibrate, then use a window from a different app on each screen.
- **It picks the wrong screen:** recalibrate, especially if you moved your chair or a screen.
- **It switches too easily:** raise **Dwell threshold** or **Boundary hysteresis**.
- **I rebuilt it and the permissions stopped working:** remove GlanceSwitch from the Accessibility list, add it again and reopen the app. Signing with `-` makes macOS think it's a new app every time.

## Known problems

It's not perfect:

- you have to calibrate again every time you open it
- the camera turns on when the app opens, even if you paused it before quitting
- calibration might crash if your screens are diagonal (lined up at an edge but touching only at a corner, or not at all)
- you can't cancel calibration once it starts
- if it only saw your face for some screens, it can't switch to the others until you recalibrate
- ⇧⌘G is also "Find Previous" in lots of apps, so it might do both
- bad lighting = worse guesses
- only tested on my own setup

## How it works (for the curious)

I split it into 3 parts (splitting stuff up is good design, Robert C. Martin said :>):

1. **See** (`Perception/`): the camera takes frames and the app guesses which way your head is facing
2. **Match** (`Matching/`): turns the head direction into "ok, this is screen 1" or "screen 2". The calibration is here too
3. **Type** (`Actuation/`): actually moves the focus using macOS Accessibility stuff

There's also a **debounce** part (`Stability/`), so it doesn't switch every time you glance away for a split second.

```
Sources/
  GlanceSwitchCore/             the brain (no SwiftUI)
  GlanceSwitch/                 the actual app (menu bar + settings)
  GlanceSwitchCoreSmokeTests/   my tests
Resources/Info.plist            app info + camera permission text
scripts/build_app.sh            builds the .app
```

### Running the tests

```bash
swift run GlanceSwitchCoreSmokeTests
```

XCTest only comes with the full Xcode, so I made my own simple tests with assertions. I'll switch to real XCTest later, maybe.

### If you rebuild it a lot

Make a self-signed certificate named exactly `GlanceSwitch Local Dev` (Keychain Access → Certificate Assistant → Create a Certificate… → type *Code Signing*). Then the script signs the app for you, you can skip install step 4, and your permissions should survive rebuilds.

## Todo

- [ ] real XCTest tests
- [ ] remember the calibration
- [ ] make it faster
- [ ] better looking settings page
- [ ] more testing on different setups

## Thanks

Thanks to Stack Overflow,claude and Apple's documentation, I read them a lot.
