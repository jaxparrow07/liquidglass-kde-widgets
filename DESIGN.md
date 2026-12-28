# Design Guidelines

How widgets in this repo should look and behave. Read this before designing a new widget,
proposing one, or changing anything visual. For code structure and the rendering pipeline, see
[AGENTS.md](AGENTS.md).

## Design target

Every widget is a recreation of a **macOS Tahoe / iOS widget**, not a new design that borrows the
style. When in doubt, match Apple's version: layout, hierarchy, type, spacing and motion.

- Each widget should map to a widget or system surface that exists on macOS / iOS (Clock, World
  Clock, Weather, Calendar, Music / Now Playing, Timer, …). A widget with no macOS counterpart
  needs a strong reason to be in this repo (see [CONTRIBUTING.md](CONTRIBUTING.md#building-a-new-widget)).
- Content first: one glanceable purpose per widget. No settings, toolbars or dense controls on the
  face of the widget; configuration lives in the config dialog.
- The glass **is** the background. Widgets set `Plasmoid.backgroundHints: NoBackground` and draw a
  single `LiquidGlass` that fills the widget. Don't stack extra opaque panels on top of it.

## Style modes

Every widget must look right in all of these combinations, which the user picks in Appearance:

| `styleMode` | `appearance` | Result |
|---|---|---|
| 0 Glass | 0 Dark | Dark-tinted glass, white content (the default look) |
| 0 Glass | 1 Light | Light-tinted glass, dark content |
| 1 Solid | 0 Dark | Opaque dark background, white content |
| 1 Solid | 1 Light | Opaque light background, dark content |
| either | 2 Follow system | Resolves to Dark or Light from the Plasma color scheme |

Screenshot all of them before opening a PR. The fallback path (flat tinted rectangle used in
panels and `plasmoidviewer`) must also stay legible.

## Focus states

macOS widgets go quiet when a window takes focus: the content dims and nothing decorative moves
(reference: `out of focus.png`). Two independent settings (Appearance → Style) produce it:

| Switch automatically | Dim when a window is focused | Desktop focused → window focused |
|---|---|---|
| on | on (default) | Solid → dimmed glass, the macOS behaviour |
| on | off | Solid → glass |
| off, Glass | on | Glass → dimmed glass |
| off, Solid | on | Solid → dimmed solid |
| off | off | no change |

Dimming is a **state, not a material**, so it isn't a preset and works over either style.

- **Relative.** Content isn't recoloured; it is drawn inside a `DimLayer` (`1-common/components/DimLayer.qml`),
  whose opacity is `colors.contentOpacity` (0.6 while out of focus, from `inactiveContentOpacity`). Qt multiplies
  opacity down the tree, so every element keeps its ratio to the others: 0.85 → 0.51, 0.55 → 0.33, 0.20 → 0.12,
  and the hierarchy built from the opacity tokens survives. Never scale individual opacities by hand.
- **Outside the layer:** the material (`LiquidGlass`, `StyleFade`) and anything that is only a hidden capture source.
- **Decorative motion stops** (gate it on `colors.showMotion`, and stop its timer, not just hide it): second
  hands, the moving tick of the digital clocks, scrolling titles (they elide instead). **Hover highlights switch
  off** (cards, buttons, the music slider's growth), so interactive elements rest in their idle state.
- **Information keeps updating**: the time, a countdown and its ring, a progress bar, weather.
- Not in panels (there is no desktop behind the widget).
- The settings preview shows it on the Style tab with an **Out of focus** switch. Turned on, the skeleton of a
  small widget fades in on the glass, with a sheen sweeping across it as the decorative motion, then the focus
  goes: it dims, the sheen stops, and Switch automatically turns it to Glass. Turned off, the focus comes back
  first and then the skeleton fades away. The other tabs show plain Glass whatever the style settings, with no
  switch and no skeleton.

## Glass material

The glass follows **macOS 27**: a thick slab with a rounded bevel, not a flat sheet.

- **Rim, from the outside in:** a dark outline (darkest on the sides), a bright specular line on
  the top and bottom edges, then the bevel's shade and a faint inner highlight. The dark / light /
  dark stack is what reads as depth, so don't draw your own borders or strokes on top of it.
- **Light:** fixed, from straight above. Hovering leans it at most 15° toward the cursor. Nothing
  else about the material moves.
- **Dark and light glass** balance the rim automatically from the tint colour (light glass gets a
  weaker outline and a stronger highlight). Don't pass per-appearance rim values from widgets.
- **Presets** (Appearance → Glass → Material Presets), in this order: macOS, Clear, Regular, Classic,
  Tinted, Frosted, Custom. The order is deliberate, not alphabetical: macOS first, as the closest match
  to Apple. It is the default: every `main.xml` holds its values. Regular, the default before it, is
  Clear's glass with a blur on top (more in Music, none in the glass-text clock). Any other combination shows as Custom.
  A new glass setting must be added to the presets.
- **Classic** (Appearance → Glass → Material Presets) is close to the look before macOS 27: an edge
  that mirrors the middle of the glass, and a highlight that follows the cursor. It is a preset of
  the same material, not a second one.
- The edge's thickness, highlight style and highlight width are the user's to change
  (Appearance → Edge). Design for the defaults.
- **Closest to macOS 27:** the macOS preset (tint 10 %, refraction 130 %, index 2.05, colour fringing
  55 %, vibrancy 35 %, blur 6 px; the rest as Regular) is the nearest match to the macOS 27 widgets,
  tuned by eye. It is the first preset and the default. Use it when comparing against
  Apple's screenshots.

## Color tokens

`1-common/components/MacOSColors.qml` is the **single source of truth** for every color and
opacity. Widgets create one instance and read from it:

```qml
MacOSColors {
    id: colors
    styleMode: plasmoid.configuration.styleMode
    appearance: plasmoid.configuration.appearance
}
```

Rules:
- **Never hardcode a color** in widget code, and never branch on `colors.isGlass` /
  `colors.isLight` / `colors.glassIsLight` inline to pick one. If you need a color that doesn't
  exist, add a semantic token to `MacOSColors.qml` and resolve the mode logic there.
- Name tokens by role (`cardBackground`, `countdownText`), not by value (`white50`).

### Mode axes
- `styleMode`: 0 = Glass (translucent shader), 1 = Solid (opaque).
- `appearance`: 0 = Dark, 1 = Light, 2 = Follow system.
- `isGlass` / `isSolid`: derived booleans.
- `isLight`: light **solid** mode only. It is always false in glass mode.
- `glassIsLight`: light **glass** mode (Glass + Light, or Glass + Follow system on a light
  scheme). Kept as a separate axis so older `isGlass ? a : b` code keeps its dark-glass look.
  Only tokens read it.
- `effectiveLight`: whether content should be dark (light mode in either style).

### Core palette (solid mode, adapts light/dark)
- `background`, `surface`, `surfaceAlt`: fill colors.
- `labelPrimary` / `labelSecondary` / `labelTertiary` / `labelQuaternary`: text hierarchy.
- `separator`: divider lines.
- `solidBackground`, `solidBackgroundBottom`, `solidForeground`: opaque widget background / foreground. Solid
  dark is a top-to-bottom gradient sampled from macOS, `#1E1F1F` to `#0D0D0C` (the pick at the middle of
  the sides, `#151616`, is what the linear blend gives). Light is flat white, so the bottom is
  transparent. `opaqueDarkTop` / `opaqueDarkBottom` are the same fill for cards that stay dark in light mode.
- `accent` (`#0a84ff`), `accentRed`: system accents.

### Glass-aware tokens (use these in widgets)
- `foreground`: main content color. White on dark glass, near-black on light glass, and
  `solidForeground` in solid.
- `glassTint`, `glassTintAlpha`, `glassFallbackOpacity`: passed straight to `LiquidGlass`.
- `inactive`, `contentOpacity`, `showMotion`, `inactiveContentOpacity`: the focus state above. A widget uses
  `DimLayer` and `showMotion`, and doesn't read `inactive` itself.
- `todayAccent`: white on dark glass, red otherwise (calendar today badge).
- `dateWeekday`: the date widget's weekday. `todayAccent`, except solid dark, where Apple's red is a
  muted `#EB534E`.
- `punchOutText`: `true` in glass. Badge text is cut out with destination-out compositing
  instead of drawn.
- `musicSecondary`: secondary text in the music widget.
- `weather*` tokens: weather widget gradients, separators, range bar and icon set. `weatherHalo` is a lighter
  variant of the night sky glowing up from the bottom centre of a solid background (alpha = strength);
  `LiquidGlass.solidHalo` draws it.
- `photoSaturation`, `photoOpacity`: photo rendering in the photos widget. Full color and
  opaque in solid; monochrome (-1) at 0.75 opacity in glass, so the glass shows through.
- `photos*` tokens: the photos widget empty state (black card, app tile colors, monochrome
  flower in glass, placeholder text opacity). `photosHint*` is the "Click again to open" hint
  over the blurred photo: light on a darkened image in every style, since it sits on the photo.

### Card tokens
- `cardBackground`: white on dark modes, black on light modes (light solid or light glass).
- `cardBackgroundOpacity`: resting opacity (0.10 dark, 0.08 light).
- `cardHoverOpacity`: hovered (0.17 dark, 0.14 light).
- `cardPressOpacity`: pressed (0.22 dark, 0.20 light).
- `eventCardTintOpacity`: the wash behind an event card, in the event's own colour (0.16 dark, 0.12 light).
- `eventCardHoverOpacity` / `eventCardPressOpacity`: the same wash hovered and pressed (0.23 / 0.30 dark, 0.18 / 0.24 light).

### Event tokens (Events and Up Next widgets)
- `eventInk(c)`: an event's bar and text. The calendar's own colour in solid (darkened on white, lightened
  on black, so it reads), the foreground in glass, where Apple's widgets are monochrome.
- `eventWash(c)` with `eventRowOpacity` / `eventRowHoverOpacity` (a list row) or `eventBlockOpacity`
  (a block on the hour timeline): the fill behind an event.
- `eventIcon(c)` / `eventIconGlyph`: the round icon of an all-day event, and what is drawn on it.
- `eventStripeOpacity`: the diagonal stripes of an invitation not answered yet.
- `hourLineOpacity`: the timeline's hour lines, on `foreground`.

### Action tokens (timer and similar buttons)
- `countdownText`: white on dark glass, orange `#FF8B00` otherwise.
- `actionGreen` / `actionOrange`: icon colors for solid-mode buttons.
- `actionGreenBg` / `actionOrangeBg`: button background (solid fill in glass, tinted in solid).
- `buttonIcon`: neutral/cancel button icon color.
- `cancelButtonBg`: neutral/cancel button background.

## Typography

Like colors, type comes from tokens. **Never write `font.pixelSize` or `font.weight` for widget
text**: pick a role.

### Fonts

- Use the bundled fonts in `1-common/fonts/`, symlinked into each package's `contents/fonts/`
  (only the files that package uses):
  - **SF Pro Display** (Regular / Medium / Bold): UI text, through `MacOSType`. Light and Thin are
    only for large numerals such as the timer's digits.
  - **SF Pro Rounded**: analog and city clock faces, through `ClockType`.
  - **SF Pro Clock** (`sf_pro_clock.ttf`, condensed, variable): digital time readouts, through
    `1-common/components/CondensedNumber.qml`. Use tabular figures (`tnum`) for a live time, so its
    size doesn't change as the digits do.
  - **iOS lock-screen faces** (`ios_*`): glass-text clock only, except `ios_default_sbold_soft.otf` (SF Pro Soft,
    rounded corners), which the date widget's day number uses too, through `MacOSType.dayNumber`.
- Load every weight a widget draws (`FontLoader` for the Medium and Bold files too): Qt picks the
  face from the family name and `font.weight`, and without the file a user who lacks SF Pro gets
  Regular or a faked bold.
- Don't add a new font unless the macOS original uses something none of these cover. If you do,
  add it to `1-common/fonts/` and check its license first (see the README's third-party assets
  section).
- Size text from the widget's size (usually `height`, or `min(width, height)` for square faces),
  never as fixed pixel sizes, so the widget scales with resizing.

### Text tokens (`MacOSType.qml`)

One instance per text size; `base` is the body size in px (the widget's own, from its height),
`compact` is the small square layout. Each role is a ready `font` value:

```qml
MacOSType { id: type; family: sfRegular.name; base: full.labelSize }
Text { font: type.title }
Text { font: type.body; opacity: type.tertiary }
```

| Role | × base | Weight | Use |
|---|---|---|---|
| `hero` | 3.1 (compact 4.0) | Regular | the one big figure: a temperature |
| `title` | 1.25 (compact 1.44) | Medium | the widget's own name: a city |
| `headline` | 1.15 | Medium | a heading over a line of detail |
| `section` | 1.12, tracked | Regular | a list's section header |
| `stat` | 1.1 | Medium | a small figure that carries weight: high / low |
| `body` | 1.0 | Regular | running text, dates, forecast, event titles |
| `label` | 1.0 | Medium | day names, the weather's condition and H / L |
| `strong` | 1.0 | Bold | the track title over lyrics, an empty-state note |
| `caption` | 0.9 | Regular | detail beside body text: an event's time |
| `micro` | 0.8 | Regular | marks beside a figure, small time labels |
| `overline` | 1.0, tracked | Regular | month name over a grid |
| `dateHeader` | 1.0 | Semibold (variable SF Pro, `wght` 600) | the date widget's weekday and month |
| `dayNumber` | 3.75, tight | SF Pro Soft | the date widget's day number |
| `eventTitle` / `eventTime` / `eventMore` | 1.0, tracked | Bold / Medium / Medium | event widgets (`base` = 10 pt of Apple's 164 pt tile): a title, its times, "3 more events" |
| `eventDay` | 1.0, tracked | Semibold (variable SF Pro, `eventDayAxes`) | event widgets: the day over its events, the timeline's hours |
| `eventDate` | 3.4 | Regular | Up Next's day number |
| `mediaTitle` / `mediaArtist` | 1.37 / 1.0 | Bold / Medium | now playing |

- Hierarchy is weight plus opacity on the same foreground, not extra sizes: `emphasis` 0.85,
  `secondary` 0.70, `tertiary` 0.55, `quaternary` 0.45 (weekends, empty states).
- `type.regular` / `medium` / `bold` are the raw weights, for components that take a weight and size
  separately (the timer's picker).
- Only the hero and the title are larger than the body. If a widget needs another size, it is
  probably a role that is missing here; add it rather than writing a number.
- A widget with more than one text size makes more than one instance (calendar: grid and events;
  weather: small, big and wide layouts).

### Clock tokens (`ClockType.qml`)

- **Dial clocks** (SF Pro Rounded Medium): `numeral` (0.17 of the face radius), `numeralLarge` (0.238),
  `annotation` (0.16, the city code and offset inside the dial), `cityName` / `cityDetail` (0.13 and
  0.9 × that of a grid cell's face).
- **Digital clocks**: `timeWeight` / `timeWidth` / `timeHeight` and `annotationWeight` / `annotationWidth` /
  `annotationCap`, the numbers fitted to Apple's widgets. Variable axes can't go through `Qt.font`, so they
  are handed to `font.variableAxes` with a `Binding`.
- Opacities are colour tokens: `clockNumeralOpacity`, `clockHandOpacity`, `clockAnnotationOpacity`.
- Not tokenised, on purpose: the compact panel label (sized from the panel's height), `TodayBadge`'s canvas
  text (a canvas takes a font string), the timer's Thin digits and picker (sized from the drum they sit on), the music lyrics (sized by the user's setting), and the glass-text
  clock (the user picks the font).

## Layout and sizing

- Default aspect ratio is **1:1**. A **wide** layout kicks in at `width >= height * 2`: the
  original square content stays on the right, and a side panel fills the left. Follow the
  wide-mode pattern in [AGENTS.md](AGENTS.md#wide-mode-side-panel-layout).
- Derive spacing from `height`. Wide-panel constants used across the repo:
  - margin `height * 0.09`
  - card font `height * 0.052`
  - card spacing `height * 0.025`
- Cards: height ≈ `fontSize * 2.8`, radius ≈ `height * 0.25`. Event/category cards get a 3 px
  left pill (`radius: 1.5`); preset cards don't.
- Event cards (calendar) are taller (`fontSize * 3.3`, to stack a start and end time) and take their
  colour from the event: pill, title (Medium, wrapping to two lines) and times (Regular, with a small AM/PM) all in that colour,
  on a wash of the same colour made transparent (`eventCardTintOpacity`), so it reads the same over
  glass and solid.
  Clicking one opens a details sheet in place of the list (title, date, time range and the event's
  description); a tap anywhere on it closes it.
- Glass defaults (every `main.xml`, the **macOS** preset): corner radius 36, roundness
  3.0, tint 10 %, edge thickness 29, refraction 130 %, index 2.05, colour fringing 55 %, edge
  highlight 65 %, edge depth 50 %, vibrancy 35 %, blur radius 6. Keep these unless the macOS
  original clearly differs.
- In panels, use a compact representation and cap the popup corner radius at 20. See
  [AGENTS.md](AGENTS.md#compact-panel-representation).
- Never let a resize or a content change (e.g. `9:59` → `10:00`) make the widget jump. Pre-measure
  the widest content with `TextMetrics` and reserve that space.

## Motion

- Motion should feel like macOS: short and eased, never bouncy or linear.
- Common durations: **150–180 ms** for hover and press, **280 ms** for layout and content
  transitions, around **500 ms** for larger state changes.
- The Glass / Solid switch (`StyleFade`) is a linear **150 ms** cross-fade by default. Users can
  change it or turn it off under Appearance → Style → Switch automatically → Advanced (`styleFadeMs`, 0 = off).
- Easing: `Easing.OutQuart` / `OutCubic` for things entering or settling, `InOutQuad` for
  back-and-forth transitions.
- Animate opacity, scale and position, not colors baked into the glass shader. Don't run
  per-frame timers for decoration. A desktop widget sits still for days; see the timer and power
  conventions in [AGENTS.md](AGENTS.md#timer--power-conventions).

## Interaction states

- Hover and press feedback use the card opacity tokens, not new colors.
- Hit targets are at least about 24 px even when the visual is smaller.
- Empty states are centered, short (e.g. "No upcoming events"), and around 45 % opacity.

## Visual review criteria

What a visual change is reviewed against. The pull request template links here.

- [ ] Matches a macOS / iOS reference (attach it to the PR).
- [ ] Looks right in Glass Dark, Glass Light, Solid Dark, Solid Light, and the fallback.
- [ ] Every color comes from a `MacOSColors` token, and none is hardcoded.
- [ ] Every font comes from a `MacOSType` / `ClockType` role: no raw `font.pixelSize` or `font.weight`.
- [ ] Text and spacing scale from the widget size, and resizing doesn't jump.
- [ ] Wide (2:1) and panel layouts work, if the widget supports them.
- [ ] Idle CPU/GPU is flat: no always-on animation or polling.
- [ ] Content is inside a `DimLayer`, decorative motion and hovers follow `colors.showMotion`, and it looks right while a window has focus (use the preview's window button).

## Contributing

Adding a widget, opening a pull request or suggesting an idea: see [CONTRIBUTING.md](CONTRIBUTING.md).
Only widgets with a macOS or iOS counterpart are accepted, and a new widget starts as a request issue.
