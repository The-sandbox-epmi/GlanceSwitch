# GlanceSwitch

hey! this is my project GlanceSwitch. its a Mac app that switches your keyboard focus to whatever screen you are looking at. i think its pretty cool (and it was way harder than i thought it would be lol)

## What is it??

If you have more than one monitor, you know the pain: you look at one screen but you have to click on it before you can type. GlanceSwitch uses your webcam to figure out which screen your face is pointing at, then it moves the focus there automatically. So you just look and then type!

## How does it work?

i split it into 3 parts (spilting  stuff up is good design Robert C. Martin said :>):

1. **See** (`Perception/`) – the camera takes frames and the app guesses which way your head is facing
2. **Match** (`Matching/`) – turns the head direction into "ok this is screen 1" or "screen 2". there is also a calibration thing where you look at each screen first so it learns
3. **Type** (`Actuation/`) – actually moves the focus using macOS Accessibility stuff

There is also a **debounce** thing (`Stability/`) so it doesnt switch every time you glance away for half a second. Otherwise it was SO annoying.

## Project layout

```
Sources/
  GlanceSwitchCore/        the brain (no SwiftUI)
  GlanceSwitch/            the actual app (menu bar + settings)
  GlanceSwitchCoreSmokeTests/   my tests
Resources/Info.plist       app info + camera permission text
scripts/build_app.sh       builds the .app
```

## Requirements

- a Mac running macOS 14 (Sonoma) or newer
- Swift 5.10
- a webcam
- full Xcode for the app itself (the Core part builds with just Command Line Tools)

## How to build it

```
./scripts/build_app.sh
```

then the app shows up in `build/GlanceSwitch.app`. you can pass `release` if you want the fast version:

```
./scripts/build_app.sh release
```

## Permissions

The first time you open it, macOS will ask for:

- **Camera** – so it can see where you're looking
- **Accessibility** – so it can change focus for you

It wont work without these, so please say yes. The video stays on your computer and is never recorded or uploaded (i checked).

## Running the tests

```
swift run GlanceSwitchCoreSmokeTests
```

i could not use XCTest because it only comes with the full Xcode, so i made my own simple tests with assertions. i will switch to real XCTest later maybe.

## Known problems

- it is not perfect, sometimes it picks the wrong screen if the lighting is bad
- you might have to calibrate again if you move your chair
- only tested on my own laptop setup

## Todo

- [ ] real XCTest tests
- [ ] make it faster
- [ ] better looking settings page
- [ ] more testing on different setups

## Thanks

thanks to Stack Overflow and Apple's documentation, i read them a lot.
