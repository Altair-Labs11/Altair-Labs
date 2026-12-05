# Cloak

A native iOS app (SwiftUI, iOS 17+) that makes your iPhone and your other devices appear to be somewhere else.

## What it changes, and what it can't

| Location signal | Who uses it | Cloak |
|---|---|---|
| **IP address** | Websites, streaming services, ad networks, IP lookups, most apps' region checks | ✅ Changed. All traffic goes through a WireGuard server in the city you pick. |
| **Your other devices' IPs** | Same, on your Mac, PC, iPad, Android, Linux, router (and so TVs and consoles) | ✅ Each device gets its own key on every location, shared from the phone as a QR code or `.conf` file. |
| **GPS** | Maps, Find My, ride-share and other apps that ask for Location Services | ⚠️ Only with a Mac. iOS gives no App Store app a way to override the system GPS. `scripts/cloak-gps Tokyo` moves a connected iPhone's GPS in one command, and Cloak copies that command for any spot or location you pick. |

Kill switch (`includeAllNetworks`) and "always stay cloaked" (on-demand) keep your real IP from leaking. IPv6 is routed into the tunnel too, so it can't leak around it.

## How it fits together

```
iPhone (Cloak app) ──WireGuard──▶  your server in Tokyo   ──▶ internet sees Tokyo
Mac / PC / router  ──WireGuard──▶  your server in London  ──▶ internet sees London
```

