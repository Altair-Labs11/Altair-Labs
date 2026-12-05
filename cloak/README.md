# Cloak GPS

A Mac app that changes where your iPhone says it is. Pick a place on the map, press **Move iPhone here**, and every app on the phone (Maps, Find My, and the rest) sees that spot instead of your real location.

## What you need

**On the Mac**

1. **macOS 27 or later.** It's a free update in Software Update, but needs a Mac with Apple silicon (M1 or newer); macOS 26 was the last version for Intel Macs.
2. **Xcode 27 or later**, free from the Mac App Store. Open it once so it finishes setting up; after that it only has to be installed, not open.
3. **Cloak GPS** (build it below, or copy `Cloak GPS.app` to Applications).

**On the iPhone**

4. **iOS 27 or later**: **Settings ▸ General ▸ Software Update**.
5. **Paired with the Mac**: plug it in once with a cable and tap **Trust**.
6. **Developer Mode on** (steps below).

Cloak GPS checks all of this. If the Mac is older than macOS 27 or Xcode is missing or older than 27, it shows what to update with a button (Software Update, or Xcode 27 in the Mac App Store), and it shows a connected iPhone's iOS version and warns if it's older than iOS 27. **Help** has the same links. The 27 versions are needed because the command that moves the phone's location (`devicectl device simulate location`) arrived with Xcode 27.

No iPhone app, server, VPN or paid Apple Developer account is needed.

## Turn on Developer Mode (once, about 5 minutes)

Developer Mode is a setting on your iPhone that lets your Mac change its location. Cloak GPS has these same steps under **Help ▸ How to Turn On Developer Mode**.

1. **Plug your iPhone into the Mac** with your charging cable, and unlock it.
2. **Tap "Trust"** if your iPhone asks "Trust This Computer?", then type your passcode. (No message? You've already done this.)
3. **Open Xcode on the Mac** and leave the iPhone plugged in for about 2 minutes. This makes the Developer Mode switch show up. You can close Xcode afterwards.
4. **On the iPhone, open Settings ▸ Privacy & Security**, scroll all the way down, and tap **Developer Mode**.
5. **Turn the switch on** and tap **Restart**. The iPhone turns off and back on by itself.
6. **Unlock it and tap "Turn On"** when it asks, then type your passcode. Done!

Can't find Developer Mode? Keep the iPhone plugged in and unlocked, open Xcode again, wait a bit longer, then reopen Settings. To turn it off later, go back to the same switch.

## Using it

1. With the phone on the same Wi-Fi as the Mac (or plugged in) and unlocked, open Cloak GPS.
2. Start typing an address and pick a suggestion, or click anywhere on the map.
3. Press **Move iPhone here**.
4. Press **Back to real GPS** to undo it.

**Save this place…** keeps spots like Home one click away.

The location stays on after the phone leaves the Mac. It was tested for a full day away from the Mac. To change it or turn it off, the phone has to be near the Mac again. **Restarting the phone always brings back the real GPS**, Mac or not.

The first time, Cloak GPS asks which iPhone is yours and remembers it. It never switches to another iPhone that is paired with the same Mac.

## Build

```bash
brew install xcodegen
cd cloak
xcodegen
xcodebuild -project Cloak.xcodeproj -scheme CloakGPS -configuration Release \
  -destination 'platform=macOS' -derivedDataPath DerivedData build
cp -R "DerivedData/Build/Products/Release/Cloak GPS.app" /Applications/
```

Or open `Cloak.xcodeproj` in Xcode and run the **CloakGPS** scheme. The app is signed to run locally, so no developer account is needed.

## Share it

`scripts/release.sh` builds Cloak GPS, signs it with Developer ID, has Apple notarize it, and writes `dist/Cloak-GPS-<version>.zip`. Send that zip any way you like (AirDrop, a cloud drive, a message). On the other Mac it opens like any downloaded app: unzip, drag to Applications, double-click, and click **Open** once. It needs Xcode signed in to the Apple Developer account (Developer ID signing and notarization are included in the membership).

Mac apps on TestFlight and the Mac App Store must be sandboxed, and a sandboxed app can't run Xcode's `devicectl`, so Cloak GPS can't be distributed there.

## From Terminal (optional)

`scripts/cloak-gps` does the same thing from the command line. Put it on your PATH once:

```bash
ln -sf "$PWD/scripts/cloak-gps" /opt/homebrew/bin/cloak-gps
```

Then:

```bash
cloak-gps "Times Square, New York"      # an address or place
cloak-gps 40.75800 -73.98550            # exact coordinates
cloak-gps clear                          # back to the real GPS
```

It remembers your phone in `~/.cloak-gps-device` and refuses to act on any other paired iPhone. Use `--device "Name"` once to choose a different one.

## How it works

iOS doesn't let any iPhone app change the system GPS, whether it comes from the App Store, TestFlight or Xcode. A Mac can, through the developer tools that ship with Xcode: Cloak GPS runs `xcrun devicectl device simulate location`, which iOS only accepts from a paired Mac when Developer Mode is on.

## Project layout

```
cloak/
├── project.yml                  XcodeGen spec (the CloakGPS Mac app)
├── CloakGPS/
│   ├── CloakGPSApp.swift        window, map, saved places, Get Xcode link
│   ├── AddressCompleter.swift   address suggestions while typing (MapKit)
│   └── PhoneControl.swift       finds the iPhone and moves its GPS via devicectl
└── scripts/cloak-gps            the same thing as a command-line tool
```

## Notes

- Apps that check your location in other ways (your IP address, Wi-Fi networks, cell towers) can still tell where you really are.
- Some apps ban accounts caught faking location, and anyone who relies on your shared location, for example in an emergency, will see the fake spot.
