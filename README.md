# GlowMap

**English** · [Русский](README.ru.md)

An iPhone app that turns a cheap addressable fairy-light string into a smart one: pick a colour or
an effect, save scenes, set a schedule — and, if you want, map every LED with the phone camera so
effects follow the real shape of your window, wall or Christmas tree.

The string is driven by an ESP32 board running the open-source [WLED](https://kno.wled.ge)
firmware. The app talks to the board over your home Wi‑Fi; no cloud, no account.

> The app's interface is available in **Russian and Norwegian**. There is no English interface
> yet. The app is not in the App Store — you build it from this repository with Xcode (see below).

## What it does

- **Everyday control** — on/off, brightness, colour, speed.
- **17 ready-made effects** — running light, waterfall, rain, snowflakes, fire, candles, aurora,
  waves, plasma, fireworks, rainbow, meteors and others. Tap a colour while an effect is running
  and the effect is recoloured instead of being replaced.
- **Works with or without a map** — on a plain strip, effects that need a 2D shape are replaced by
  a similar-looking strip effect automatically.
- **Scenes** — save the current look under a name and bring it back with one tap.
- **Schedule** — choose one scene, or all scenes in turn, and switch-on / switch-off times. This is
  stored in the board itself, so it keeps working when the phone is away, and the chosen scene
  comes back after a power cut.
- **Camera mapping** — the app lights the LEDs one by one and finds each of them in the camera
  image. Two modes: a flat surface (window, wall) and a **tree**, shot from four sides. The map is
  uploaded to the board, and shape-aware effects then run on the board on their own.
- **Several strings** — a list of boards with their names; add a new one with a step-by-step
  wizard that lets you pick your home network and type only its password.
- **Advanced section** — effect constructor (stripes, gradient, spiral, rings, plasma, sparkles),
  scrolling text, map check and drawing, board details.

## What you need

| | |
|---|---|
| Lights | A WS281x addressable string (one chip per LED), 5 V. Developed with 100- and 200-LED USB strings (JH-CLD-01). |
| Controller | ESP32 DevKit with WLED 16.0.1, data on GPIO18 through a 220–470 Ω resistor. |
| Network | 2.4 GHz Wi‑Fi (the ESP32 does not use 5 GHz). |
| Phone | iPhone with iOS 17 or newer. |
| To build | A Mac with Xcode 16 or newer and an Apple ID. |

Wiring, WLED settings and the pitfalls found along the way are in [docs/ESP32.md](docs/ESP32.md)
(in Russian).

## Install

1. Flash WLED to the ESP32 with the web installer at [install.wled.me](https://install.wled.me)
   and wire the string as described in [docs/ESP32.md](docs/ESP32.md).
2. Clone this repository and open `Garland.xcodeproj` in Xcode.
3. Select the **Garland** target → *Signing & Capabilities* → choose your Team, and change the
   Bundle Identifier (`com.norgik.Garland`) to your own.
4. On the iPhone, turn on Developer Mode (Settings → Privacy & Security → Developer Mode),
   connect it to the Mac, select it as the destination and press ▶.
5. On first launch allow access to the local network — without it the app cannot find the board.
   The camera is needed only for mapping.

With a free Apple ID the installed app works for 7 days and then has to be installed again; with a
paid developer account — for a year.

## First start

1. Plug the string in. A new board creates its own Wi‑Fi network called `WLED-AP`.
2. In the app choose *add a string* and follow the wizard: connect the phone to `WLED-AP` when it
   asks, pick your home network, type its password, then give the string a name and the number
   of LEDs.
3. The board appears in the list — from here on the app finds it by itself.
4. Optional: scan the string with the camera (*flat wall* or *tree* on the home screen). Repeat
   only after the string has been re-hung.

## For developers

- SwiftUI, no third-party dependencies. WLED is controlled through its JSON API, live preview
  through WebSocket, phone-computed effects through DDP (UDP 4048).
- Strings live in String Catalogs (`Localizable.xcstrings`, `InfoPlist.xcstrings`); the source
  language is Russian, so the keys are Russian phrases. Adding a language means adding a column
  there and one entry in `Localization.swift`.
- Tests:

  ```bash
  xcodebuild test -project Garland.xcodeproj -scheme Garland -destination 'platform=iOS Simulator,name=iPhone 17'
  ```

- The project started with the string's stock Bluetooth controller (`LEDDMX-00`, LED LAMP app
  family). Those screens are still in the app under *Developer*; the protocol notes are in
  [docs/BLE.md](docs/BLE.md), [docs/PIXEL-TEST.md](docs/PIXEL-TEST.md) and
  [docs/SNIFF.md](docs/SNIFF.md) (in Russian).

## License

**PolyForm Noncommercial 1.0.0** — free for personal, hobby, educational and research use,
including modifications and sharing. Selling it, or using it in a commercial product or service,
is not permitted without the author's written permission. See [LICENSE](LICENSE).

GlowMap is an independent project and is not affiliated with WLED or with any lights manufacturer.
