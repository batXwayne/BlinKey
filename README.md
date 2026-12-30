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

    ./build.sh
    open build/BlinKey.app

To package a DMG for both Apple silicon and Intel, run `./build.sh --dmg`.

Run the tests (the extra flag is only needed without full Xcode):

    swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing

### App icon

Pre-generated `Assets/AppIcon.icns` and `Assets/AppIcon.icon` are included so `./build.sh` works in a single step. To regenerate them from `Assets/app_icon.png` (or pass a custom `1024×1024` PNG or SVG):

    ./scripts/generate_app_icon.sh

Pass `--keep-iconset` on macOS to keep `Assets/AppIcon.iconset`. When full Xcode (`actool`) is installed, `./build.sh` compiles `Assets/AppIcon.icon` into `Assets.car` for macOS 26+ Liquid Glass rendering alongside the `Assets/AppIcon.icns` fallback.

## How it works

- **Light:** sets the `HIDCapsLockLED` property on the built-in keyboard. Caps Lock itself is never toggled, and the light goes back to macOS between bursts and on quit.
- **Notifications:** reads each watched app's unread count from two places: its Dock badge, and the system log line macOS writes when an app sets its count through the UserNotifications framework (WhatsApp does this). The app must be running, and alerts that don't change the count are not seen. Reading the log needs an administrator account.

- **Typing and Caps Lock:** asks macOS how long ago the keyboard and mouse were last used, and whether Caps Lock is on. It never sees which keys you press.

The light and unread counts use private macOS interfaces. macOS shows no permission prompts, but BlinKey can't go in the Mac App Store, and a macOS update could break it.

To watch light changes:

    log stream --level debug --predicate 'subsystem == "local.blinky.app"'
