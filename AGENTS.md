This file provides guidance to Agents when working with code in this repository.

## What this repo is

macOS-Tahoe / iOS-style widgets for KDE Plasma 6. Each widget lives under `packages/<name>/` as a standalone KDE Plasma Applet, but all widgets share a common liquid-glass rendering pipeline from `1-common/`.

Requires Plasma 6.x and Qt 6.x. Shader rebuilds need `qsb` from `qt6-base-dev-tools`; scripts use `jq`, `zip`, `kpackagetool6`, `plasmoidviewer`.

## Repo layout & sharing model

- `1-common/components/` — canonical `LiquidGlass.qml`, `BackdropBlur.qml`, `MacOSColors.qml`, and `shaders/` directory. **Every package symlinks these in from its own `contents/ui/components/`** (relative paths like `../../../../../1-common/components/LiquidGlass.qml`). Don't copy — always symlink.
- `1-common/fonts/` — shared font files; packages symlink the individual `.ttf`/`.otf` files they need into `contents/fonts/`.
- `packages/<name>/contents/` — the actual plasmoid. Real files here: `main.qml`, `config/`, `widget/` (package-specific QML components), `metadata.json`, `icon.png`. Shared stuff (components, fonts, shaders) is symlinked in.
- `2-packaged/` — `.plasmoid` ZIP outputs (symlinks dereferenced during packaging).

The symlink pattern matters: when you edit `1-common/components/LiquidGlass.qml` or `1-common/components/shaders/liquidglass.frag`, every installed package sees the change after its next reload. Do NOT create per-package copies of these files. Packages symlink the whole `shaders/` directory, so `./build-shaders.sh` updates all of them at once.

## Common commands

```bash
./install.sh <name>          # install/update one widget (restarts plasmashell)
./install.sh --all           # install all widgets in packages/
./package.sh <name>          # build 2-packaged/<name>-<version>.plasmoid (symlinks dereferenced)
./package.sh --all
./build-shaders.sh           # recompile 1-common/components/shaders/*.frag -> *.qsb
./test.reload.sh <name>      # open the package in plasmoidviewer (dev iteration; skip plasmashell restart)
```

Notes:
- `install.sh` runs `killall plasmashell && kstart plasmashell` on success; if you're making rapid QML-only changes, `test.reload.sh` is faster.
- `plasmoidviewer` does NOT expose a real containment, so `LiquidGlass`'s wallpaper path fails and the fallback translucent rect is rendered. For end-to-end testing of the glass, install and view on the actual desktop.
- `build-shaders.sh` prefers `qsb6` → `/usr/lib/qt6/bin/qsb` → `qsb`, working around a broken Qt5 `qtchooser` symlink at `/usr/bin/qsb` on some systems.

## LiquidGlass architecture (the key component)

