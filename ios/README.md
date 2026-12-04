# Spectavi for iPhone

Point the camera at the skyline or the sea. Named buildings and live ships get
labels, coloured by distance: **red** under 1 mile,
**yellow** 1 to 2, **green** 2 to 3. Tap a label for details, or tap anywhere
else and the server works out what you are pointing at.

Requires iOS 17 and an iPhone with ARKit (any iPhone from the last several
years). Built with SwiftUI, ARKit, RealityKit, Vision and Core Location; no
third-party dependencies and no 3D asset files.

## Modes

| Mode | What it does | How |
| --- | --- | --- |
| **Skyline** | Labels buildings and ships, outlines the one you select | GPS + ARKit gravity-and-heading frame, server raycast, one-tap calibration |
| **Room** | Tap a real object (sofa, chair, car) and it gets a measured 3D grid box | Vision foreground segmentation for the silhouette, ARKit feature points and planes for depth, `BoxFit` in SpectaviKit; works without LiDAR |
| **Play** | Kid-friendly creatures to drop on tables and floors; tap to make them jump | Procedural RealityKit models with looping animations and gestures |
| **Stickers** | Cut a person out of a photo and place them life-size, e.g. on the sofa | Vision subject lifting, Core Image sticker border, textured RealityKit standee |

**Demo city** (Settings, on by default when no server is set) surrounds you
with simulated buildings and moving ships, so Skyline works anywhere. It
implements the same `SpectaviService` protocol as the real API client.
Every AR mode has a shutter button that saves the scene to Photos.

## How it works

```
iPhone                                         Spectavi server (../server)
──────────────────────────────────────         ─────────────────────────────
GPS position ─┐                                GET  /nearby   named buildings
ARKit pose    ├─► place markers by bearing ◄──      and recent AIS ships
(gravity +    │   and distance, every frame
 true north)  │
tap ray ──────┴─► heading + pitch ───────────► POST /identify  PostGIS raycast
landmark tap ───► measured heading ──────────► POST /calibrate compass offset
selected building ► wireframe outline ◄─────── GET  /buildings/:id footprint
```

- **Placement.** ARKit runs with `worldAlignment = .gravityAndHeading`, so its
  frame points at true north. Each marker's bearing and distance from your GPS
  position become a direction in that frame, which is projected to the screen
  every frame. ARKit's visual tracking keeps labels steady as you pan, far
  better than reading the compass directly.
- **Calibration.** ARKit takes north from the compass once, and phone compasses
  are often 5 to 15 degrees off, worse near steel and concrete. Tap
  **Calibrate**, pick a landmark you can see, centre it in the crosshair and tap
  **Set**. The server compares the true bearing with the measured one and every
  label shifts into place. You can also swipe a result after a tap and choose
  **Calibrate** if it names the building you meant. Apple's Location Anchors
  (VPS) would do this automatically but do not cover the Philippines, so this
  works anywhere.
- **Selected building outline.** Tap a label or a result and the building gets
  a glowing wireframe: its footprint (from `GET /buildings/:id`) extruded to
  its height, with floor lines and corners, projected the same way as labels.
  It is also a quick check of calibration: if the box sits beside the building,
  calibrate.
- **Ships** come from Open Waters AIS via the server and are moved along their
  reported course and speed between refreshes, so they glide instead of jump.
- **Floor setting.** Tell it which floor you are on (Settings). From a 13th
  floor balcony the server's raycast looks over low roofs to the towers behind.

## Code map

| Path | What it is |
| --- | --- |
| `Packages/SpectaviKit` | Platform-independent core: geodesy, AR-frame math, calibration, label de-cluttering, object box fitting, demo city, typed API client. No UIKit or ARKit, so `swift test` runs on Linux in CI. |
| `Spectavi/Views/Home` | Home screen, walkthrough, How it works, Why Spectavi, Settings |
| `Spectavi/Modes` | Room, Play and Stickers modes |
| `Spectavi/AR` | Shared ARKit scene controller, grid wireframes, capture button |
| `Spectavi/App` | `AppModel` (observable app state, refresh loop, identify and calibrate flows) and marker types |
| `Spectavi/Camera` | `ARCameraView` (ARKit session, per-frame projection, tap rays) and `LocationService` |
| `Spectavi/Views/Skyline` | Skyline mode: marker overlay, status and bottom bars, result and detail sheets, landmark picker |
| `Config` | `Base.xcconfig` (shared settings) and your git-ignored `Local.xcconfig` |

