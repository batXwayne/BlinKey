# BlinKey

A menu bar app that blinks the Caps Lock light when an app has unread notifications. Each rule sets an app, a blink pattern, and when to stop.

It tries to remind without nagging:

- **Loses interest:** blinks often at first, then every 10 seconds, every minute, and finally every 5 minutes. Something new perks it up again. Each rule can blink steadily or a set number of times instead.
- **Takes a hint:** double-tap Caps Lock, or choose Shh in the menu, to quiet it until something new arrives. Press firmly, since macOS ignores very quick Caps Lock presses.
- **Waits for a good moment:** holds off while you type. After 5 minutes without keyboard or mouse use, it waits until you're back.

## Install

1. Download `BlinKey.dmg` from the [latest release](https://github.com/batXwayne/BlinKey/releases/latest), open it, and drag BlinKey to Applications.
2. Open BlinKey. macOS blocks it the first time, because the app isn't notarized by Apple.
3. Go to System Settings › Privacy & Security, scroll down, and click **Open Anyway**.

BlinKey then appears in the menu bar. Needs macOS 14 or later and an administrator account. It has been tested only on an M1 MacBook Air with macOS 27; the Intel version is untested.

## Build

Needs only the Xcode command line tools (macOS 14 or later):

1. Build `build/BlinKey.app` for this Mac:

       ./scripts/build.sh

2. Open it:

       open build/BlinKey.app

Run the tests (the extra flag is only needed without full Xcode):

    swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing

### Create a DMG

To build a universal (Apple silicon and Intel) app and package it into `build/BlinKey.dmg` with the custom installer window:

1. Install `create-dmg` (once):

       brew install create-dmg

2. Run the DMG build script from the repository root:

       ./scripts/build_dmg.sh

   macOS may ask for permission to let Terminal control Finder the first time `create-dmg` runs. The finished installer is written to `build/BlinKey.dmg`.

   *(If you don't have `create-dmg` and only want a plain universal DMG via `hdiutil`, run `./scripts/build.sh --dmg` instead. It writes `build/BlinKey-plain.dmg`.)*

### DMG background

A pre-generated Retina TIFF (`Assets/dmg_background.tiff`, built from `Assets/dmg_background.svg`) is included so `./scripts/build_dmg.sh` works in a single step. To change the installer background:

1. Edit `Assets/dmg_background.svg` (or prepare a custom SVG or `1520×856` PNG matching the `760×428` content area).
2. Regenerate `Assets/dmg_background.tiff` (requires `rsvg-convert` or ImageMagick `magick` for SVG input; uses built-in `sips` and `tiffutil` on macOS):

       ./scripts/generate_dmg_background.sh
       # or with a custom file:
       ./scripts/generate_dmg_background.sh path/to/background.svg

3. If you move where the icons should sit, update `--window-size`, `--icon-size`, `--icon`, or `--app-drop-link` in `scripts/build_dmg.sh`.
4. Rebuild the DMG:

       ./scripts/build_dmg.sh

### App icon

Pre-generated `Assets/AppIcon.icns` and `Assets/AppIcon.icon` are included so `./scripts/build.sh` works in a single step. To regenerate them from `Assets/app_icon.png` (or pass a custom `1024×1024` PNG or SVG):

    ./scripts/generate_app_icon.sh

Pass `--keep-iconset` on macOS to keep `Assets/AppIcon.iconset`. When full Xcode (`actool`) is installed, `./scripts/build.sh` and `./scripts/build_dmg.sh` compile `Assets/AppIcon.icon` into `Assets.car` for macOS 26+ Liquid Glass rendering alongside the `Assets/AppIcon.icns` fallback.

## How it works

- **Light:** sets the `HIDCapsLockLED` property on the built-in keyboard. Caps Lock itself is never toggled, and the light goes back to macOS between bursts and on quit.
- **Notifications:** reads each watched app's unread count from two places: its Dock badge, and the system log line macOS writes when an app sets its count through the UserNotifications framework (WhatsApp does this). The app must be running, and alerts that don't change the count are not seen. Reading the log needs an administrator account.

- **Typing and Caps Lock:** asks macOS how long ago the keyboard and mouse were last used, and whether Caps Lock is on. It never sees which keys you press.

The light and unread counts use private macOS interfaces. macOS shows no permission prompts, but BlinKey can't go in the Mac App Store, and a macOS update could break it.

To watch light changes:

    log stream --level debug --predicate 'subsystem == "local.blinky.app"'