`1-common/components/LiquidGlass.qml` + `BackdropBlur.qml` + `shaders/liquidglass.frag` form the backdrop used by every widget. Read all three before touching any of them. The look targets macOS 27; the visual rules are in [`DESIGN.md`](DESIGN.md#glass-material).

Pipeline:
1. `ShaderEffectSource { id: wallpaperTex; sourceItem: glass.wallpaperItem }` captures the Plasma wallpaper behind the widget. `wallpaperItem` is discovered by walking `Plasmoid.containment.wallpaperGraphicsObject` via `findRenderableSource()` (follows Loaders and nested children).
2. `BackdropBlur` (shared with `TextGlass.qml`) crops the widget's region and blurs it.
3. `ShaderEffect { fragmentShader: "shaders/liquidglass.frag.qsb" }` refracts the blurred backdrop through the edge bevel, applies vibrancy and tint, lights the rim and cuts the squircle silhouette.
4. Fallback `Rectangle` renders a flat tinted rounded rect when `wallpaperItem` is null (panels, plasmoidviewer). `glass.active` toggles between the two.

Important nuances:
- **`realtimeRefraction: false` by default.** `wallpaperTex.live` binds to this, so static wallpapers only re-capture on actual geometry change. Turn the config on only for animated/video wallpapers.
- **The blur chain is gated, not continuously live.** The crop + blur pyramid is a chain of `ShaderEffectSource`s feeding one another; if every link is `live` the scene graph never reaches a resting state (each link dirties the next) and Plasma re-blurs the wallpaper at full framerate forever. Instead every link binds `BackdropBlur.live`, which the owner sets true only in realtime mode or during a short `_dirtyBurst`. Anything that can change a pixel calls `markDirty()` (`invalidateBackdrop()` in `TextGlass`); `settleTimer` (250ms) ends the burst. **When you add a property that affects the blur output, add a `markDirty()` call for it** — otherwise the change renders late or not at all. Uniforms of the final glass shader don't need it.
- **Some changes to the wallpaper have no geometry signal.** A color-scheme switch (`Kirigami.Theme.onColorsChanged`) and wake from suspend (`ResumeWatcher.qml`, which re-attaches the capture's `sourceItem`) need their own recapture. `LiquidGlass.qml` and `TextGlass.qml` each own a capture, so **handle both files**.
- **`updateGeometry()` polls `mapToItem` at 500ms at rest, 16ms during a burst.** A widget's position can change with no signal to bind to (ancestor moves, containment relayout), so it has to be polled — but only a drag changes it, and a move detected by the poll calls `markDirty()`, which raises the poll to frame rate for the length of the burst.
- **One material, two highlight styles.** `highlightStyle` picks the edge lighting inside `liquidglass.frag`: 0 = light from above (`applyRim()`, the macOS 27 look), 1 = a highlight that follows the cursor (`cornerSpec()` + `edgeSpec()`, the look before that). Refraction, corners and blur are shared. `rimDepth` only applies to style 0. The old look is the "Classic" preset (style 1, strong refraction, no vibrancy). `TextGlass` still swaps the whole shader for style 1 (`liquidglasstext_classic.frag`).
- **`backdropSource`** makes `LiquidGlass` / `TextGlass` refract a given item instead of the desktop wallpaper. Only the settings preview uses it.
- **The settings preview is 1:1 with the desktop.** Each glass creates a `GlassPreviewSync`, which writes the glass's size, its position on the wallpaper and the wallpaper's size to the `glassPreviewState` config entry (not a user setting), and saves a snapshot of the rendered wallpaper to the cache when the settings dialog opens (`Plasmoid.userConfiguring`). `GlassPreview.qml` draws glass, centred on that spot of that image and unscaled, with the same inputs the widget passes. The glass is a standard size rather than the widget's own: Square 160 × 160 or Rectangle 352 × 160, switchable inside the preview on every widget (`GlassAppearancePage.previewShapes`; which one shows first comes from the widget's folder name via `_widgetName()`, since `Plasmoid.pluginName` isn't reliable in the settings window; not saved). **Anything a widget passes to its glass must be passed by the preview too**, or the two stop matching.
- **Shader uniforms** mirror QML properties 1:1 via the `ShaderEffect { property real ...; }` block. Adding a uniform means: add the QML property on `glass`, add it on `glassShader`, add it to the shader's `uniform buf { }`, rebuild shaders.

Blur specifics (`BackdropBlur.qml`):
- Both algorithms aim for the same Gaussian **sigma = 0.7 × blur radius**.
- The crop is **padded** with real wallpaper (up to 64px, in 16px steps) so the border isn't blurred from repeated edge texels. Sample the result through `uvOffset` / `uvScale`; don't assume the texture covers just the widget.
- **Dual Kawase** `halfpixel` is half a texel of the texture being **read**, in both directions. Radius picks the pyramid depth, and a per-depth tap `offset` makes it continuous. The `_kawase` table was measured on a black/white step edge; re-measure it if the Kawase shaders change.
- **Quality** downsamples to 1/2^L so the separable Gaussian (`gauss.frag`, sigma ≤ 4 texels) can cover it, and subtracts the blur the resampling adds.
- `blur_h.frag` / `blur_v.frag` are **not** the backdrop blur: `TextGlass` uses them to build the glyph distance ramp.

Shader specifics (`liquidglass.frag`):
- `sceneSDFAndNormal()` returns `vec3(d, nx, ny)` for the squircle silhouette. Fast paths for interior / straight edges skip `pow()`; only corner-wedge fragments pay the p-norm. `d` is normalized by the analytic gradient magnitude to stay unit-gradient at the 45° corner apex (otherwise AA feather and the edge band visibly widen at corners).
- **Bevel:** across `refractThickness` the surface tilt is `bevelSteep × (1-t)²` (`bevelTilt()`), so it meets the flat face with no crease and stays finite at the silhouette. `bevelShift()` runs `refract()` on that normal; R/G/B use different indices.
- **No diagonal seams at the corners.** Refraction (`bendPx()`) does not use one direction that turns through the corner; any such field splits, or leaves a leaf or ring, on the diagonal. Tight corners are a pane with a bevel per side: left/right bend only x, top/bottom only y, and where they meet both apply. Only when the corner radius exceeds both the bevel and the longest shift (`cornerFollow()`) does the bend follow the outline, so a round widget is a round lens; following it any earlier folds the backdrop over the corner's centre. `bevelGeometry()` is for the bevel's *shading* (`applyRim`) only: every equal-depth line is one corner curve moved inward, at least as wide as the bevel and at least exponent 4. When changing any of this, check corner radius 0, 20 and fully round with blur 0 on a sharp checkerboard; blur hides the seams.
- **The specular line is a 0.5px hairline** (1.0–1.5px inside the edge) at the default `highlightWidth`, drawn as per-pixel coverage using the screen pixel size from `fwidth`: one device pixel at 200%, one half-lit pixel at 100%. Don't widen the default, or the inner glow behind it: it reads as a thick white border. Wider user settings fade inward for that reason.
- **Rim (`applyRim`)** uses two normals: the true contour normal for the 1px strokes, the continuous bevel normal for the wide layers. Any wide term must be exactly zero on the flat face, or the normal's flip along the diagonals shows as an X across the widget.
- **Light** is fixed from above and leans up to 15° with `mousePos.x`, scaled by `mouseFade` (180ms Behavior). Dark vs light rim balance comes from the tint's luminance.
- The `shared glass material` block is duplicated in `liquidglasstext.frag` (qsb has no `#include`). **Keep the copies identical.** In the text shader the rim strokes take their depth from the sharp glyph raster (`contourDepth()`), because the glyph SDF's distances are only approximate.

## Per-widget QML conventions

Widgets follow a consistent shape — look at `packages/calendar/contents/ui/main.qml` or `packages/clock-square/contents/ui/main.qml` as templates:

- `PlasmoidItem { Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground; preferredRepresentation: fullRepresentation }` — the glass IS the background.
- `MacOSColors { id: colors; styleMode: plasmoid.configuration.styleMode; appearance: plasmoid.configuration.appearance }` — semantic color/opacity tokens. Use `colors.foreground`, `colors.cardBackground`, etc.; never hardcode colors or branch on `colors.isGlass` / `colors.isLight` inline.
- `MacOSType { id: type; family: sfRegular.name; base: full.labelSize }` — typography tokens (`type.title`, `type.body`, `type.strong`, … and the opacities `type.secondary`, `type.tertiary`). **Never write `font.pixelSize` / `font.weight` for widget text**; use a role (`font: type.body`), and add a role in `1-common/components/MacOSType.qml` (and `DESIGN.md`) if one is missing. Clock faces use `ClockType`. Components that draw text take a `font` property (`titleFont`, `bodyFont`, …), not family and size. Load every weight used (`sf_pro_display_medium.otf` / `_bold.otf`) or users without SF Pro get a fake one. Exceptions are listed in `DESIGN.md`.
- Standard glass property bindings in every main.qml (cornerRadius, roundnessX10/10, refractThickness, refractIORx100/100, refractScale, tintAlphaPct/100, chromaStrengthPct/100, specStrengthPct/100, rimDepthPct/100, vibrancyPct/100, highlightStyle, highlightWidthPct/100, realtimeRefraction). Config stores fractional values scaled by 100 (or 10 for roundness) because kcfg entries are Int.
- Plasmoid config lives in `contents/config/main.xml` (kcfg) + `contents/config/config.qml` (ConfigModel) + `contents/ui/config/*.qml` pages (`cfg_*` alias properties). They must agree entry-by-entry.
- **Glass presets** live in `GlassAppearancePage.qml` (`_presets`). They aren't stored in config: the combo shows whichever preset the current values match, and macOS is the default, so its values are also in every `main.xml` (change both together). Regular has its own values, with `regularOverrides` for Music and the glass-text clock.
- **Appearance page is shared.** `1-common/config/GlassAppearancePage.qml` is a tabbed `KCMUtils.SimpleKCM` (Style / Glass / Edge / Blur & performance) holding every glass control; `SliderField.qml` is its slider+value control, and `GlassPreview.qml` the live preview above every tab (the real pipeline at the widget's size and place on a snapshot of its wallpaper, or a pattern when there is none, following the fields before Apply; `previewText` switches it to glass glyphs through `GlassPreviewText.qml`, which only the glass-text clock symlinks). All three are symlinked into every package's `contents/ui/config/`, next to a thin `ConfigAppearance.qml`: `1-common/config/ConfigAppearance.qml` (standard), `ConfigAppearanceAnalog.qml` (adds `opaqueBackground`), or the glass-text clock's own file. Variants add controls via `styleExtras`, hide shape/tint via `showShape`/`showTint` (and automatic Glass/Solid switching via `showAutoStyle`), and extend copy/paste via `serializeExtras`/`deserializeExtras`. Don't copy the page into a package; add a hook instead.
- Config pages must scroll and use KDE margins: use `KCMUtils.SimpleKCM` (or `AbstractKCM` + your own `ScrollView`) as the root, never a bare `ColumnLayout`/`FormLayout`, or content past the window height is clipped. For tabs, put a `QQC2.TabBar` in `header` with `headerPaddingEnabled: false`; keep every tab's controls instantiated (toggle `visible`) so all `cfg_*` aliases are saved by one Apply.
- Widget-specific QML components go under `contents/ui/widget/` (e.g. calendar's `TodayBadge.qml`, clock-square's `TickRing.qml` and `DigitalTime.qml`).

## Translatable strings

**Every user-visible string must go through `i18n()`** (or `i18nc` / `i18np`), in config pages, widgets, context menus, dialogs, tooltips, placeholders and empty states. Never hardcode English text, and never build a sentence by concatenating fragments:

```qml
text: i18n("Lyrics come from %1.", name)             // placeholders, not "…" + name
text: i18nc("percentage", "%1%", value)              // i18nc: a short context for translators
text: i18np("%1 day", "%1 days", n)                  // plurals
```

- Strings are extracted per package by `./translate/merge.sh` (it scans `packages/<name>/contents/**/*.qml`, including the symlinked shared files, so a string in `1-common/` ends up in every widget's template). **Run it after adding or changing any `i18n()` string**, then commit `translate/`. It keeps existing `.po` translations and only adds the new strings untranslated, so there is nothing to translate by hand. See `translate/TRANSLATE.md`.
- Changing the wording of an existing string makes translators lose it (the old translation becomes an obsolete `#~` entry). Prefer adding a new string over a small edit, and don't reword for taste.
- `i18n()` only exists in QML, not in `.pragma library` `.js` files (`links.js`, `styleCodec.js`). Translate in the QML caller and pass the text in.
- Links inside translated text use placeholders for the URL (`i18n("… <a href=\"%1\">LRCLIB</a> …", url)`) so translators can't break them. The widget names in `metadata.json` are not translated.
- Values shown to users (units, "Off", percentages) are strings too: wrap them, including those returned from a `format:` function.
- `console.log` messages are for developers and are not translated.

## Design guidelines & color tokens

**Read [`DESIGN.md`](DESIGN.md) before any visual or UI work** (new widgets, layout, colors, fonts, motion). It holds the design target, the style-mode matrix, typography, sizing constants, motion timings, the pre-PR visual checklist, and the full `MacOSColors` token reference.

Summary of the rules most often broken (the canonical, full versions are in `DESIGN.md`; if the two disagree, fix this summary):
- `1-common/components/MacOSColors.qml` is the single source of truth for all colors and opacities. **Never hardcode a color or branch on `colors.isGlass` / `colors.isLight` / `colors.glassIsLight` in widget code**; add a semantic token there instead, and document it in `DESIGN.md`.
- `isLight` is light *solid* mode only (always false in glass). Light *glass* is the separate `glassIsLight` axis.
- Every widget must work in Glass Dark, Glass Light, Solid Dark, Solid Light, and the fallback rect.

## New widget contributions: policy (tell the user)

This repo is a curated set of **macOS-style** widgets (the human-readable version of this policy is [`CONTRIBUTING.md`](CONTRIBUTING.md); keep the two consistent). If a user asks you to create a new widget **and they intend to contribute it to this repo** (or it's unclear), tell them this before writing code:

- **Unrelated widgets cannot be merged** into this project.
- A new widget must start as a **[New widget request](.github/ISSUE_TEMPLATE/new-widget-request.md) issue**, with a macOS/iOS design reference, how it follows `DESIGN.md`, and the reasoning for why it belongs in this repo. Code comes after the request is accepted.
- If the widget is **unrelated to macOS or looks completely different from it**, suggest they build it as a **separate, standalone widget**, using the liquid-glass shader (`LiquidGlass.qml` + `shaders/`) if they want, under GPL v3 with attribution.

You can still help them build the widget. This note is about what can be merged, not about refusing the work. Changes to existing widgets (fixes, options, translations) don't need a request issue.

If the user **only wants to suggest a widget** (not build it, e.g. a non-developer), don't send them through the design requirements above. Point them to the New widget request issue: a macOS/iOS reference (a screenshot or link is enough) and why it would be useful are all they need. Offer to help word the issue if they want.

## Context menu actions

Right-click entries come from `Plasmoid.contextualActions`. Every `main.qml` instantiates the shared `WidgetActions { id: commonActions }` (`1-common/components/WidgetActions.qml`, symlinked like `LiquidGlass.qml`) and sets `Plasmoid.contextualActions: [widgetSpecificActions].concat(commonActions.list)`. The shared list holds Glass Style toggle, Apply Copied Style and Buy Me a Coffee. "Apply Copied Style" parses the clipboard JSON written by the Appearance page's Copy button via `styleCodec.js`; when you add a style key to `GlassAppearancePage` (or a variant's `serializeExtras`), add its short key there too. Widget-specific actions are `PlasmaCore.Action`s declared in that widget's `main.qml` (weather Refresh, calendar Open/New Event/Manage Calendars, timer and music controls, clock Adjust Date and Time).

**Opening links on Wayland:** "Buy Me a Coffee" in the menu opens a small confirmation window first and only opens the browser from a click inside it. `Qt.openUrlExternally()` asks the compositor for an activation token asynchronously (from the focused window) before launching, and a context menu leaves no focused window. The dialog also must **stay open for a moment after the click** (`closeAfterLaunch`, 2.5 s): closing it immediately cancels the pending token request, and the launch silently never happens while `openUrlExternally` still returns `true`. Links from a config page (`ConfigAbout.qml`) open directly, since the settings window is already focused. All URLs live in `links.js`.

## Focus state (dim when a window is focused)

`dimInactive` (a Bool entry in every `main.xml`, default true, passed as `MacOSColors { dimInactive: ... }`) is independent of `autoStyle`: it dims content and stops decorative motion while a window has focus. It works over Glass or Solid.

- Draw everything that sits on the material inside `DimLayer { styleColors: colors }` (symlinked like the other components), after `LiquidGlass` and `StyleFade`. Its opacity is `colors.contentOpacity`, so every element keeps its ratio to the others; **never scale opacities by hand**. Properties and functions other code reads as `full.xxx` must stay on `full`, outside the layer.
- Gate decorative motion on `colors.showMotion` and stop its timer rather than only hiding it (see `clock-digital`'s `secondTimer` and `TickRing.animated`, the analog clocks' `showSeconds`). Hover highlights use `hoverEnabled: showMotion` (see `EventCard.hoverActive`). Information (time, countdown, progress) keeps running.
- `MacOSColors._watchFocus` only runs the window-list model while `autoStyle` or `dimInactive` is on. `focusOverride` is for the settings preview, which fakes the focus with its Out of focus switch (Style tab only); a widget never sets it.
- `GlassAppearancePage` has the checkbox (`showDim` hook) and `di` in the copy/paste style and `styleCodec.js`. `GlassPreview` imports `DimLayer` and `StyleFade` from the package's `components/`, so every package with an Appearance page needs those symlinks.

## Timer / power conventions

- Do **not** gate plasmoid Timers on `Qt.application.state === Qt.ApplicationActive`. Desktop plasmoids are not a "focused app" — this condition flips to inactive whenever focus moves to another window, freezing the timer. Gate on `visible` if you want to sleep when hidden, or leave `running: true` for always-on clocks/tickers.
- For midnight rollovers etc., prefer scheduling a single-shot Timer at the next boundary over a polling Timer (see `calendar/contents/ui/main.qml`'s `midnightTimer` + `scheduleNextMidnight()`).
- Ticks around a widget's edge (the digital clocks' `TickRing.qml`, the analog clocks' `HourDial.qml`) are placed by the shared `1-common/components/perimeterTicks.js`, symlinked into each package's `components/`. Change the layout there, not in a widget, so every clock with edge ticks stays the same.
- Heavy per-frame work in Canvas `onPaint` should precompute geometry on property changes (see `clock-square/contents/ui/widget/TickRing.qml`'s `_rebuild()` cache of tick endpoints).

## Working with metadata / adding a new widget

If the widget is meant to be contributed here, see the [contribution policy](#new-widget-contributions-policy-tell-the-user) above first, and follow `DESIGN.md`.

1. Copy `packages/calendar/` as a template, rename, edit `metadata.json` (`KPlugin.Id`, `Name`, `Description`, `Version`).
2. Symlink `LiquidGlass.qml`, `BackdropBlur.qml`, `ResumeWatcher.qml`, `GlassPreviewSync.qml`, `MacOSColors.qml`, `MacOSType.qml` (`ClockType.qml` for a clock), and the `shaders` directory from `1-common/components/` into `contents/ui/components/` (use relative paths — check an existing package for exact depth).
3. Symlink fonts from `1-common/fonts/` into `contents/fonts/` for each font you actually use.
4. Mirror `contents/config/main.xml` and `contents/config/config.qml` from an existing package; symlink `ConfigAppearance.qml`, `GlassAppearancePage.qml`, `SliderField.qml` and `GlassPreview.qml` from `1-common/config/` into `contents/ui/config/`; drop the entries you don't need (e.g. `firstDayOfWeek` is calendar-only).
5. `./install.sh <name>` to register with `kpackagetool6`.

## Compact panel representation

The timer widget has a compact representation for use in Plasma panels. The pattern can be applied to other widgets:

- Set `preferredRepresentation` conditionally: compact in panels, full on desktop:
  ```qml
  preferredRepresentation: (Plasmoid.formFactor === PlasmaCore.Types.Horizontal ||
                            Plasmoid.formFactor === PlasmaCore.Types.Vertical)
                           ? compactRepresentation : fullRepresentation
  ```
- The `compactRepresentation` uses panel-responsive layout `states` (horizontalPanel / verticalPanel / desktop) and a `MouseArea` that toggles `root.expanded`.
- For panel popup context, cap `cornerRadius` to avoid an overly circular popup: `Math.min(plasmoid.configuration.cornerRadius, 20)` when `formFactor` is Horizontal or Vertical.
- Canvas-based indicators inside compact views must bind local mirror properties (e.g. `property real _p: ...`) and call `requestPaint()` in their `onXxxChanged` handlers — Canvas does not auto-repaint on bound property changes.
- Use `TextMetrics` to pre-measure the widest possible label text and pin `width` to that value, so switching label content never causes the compact widget to resize.

## Wide-mode side panel layout

Both the calendar and timer widgets support a side-panel layout when stretched wider than 2:1. The pattern to follow when adding this to a widget:

**Trigger condition:**
```qml
readonly property bool isWide: full.width >= full.height * 2
readonly property real wideGap: Math.round(full.height * 0.04)
```

**Structure:** `LiquidGlass` stays `anchors.fill: parent` (single backdrop for the full widget). The content area splits into two sibling Items:

```
Item { id: leftPanel;  anchors { ...; right: rightPanel.left; rightMargin: wideGap } }
Item { id: rightPanel; width: isWide ? full.height : full.width; anchors.right: parent.right }
```

- `rightPanel` is always the original square content, sized `height × height` in wide mode.
- `leftPanel` is `visible: isWide` and fills the remaining horizontal space.
- Existing content items are reparented into `rightPanel` via `parent: rightPanel` — their internal anchors (`top/left/right/bottom: parent.*`) continue to work unchanged.
- `leftPanel` should have `clip: true` to prevent content overflow.

**Card component pattern (`widget/XxxCard.qml`):**
- Thin cards with compact padding. Height ≈ `fontSize * 2.8` (calendar event cards: `3.3`, see DESIGN.md), radius ≈ `height * 0.25`.
- Background: use `colors.cardBackground` (color) + `colors.cardBackgroundOpacity` (real) — automatically resolves to white-on-dark or black-on-light. Pass these as properties; never branch on `isGlass`/`isLight` inside a card component.
- Hover/press opacity: use `colors.cardHoverOpacity` and `colors.cardPressOpacity` tokens.
- Left vertical pill tag (3 px wide, `radius: 1.5`, height = card inner height, colored per entry) for event/category cards. Preset cards omit the pill.
- Font size derived from `full.height`, not width, to stay consistent with the right panel.
- Scrollable lists use `ListView` with `clip: true` and `interactive: true` (default). A `Column + Repeater` is only appropriate for very short fixed lists.

**Left panel sizing constants (scale from `full.height`):**
- `_margin`: `Math.round(full.height * 0.09)` — outer padding matching the right panel's grid margins
- `_cardSize`: `Math.round(full.height * 0.052)` — font size for card text
- `_cardSpacing`: `Math.round(full.height * 0.025)` — gap between cards

**Reference implementations:**
- `packages/calendar/contents/ui/main.qml` + `packages/calendar/contents/ui/widget/EventCard.qml`
- `packages/timer/contents/ui/main.qml` + `packages/timer/contents/ui/widget/PresetCard.qml`

## Calendar event integration

The calendar widget reads live events from KDE's calendar system and groups them into temporal sections in the wide-mode left panel. Events are **never shown in narrow mode** — the left panel is hidden when `width < height * 2`.

### System requirements

- **`plasma-workspace`** — provides `org.kde.plasma.workspace.calendar 2.0` (always present on Plasma 6). The QML module lives at `/usr/lib/x86_64-linux-gnu/qt6/qml/org/kde/plasma/workspace/calendar/`.
- **`kpim6-kdepim-addons`** (optional) — provides the `pimevents` calendar plugin at `/usr/lib/x86_64-linux-gnu/qt6/plugins/plasmacalendarplugins/pimevents.so`. Without it, Akonadi/PIM events are silently skipped and the widget shows "No upcoming events". Install with `sudo apt install kpim6-kdepim-addons`.
- **`kdepim-runtime`** — the Akonadi server that syncs with Nextcloud, Google Calendar, Outlook, etc. via CalDAV/CardDAV. `kpim6-kdepim-addons` depends on it.
- **Holiday and astronomical event plugins** (`holidaysevents.so`, `astronomicalevents.so`) ship with `plasma-workspace` and require no extra packages.
- Calendar sources (CalDAV accounts, local calendars) are configured system-wide in **Merkuro Calendar** or **KOrganizer** — the widget reads whatever Akonadi has already synced.

### Architecture

**Import:** `import org.kde.plasma.workspace.calendar 2.0 as PlasmaCalendar`

**Key types** (from `calendarplugin.qmltypes`):
- `PlasmaCalendar.EventPluginsManager` — loads/unloads calendar plugins. Set `enabledPlugins` to a `QStringList` of plugin IDs. Known IDs: `pimevents`, `holidaysevents`, `astronomicalevents`.
- `PlasmaCalendar.Calendar` — a non-visual backend for a single calendar month. Properties: `days` (7), `weeks` (6), `firstDayOfWeek`, `today`. Methods: `goToYearAndMonth(year, month)` where `month` is **1-based**. The `daysModel` property is a `DaysModel`.
- `DaysModel` (not directly creatable) — call `daysModel.setPluginsManager(manager)` once on `Component.onCompleted`. Then `daysModel.eventsForDate(date)` returns a `QVariantList` of `EventDataDecorator` objects. The `agendaUpdated(date)` signal fires when event data for a date changes.
- `EventDataDecorator` properties: `title` (string), `startDateTime` (QDateTime), `endDateTime` (QDateTime), `isAllDay` (bool), `isMinor` (bool), `eventColor` (string, may be empty), `description` (string), `eventType` (string).

**Month boundary:** A single `Calendar` backend only holds data for one displayed month. The calendar widget uses **two backends** (current and next month). The list reaches at most the end of the current month, plus the rest of this week if the week runs into the next month:

```qml
PlasmaCalendar.Calendar { id: calendarBackend; ... Component.onCompleted: daysModel.setPluginsManager(eventPluginsManager) }
PlasmaCalendar.Calendar { id: nextMonthBackend; ... Component.onCompleted: { daysModel.setPluginsManager(eventPluginsManager); goToYearAndMonth(...) } }
```

Call `goToYearAndMonth(year, 1basedMonth)` — note month is 1-based, opposite of JS `Date.getMonth()`.

**Event collection:** `_doRebuildEventsModel()` iterates dates from today through the end of the chosen range, calls `daysModel.eventsForDate(date)` on the backend whose displayed month matches the date, deduplicates multi-day events by `title + startDateTime.getTime()`, sorts all-day events before timed events, and groups results into three buckets: today, this week (after today), upcoming (beyond this week).

**Debounce:** Multiple `agendaUpdated` signals fire in rapid succession when plugins load. Use an 80ms debounce Timer to coalesce them before calling `_doRebuildEventsModel()`.

**Section header + card mixed ListView:** The `eventsModel` ListModel holds both section headers (`isHeader: true`) and event entries (`isHeader: false`) interleaved. Use a `Loader` delegate that switches `sourceComponent` based on `model.isHeader`. Pass data to the loaded item via `onLoaded { item.prop = model.value }` rather than `required property` (which doesn't cross the Loader boundary from a delegate context).

### Config entries

Three files must stay in sync (see `contents/config/main.xml`, `contents/ui/config/ConfigCalendar.qml`):

| Entry | Type | Default | Meaning |
|---|---|---|---|
| `eventLookaheadDays` | Int | `2` | How far the list reaches: `0` this week, `1` 2 weeks, `2` the current month (the old 7 / 14 / 30 / 60 days at the same indexes; anything else is the month) |
| `enabledCalendarPlugins` | StringList | `pimevents,holidaysevents` | Plugin IDs to load |
| `useAkonadiHelper` | Bool | `false` | Run the optional details helper (see below) |

`enabledCalendarPlugins` is a `StringList` kcfg type but QML stores/reads it as a JS array via `plasmoid.configuration.enabledCalendarPlugins`. In `ConfigCalendar.qml` it's bridged with a `cfg_` string property and helper functions that split/join on commas.

### Events and Up Next widgets

`packages/events` and `packages/up-next` only show events, so they share `1-common/components/EventSource.qml`: `days` / `upcoming` (events per day, with colour, times, call link and whether the invitation is unanswered) and `now`, moved by a single-shot timer at the next event boundary (or each minute with `minuteTicks`). The calendar keeps its own loading code, tied to the month it shows; a fix to the plugin handling or `_matchDetails()` belongs in both. `eventFormat.js` writes the times ("4:30 – 4:45PM", or 24 h by locale). Their settings page is `1-common/config/ConfigEventSources.qml`, and `ConfigPimEvents.qml` is shared with the calendar. Each face (`widget/EventsFace.qml`, `widget/UpNextFace.qml`) takes the source as a property, so it can be rendered with fixed data. Clicking an event opens `EventDetails` in place of the content; clicking "2 all-day events" on the timeline lists them first (`EventPicker.qml`). In Events, a row's call line opens the call.

"Unanswered" (the striped rows) and the location come from the details helper below; without it a row has only what the description holds.

### Optional details helper (participants, location, account)

`EventDataDecorator` has no attendees, organizer, location, conference link or account, and no id to look them up by. Merkuro/KOrganizer keep the whole event, as iCalendar text, in Akonadi's database, so `1-common/helpers/akonadi_events.py` (Python 3 stdlib only, symlinked into `contents/helpers/`) reads it from there:

- **Off by default** (`useAkonadiHelper`, General tab, under "Extra event details", where a warning says it reads more than KDE shares with widgets and a privacy notice links to this script on GitHub via `links.js`'s `akonadiHelper`; keep both accurate when the script changes). Nothing runs and nothing changes when it is off. Needs `python3` and Akonadi's **SQLite** backend (`Driver=QSQLITE` in `~/.config/akonadi/akonadiserverrc`, the default now); with MySQL it reports `unsupported-backend`, and the sheet says so.
- **Read only.** The database is opened `mode=ro`; nothing is written, cached or sent. Resource account names come from `~/.config/akonadi_<resource>rc` (`Account=`, the Google address) or the agent's name.
- **Run:** `python3 akonadi_events.py --from <ms> --to <ms>` prints one JSON object (`{ok, events}` or `{ok: false, error}`, always exit 0). The widget starts it through the same `executable` DataSource engine as the launcher actions, from the rebuild debounce, and rebuilds the model when it answers.
- **Matching:** the plugin's occurrences and the helper's events share no id, so `_matchDetails()` matches by title plus the same start, or for a repeating event the same time of day. A repeating event comes back once, not expanded.
- **Video-call link:** KDE's Google resource keeps the Meet link in `X-KDE-LIBKGAPI-EventHangoutLink`, not the description (so without the helper no Join button appears for those). The helper also reads `CONFERENCE`, `X-GOOGLE-CONFERENCE` and the Microsoft meeting properties.
- Holidays and astronomical events are not in Akonadi, so they never get details.
- To read more fields, extend `to_record()` in the script and the `detailsJson` row field in `main.qml`; keep the script free of non-stdlib imports.

### Event colors

`EventDataDecorator.eventColor` is populated from `Akonadi::CollectionColorAttribute` — the per-collection color the user sets in Merkuro or KOrganizer. When it is empty (collection has no color, or event comes from a plugin that doesn't set colors), `_pillColorFor(ev)` falls back to a color keyed on `ev.eventType`:

| `eventType` string | Meaning | Fallback color |
|---|---|---|
| `"Event"` | Calendar event (VEVENT) | `#4B9EFF` blue |
| `"Todo"` | Task / to-do (VTODO) | `#FF9500` orange |
| `"Journal"` | Journal entry (VJOURNAL) | `#34C759` green |
| `"Holiday"` | Public holiday (holidaysevents plugin) | `#FF6B6B` red |

If `eventType` is unrecognised, `colors.accent` (#0a84ff) is used. Collection colors always win over type fallbacks.

### Display rules

- **"Events today"** — `startDate == today`. `timeLabel` = `Qt.formatDateTime(ev.startDateTime, "h:mm AP")` or `"All day"`.
- **"This week"** — after today, before start of next week. `timeLabel` = `Qt.formatDateTime(d, "ddd d")` (e.g. "Wed 7").
- **"Upcoming"** — beyond this week, within the chosen range, and never past the end of the current month. `timeLabel` = `Qt.formatDateTime(d, "MMM d")` (e.g. "May 15").
- **Empty state** — when `eventsModel.count === 0`, show `"No upcoming events"` centered in `leftPanel` at 45% opacity.
- Section headers that are not the first item get extra `topPadding` to visually separate groups.
- **Clicking an event card** opens a details sheet over the left panel, the shared `1-common/components/EventDetails.qml` (also used by Events and Up Next; `showEvent(event)` takes an `EventSource`-shaped event, which the calendar's `showEvent(index)` builds from the model row): title, date, time range and `description`. The list fades out while it is open and a tap anywhere closes it. The calendar API gives no event id, so a click cannot open that event in Merkuro or KOrganizer.
- **Event kinds and meetings** come from the shared `1-common/components/eventInfo.js` (a `.pragma library`, symlinked into `components/` and imported as `EventInfo`), so any widget that shows events classifies them the same way: `findMeeting(description)` finds a Zoom / Google Meet / Teams / Webex / Jitsi / GoTo / Whereby / FaceTime link, `kind(ev)` returns `meeting`, `birthday`, `anniversary`, `holiday`, `task`, `journal` or `event`, and `linkify(text)` turns a description into escaped rich text with clickable http(s) links. The library returns ids only; the calendar translates the labels ("Meeting on %1", "Birthday", …). To support another service or kind, add it there, not in a widget. The sheet shows the kind under the title and a "Join" button for a meeting.

### Plugin config pages (collection picker)

The `pimevents` plugin stores which Akonadi collections to monitor in `~/.config/plasmashellrc` under `[PIMEventsPlugin] calendars=<comma-separated collection IDs>`. Without this config, the plugin monitors nothing and returns zero events.

`config.qml` uses the same dynamic `Instantiator` pattern as the Plasma digital clock: it iterates `EventPluginsManager.model`, reads each plugin's `configUi` role, and appends a `ConfigCategory` sidebar entry for each enabled plugin (Holidays, Astronomical events, …). These are Plasma's own pages, so they stay separate sidebar entries; don't try to embed them.

Our own Akonadi collection picker (`ConfigPimEvents.qml`) is **not** a sidebar entry: it's the "Events" tab of `ConfigCalendar.qml`, loaded through a `Loader` so a missing `kpim6-kdepim-addons` only breaks that tab (a placeholder explains what to install). `ConfigCalendar.saveConfig()` and `configurationChanged` are forwarded to/from the loaded page, because the dialog only talks to the top-level page.

**Sidebar order:** `ConfigModel` can only append, and the plugin entries arrive asynchronously after the model completes. "More & Support" is therefore a non-child `ConfigCategory` appended once by a short debounce timer restarted on each plugin `objectAdded`. Never remove and re-append categories while the dialog is building; it leaves the page stack empty.

Reference implementation: `KDE/plasma-workspace/applets/digital-clock/config.qml` — the `Instantiator` with `delegate: ConfigCategory` pattern.

## Plan files

Ongoing design decisions for in-progress work may live in `~/.claude/plans/` outside the repo. When resuming work, check there before making architectural assumptions.