## Build to your iPhone

You need: a Mac with Xcode 16 or newer, your iPhone and a USB cable, and your
Apple Developer account signed in to Xcode (Xcode > Settings > Accounts).

1. **Get the code.**
   ```bash
   git clone https://github.com/ba5eem/Spectavi.git
   cd Spectavi/ios
   cp Config/Local.xcconfig.example Config/Local.xcconfig
   ```
2. **Set your team.** Open `Config/Local.xcconfig` and set
   `SPECTAVI_DEVELOPMENT_TEAM` to your Team ID (developer.apple.com > Account >
   Membership details). Optionally put your server's address in
   `SPECTAVI_SERVER_URL` (host and port only, no `http://`).
   *Alternative:* skip this file and pick your team in Xcode under the
   Spectavi target > Signing & Capabilities.
3. **Open** `Spectavi.xcodeproj` in Xcode. It resolves the local SpectaviKit
   package automatically.
4. **Prepare the phone.** Plug it in and tap **Trust**. On iOS 16 and later
   turn on Settings > Privacy & Security > **Developer Mode** and restart when
   asked.
5. **Run.** Choose your iPhone in the device menu at the top of Xcode and press
   ⌘R. The first build takes a minute. If the phone says "Untrusted Developer",
   go to Settings > General > VPN & Device Management and trust your account.
6. **In the app:** allow Camera and Location, enter the server address if you
   did not set one, tap **Test connection**, then point the phone around.

If Xcode reports that the bundle identifier is not available, change
`SPECTAVI_BUNDLE_ID` in `Local.xcconfig` to something unique, such as
`com.yourname.spectavi`.

## Running the server so the phone can reach it

The server runs on your Mac (see [`../server`](../server/README.md) to start it
and import an area). The phone needs a route to it:

| Where you are | Server address in the app | Notes |
| --- | --- | --- |
| Same Wi-Fi as the Mac | `192.168.x.y:3000` | Find the Mac's IP in System Settings > Wi-Fi > Details. Allow the Local Network prompt on the phone. |
| Anywhere, stable address (recommended for the beach) | `100.x.y.z:3000` | Install [Tailscale](https://tailscale.com) on the Mac and the iPhone, sign in to both with the same account, use the Mac's Tailscale IP. Free for personal use. |
| Anywhere, no install on the phone | `https://….trycloudflare.com` | On the Mac: `brew install cloudflared` then `cloudflared tunnel --url http://localhost:3000`. The URL changes each time you start it. |

Keep the Mac awake while you are out: `caffeinate -dims` in a Terminal window,
with the Mac plugged in.

## TestFlight (later)

1. In [App Store Connect](https://appstoreconnect.apple.com) create an app with
   the same bundle id as `SPECTAVI_BUNDLE_ID`.
2. In Xcode choose **Any iOS Device (arm64)**, then Product > **Archive**.
3. In the Organizer window, **Distribute App** > **TestFlight & App Store** >
   upload. Bump `CURRENT_PROJECT_VERSION` in the project settings for each new
   upload.
4. After processing (10 to 30 minutes), add yourself and testers in the
   TestFlight tab. Internal testers need no review; external testers need a
   short Beta App Review.

TestFlight builds talk to the server over the internet, so use the Tailscale or
https tunnel address, or host the server somewhere public.

## Tests

```bash
cd Packages/SpectaviKit && swift test     # on a Mac, or Linux with Swift 6
```

CI (`.github/workflows/ios.yml`) runs those tests on Linux and compiles the app
for a generic iPhone on a macOS runner.

## Data

Buildings © OpenStreetMap contributors and the Overture Maps Foundation (ODbL).
Ships from Open Waters AIS. Attribution is shown in the app's Settings.
