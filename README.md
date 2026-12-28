<div align="center">

<a href="https://www.youtube.com/watch?v=POa255JazMo">
  <img width="100%" alt="Liquid Glass KDE Widgets" src="0-images/header.png" />
</a>

# Liquid Glass — macOS Widgets for KDE

<i>v2.0</i><br>
macOS&nbsp;Tahoe / iOS-style liquid-glass widgets for KDE Plasma 6.<br><br>

<a href="https://github.com/jaxparrow07/liquidglass-kde-widgets/releases/latest">
  <img src="https://img.shields.io/github/downloads/jaxparrow07/liquidglass-kde-widgets/latest/total?style=for-the-badge" alt="Download Latest Release">
</a>
<a href="https://www.opendesktop.org/c/2362936/">
  <img src="https://img.shields.io/badge/KDE_Store-Download-blue?style=for-the-badge&logo=kde" alt="KDE Store Collection">
</a>
<br><br>
<a href="https://www.buymeacoffee.com/jaxparrow07">
  <img src="https://img.buymeacoffee.com/button-api/?text=Buy%20me%20a%20coffee&emoji=%E2%98%95&slug=jaxparrow07&button_colour=FFDD00&font_colour=000000&font_family=Poppins&outline_colour=000000&coffee_colour=ffffff" alt="Buy me a coffee" height="50">
</a>

</div>

---

An extensive widget set inspired from the latest MacOS (tahoe), along with liquid glass effect. Rather than taking the control away from the user, the widget offers all the parameters to be configured so you can basically customize EVERYTHING. The background for the widget is a custom shader, and even the solid modes are rendered by the shader since it supports gradients as well. If you want to make the custom styling consistent across your other widgets, you can simply copy and paste the widget style onto the other widgets.

**Note: For use with video wallpapers, enable continuous sampling of background in the config (extra battery drain)** 

## Widgets

### Clocks

<img src="0-images/clocks_glass.png" width="100%">
<img src="0-images/clocks_solid.png" width="100%">


### World / City clocks

<img src="0-images/clocks_city1-2.png" width="100%">
<img src="0-images/city_3-city_digital.png" width="100%">

DST-correct per-zone time, half-hour offsets handled.

### Music

<img src="0-images/music_glass.png" width="100%">
<img src="0-images/music_solid.png" width="100%">

Now-playing controls for whatever's playing on your system (MPRIS). **Supports synced lyrics via LRCLIB**, and adapts between wide and tall-wide layouts.
as you resize it. **You gotta check the next/previous song album flip, it took me several hours to get it right :)**