- **Cloak** (app target): map, location picker, device manager, settings and GPX exporter.
- **CloakTunnel** (Network Extension, packet tunnel): runs WireGuard through [WireGuardKit](https://git.zx2c4.com/wireguard-apple).
- **server/setup-cloak-server.sh**: turns any $4–6/month Ubuntu or Debian VPS into a location. It pre-creates device slots (slot 0 is the iPhone; slots 1 and up are other devices) and prints one JSON file the app imports. No account system or backend needed.

## 1. Create a location (once per city)

Rent a small Ubuntu server in the city you want (DigitalOcean, Vultr, Hetzner, Linode, Lightsail…), then:

```bash
scp server/setup-cloak-server.sh root@SERVER_IP:
ssh root@SERVER_IP
sudo bash setup-cloak-server.sh --city "Tokyo" --country JP --lat 35.68 --lon 139.69
```

When it finishes it shows a QR code. In Cloak, tap **Scan server QR code** (or **Locations ▸ + ▸ Scan QR code**) and point the camera at it. That's it: the location is added and selected.

The QR code only carries the iPhone's key. To also set up your other devices, get the full file `/root/cloak-server.json` onto the phone (`scp` it to your Mac and AirDrop it, then choose Cloak; or use **Open server file** / **Paste from clipboard**). Opening it after scanning keeps the same location and adds the extra device slots. Both hold private keys, so treat them like a password.

Afterwards on the server:

- `sudo cloak qr`: show the iPhone QR code again
- `sudo cloak add-peers 5`: more device slots (import the JSON again)
- `sudo cloak bundle`: print the JSON again
- `sudo cloak status`: see which devices are connected

If your cloud provider has its own firewall, allow inbound **UDP 51820**.

## 2. Build the app

Requirements: a Mac with Xcode 15+, [XcodeGen](https://github.com/yonaskolb/XcodeGen), Go (WireGuardKit compiles wireguard-go), and a **paid Apple Developer account**, because Network Extensions don't work with a free account.

```bash
brew install xcodegen go
cd cloak
xcodegen            # generates Cloak.xcodeproj, Info.plists and entitlements
open Cloak.xcodeproj
```

1. In `project.yml`, set `DEVELOPMENT_TEAM` to your Team ID (or pick your team in Signing & Capabilities). Change the `com.altairlabs.cloak` bundle IDs if you need to.
2. WireGuardKit is vendored in `Vendor/WireGuardKit` (wireguard-apple 1.0.15-26 with two small patches for current Xcode and Go, listed in `Vendor/WireGuardKit/PATCHES.md`). The `WireGuardGoBridge` target runs `make` in `Vendor/WireGuardKit/Sources/WireGuardKitGo`, which builds `libwg-go.a` before the tunnel extension links.
3. Run on a real iPhone (packet tunnels don't run in the Simulator). The first time you connect, iOS asks to add a VPN configuration. Tap **Allow**.

Command-line build and install (find the device ID with `xcrun devicectl list devices`):

```bash
xcodebuild -project Cloak.xcodeproj -scheme Cloak -destination 'id=DEVICE_ID' \
  -derivedDataPath DerivedData -allowProvisioningUpdates build
xcrun devicectl device install app --device DEVICE_ID DerivedData/Build/Products/Debug-iphoneos/Cloak.app
xcrun devicectl device process launch --device DEVICE_ID com.altairlabs.cloak
```

## 3. Your other devices

**Devices ▸ +** adds a device and gives it a slot. Its page shows a QR code and a shareable `.conf` file for each location, plus setup steps for that platform (WireGuard app on Mac, Windows, iOS, Android or Linux, or your router's VPN client).

Add your **router** to cloak everything on your Wi-Fi at once, including smart TVs and consoles that can't run a VPN themselves.

On those devices you switch locations in their own WireGuard app. Switching them all from the phone would need a central relay server, which isn't built yet.

## GPS (with a Mac)

**Cloak GPS** is a Mac app for this: search an address or click the map, save places like Home, then **Move iPhone here** or **Back to real GPS**. Build the `CloakGPS` scheme in Xcode (or `xcodebuild -scheme CloakGPS -configuration Release`) and copy `Cloak GPS.app` to Applications. The first time, choose your iPhone; it's remembered, and the app never switches to another paired phone on its own.

A simulated location stays on after the phone loses its connection to the Mac: tested for a full day away from the Mac. Restarting the phone always ends it.

`scripts/cloak-gps` moves the GPS of an iPhone connected to your Mac (cable or same Wi-Fi, Developer Mode on). It uses Xcode's `devicectl`, so nothing else to install. Put it on your PATH once:

```bash
ln -sf "$PWD/scripts/cloak-gps" /opt/homebrew/bin/cloak-gps
```

Then:

```bash
cloak-gps Tokyo               # search for a place
cloak-gps "Times Square"
cloak-gps 35.68 139.69        # exact coordinates
cloak-gps clear               # back to the real GPS
```

Every app on the phone sees the new position until you run `cloak-gps clear` or restart the phone. It remembers your phone (in `~/.cloak-gps-device`) and refuses to act on any other paired iPhone; use `--device "Name"` once to choose a different one.

From the phone: **Settings ▸ GPS location** lets you search, tap the map, or pick one of your locations ("Match a location"), then **Copy command for your Mac** and paste it in Terminal (Universal Clipboard). Or touch and hold a location in the **Locations** tab and choose **Copy Mac command to move GPS here**. The GPX export still works with Xcode's **Debug ▸ Simulate Location**.

## Project layout

```
cloak/
├── project.yml                     XcodeGen spec (app, tunnel extension, wireguard-go build)
├── Cloak/
│   ├── App/CloakApp.swift          entry point + tabs
│   ├── Models/Models.swift         servers, device slots, device kinds
│   ├── Services/
│   │   ├── CloakStore.swift        import/validate server files, devices, persistence
│   │   ├── TunnelManager.swift     NETunnelProviderManager: connect, hop, disconnect
│   │   ├── ConfigBuilder.swift     tunnel spec + wg-quick .conf generation
│   │   └── Utilities.swift         IP-location check, QR codes, GPX export
│   ├── Views/                      Home (map), Locations, Devices, Settings/GPS
│   └── Assets.xcassets             app icon, accent colour
├── CloakTunnel/PacketTunnelProvider.swift   WireGuardKit adapter
├── Shared/TunnelSpec.swift         app ⇄ extension config contract
├── server/setup-cloak-server.sh    one-command WireGuard location setup
├── scripts/cloak-gps               move a connected iPhone's GPS from a Mac in one command
└── Vendor/WireGuardKit/            patched WireGuardKit (Swift package + wireguard-go Makefile)
```

## Notes

- A location change only hides what the network reveals. Being signed in to accounts, cookies, your SIM's carrier and your device language can still give away where you are.
- Respect the terms of the services you use, and the law where you are.
- App Store review: VPN apps must be published by an organization account, and declare encryption use (WireGuard qualifies for the standard exemption, but answer the export-compliance questions).