> Playing songs from a browser? Album art needs a one-time setup — see [Additional Setup → Media (Browser Album Art)](#media-browser-album-art).

### Weather

<img src="0-images/weather.png" width="100%">
A better looking weather widget for your desktop. Auto colors based on the weather and time.
A compact **panel** variant is also available (see below).

### Calendar

<img src="0-images/calendar.png" width="100%">

Stretch the widget wide to see upcoming events fetched from your actual calendar.

> **Note:** the events side panel reads from KDE's calendar system (Akonadi). It needs a little
> one-time setup — see [Additional Setup → Calendar Events](#calendar-events-akonadi).

### Timer

<img src="0-images/timer.png" width="100%">

A countdown timer with quick presets and a notification when time's up. Works on both the desktop and
the panel. I tried to make the animations 1:1 as much as possible despite the limiations QML has.

### Panel widgets

<img src="0-images/panel_widgets.png" width="100%">

Several widgets ship a compact **panel** representation (e.g. Weather, Timer) that follows your
system theme, with the full view shown on click.

**NOTE: WEATHER ON PANEL IS A SEPARATE WIDGET NAMED "Weather (Panel)"**

---

## Installation

### Prerequisites

- KDE Plasma **6.x** and Qt **6.x**
- `kpackagetool6` (ships with Plasma), plus `jq` and `zip`
- `qsb` (from `qt6-base-dev-tools`) — **only** needed if you rebuild the shaders

Clone the repository:

```bash
git clone https://github.com/jaxparrow07/liquidglass-kde-widgets.git
cd liquidglass-kde-widgets
```


### Method 1 — Install script (recommended)

Install everything:

```bash
./install.sh --all        # or: ./install.sh -a
```

Or install a single widget by its package name:

```bash
./install.sh <package_name>
```

Available package names:

| Package | Widget |
|---|---|
| `calendar` | Calendar |
| `clock-analog` / `clock-analog-2` / `clock-analog-3` | Analog clocks I / II / III |
| `clock-digital` | Digital clock |
| `clock-glass-text` | Glass-text clock (the digits are the glass) |
| `date` | Date |
| `events` | Events (upcoming events by day) |
| `up-next` | Up Next (today, the coming days, or an hour timeline) |
| `city-1` / `city-2` / `city-3` / `city-digital` | World / City clocks |
| `music` | Music player |
| `photos` | Photos |
| `weather` | Weather |
| `weather-panel` | Weather (panel) |
| `timer` | Timer |

The install script restarts Plasma Shell for you on success.

### Method 2 — Install from file

Download the packaged widgets from the [releases page](https://github.com/jaxparrow07/liquidglass-kde-widgets/releases/latest)
and load them manually:

1. **Desktop** → Right Click → **Enter Edit Mode**
2. **Add Widget** → **Get Widgets** → **Install Widget From Local File**
3. Select the downloaded `.plasmoid` file

### Method 3 — Manual

```bash
kpackagetool6 --type=Plasma/Applet -i packages/<package_name>   # install
kpackagetool6 --type=Plasma/Applet -u packages/<package_name>   # update
killall plasmashell && kstart plasmashell                       # restart
```

---

## Translations & Contributing

Every user-facing string is translatable. To add a language, see the
[Translation Guide](translate/TRANSLATE.md). For everything else (reporting bugs, suggesting widgets,
setting up, opening a pull request), read [CONTRIBUTING.md](CONTRIBUTING.md). For anything visual,
follow the [Design Guidelines](DESIGN.md).

> [!IMPORTANT]
> **Have an idea for a widget?** Anyone can suggest one, no coding needed: open a
> [New widget request](https://github.com/jaxparrow07/liquidglass-kde-widgets/issues/new?template=new-widget-request.md).
>
> **Building a new widget?** Only **macOS-style** widgets are accepted, and new widgets start as a
> request issue. Unrelated widgets can't be merged. See [CONTRIBUTING.md](CONTRIBUTING.md) before
> you start.

---

## Additional Setup

### Calendar Events (Akonadi)

The Calendar widget's events side panel reads from KDE's calendar system.

1. The base calendar support (`plasma-workspace`) is always present on Plasma 6. To pull in
   events from your synced accounts (Nextcloud, Google, Outlook, …), install the PIM plugin:

   ```bash
   sudo apt install kpim6-kdepim-addons
   ```

   This also pulls in `kdepim-runtime` (the Akonadi server). Holiday and astronomical event
   plugins ship with Plasma and need nothing extra.

2. Add and sync your calendar sources in **Merkuro Calendar** or **KOrganizer** — the widget
   shows whatever Akonadi has already synced.

3. In the widget's settings, enable the calendar plugins (e.g. *pimevents*, *holidays*) and
   tick the collections you want to display.

Without this setup the side panel simply shows **"No upcoming events"**.

### Media (Browser Album Art)

The Music widget reads now-playing info over MPRIS. Native apps (Spotify, VLC, Elisa, …)
expose their album art automatically, but songs played **in a browser** (YouTube Music,
SoundCloud, Spotify Web, …) won't show album art unless the browser is bridged to MPRIS.

Install the **Plasma Integration** browser extension to fix this:

- [Plasma Integration for Chrome / Chromium / Edge](https://chromewebstore.google.com/detail/plasma-integration/cimiefiiaegbelhefglklhhakcgmhkai)
- [Plasma Integration for Firefox](https://addons.mozilla.org/firefox/addon/plasma-integration/)

You may also need the host package on the system side:

```bash
sudo apt install plasma-browser-integration
```

Without this, browser playback may still show controls but with no album art.

---

## License

The source code in this repository is licensed under the **GNU General Public License v3.0 (GPL-3.0)**. See [`LICENSE`](LICENSE).

You are free to use, modify, and redistribute the code under those terms, including keeping copyright and attribution notices intact, providing the source, and licensing any derivative work under GPL-3.0.

### Third-party assets (not covered by the GPL)

The bundled **fonts and icons are sourced from Apple's design system**. They are **not** part of this project's GPL-licensed code. They remain the property of Apple Inc. and are included here for **personal, non-commercial use only**. I do not hold the rights to relicense them, and nothing in this repository's license grants you any rights to them beyond what Apple allows.

If you redistribute this project, you are responsible for making sure you have the right to redistribute these assets, or for removing them.

**Disclaimer:** this project is **not affiliated with, endorsed by, or sponsored by Apple Inc.** All product names, logos, and brands are property of their respective owners.

## Official Sources & Paid Copies

This project is **free**. The only official download locations are:

- GitHub: https://github.com/jaxparrow07/liquidglass-kde-widgets
- GitHub Releases: https://github.com/jaxparrow07/liquidglass-kde-widgets/releases/latest
- KDE Store: https://www.opendesktop.org/c/2362936/

**Be careful with paid "installers", "packs", and scripts.** Because the code is open source, anyone is allowed to link to it, make videos about it, or write a script that downloads and installs it. Some people sell these as if they were their own product. I'm not affiliated with them, I don't receive anything from those sales, and you never need to pay for this project.

Before paying for anything that claims to include Liquid Glass widgets:

- Check whether it simply downloads the files from the official links above.
- Check the install script. The official one is `install.sh` in this repo and takes about a minute to run yourself.
- Don't run scripts from sources you don't trust without reading them first. An install script runs with your user's permissions.

If you find someone **removing attribution, hiding the source, or claiming this work as their own**, please open an issue or contact me. Those cases violate the license, and I'll follow up.

If you like the project, the best way to support it is the Buy Me a Coffee link at the top, or a star on the repo.

## AI Disclosure

Most parts of this project is AI-assisted / spec developed. THIS PROJECT IS NOT VIBE CODED. I've manually rewritten several parts of the project and tested these for countless hours for all edge cases. Obviously, this wasn't developed with a single prompt, but I won't say I did all the heavy lifting. Perhaps this is what developing has come to, just shipping and making things faster. Because, USING AI, this project has taken me close to two months, and it would've taken me atleast 3-4 months without it. I, as a college student wouldn't have put that much time into a hobby project. So, I suppose as long as what you ship doesn't cost real money or is not slop, it's fine... I guess.
