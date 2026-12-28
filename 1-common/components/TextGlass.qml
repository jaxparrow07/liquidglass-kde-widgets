import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid

// Text-shaped liquid-glass background.
//
// Like LiquidGlass.qml, but the glass silhouette is the alpha shape of an
// arbitrary `maskSource` item (typically rendered glyphs) instead of a
// squircle. Edge refraction, chromatic dispersion, and the lit rim run
// along every contour of the masked shape, so each stroke reads as a real
// glass body sitting on the wallpaper.
//
// SDF pipeline (always live):
//   maskSource -> maskTex (antialiased coverage)
//     -> blur_h -> blur_v   (Gaussian, radius ≈ refractThickness)
//     -> glyph_sdf          (coverage ramp -> signed distance + edge normal)
//   wallpaperTex -> BackdropBlur   (shared with LiquidGlass)
//   glassShader(liquidglasstext): samples backdrop displaced by the glyph SDF
//
// A Gaussian coverage ramp (rather than an exact JFA distance field) keeps the
// chain free of ping-pong ordering hazards and naturally softens glyph edges.
// The ramp's 0.5 isocontour tracks the glyph silhouette; its slope across the
// blur radius gives both the signed distance and the surface normal.
//
// Falls back to a flat tinted glyph fill when the wallpaper containment is
// unavailable (panels, plasmoidviewer) or when solidMode is set.
Item {
    id: glass

    // The item whose ALPHA defines the glass shape. Rendered off-screen
    // (white-on-transparent) by the caller; we capture it into maskTex.
    property Item maskSource: null

    // Glass effect — mirrors LiquidGlass.qml's public API (no radius/roundness;
    // the shape comes from maskSource).
    property real refractThickness: 22
    property real refractIOR: 1.5
    property real refractScale: 100
    property color tint: "#ffffff"
    property real tintAlpha: 0.10
    property real chromaStrength: 0.20

    property real blurRadius: 6
    property int blurAlgorithm: 0

    property bool specEnabled: true
    property real specStrength: 0.75
    property real rimDepth: 0.60
    property real vibrancy: 0.40
    property real bevelSteep: 0.92

    property bool realtimeRefraction: false

    property real fallbackOpacity: 0.55

    property bool solidMode: false
    property color solidColor: "#1A1B1E"

    // px span packed into the SDF texture's distance channel. Must comfortably
    // exceed refractThickness so the edge band is fully represented.
    readonly property real _sdfRange: 64.0

    // Gaussian radius used to turn the glyph coverage into a distance ramp.
    // Wide enough to cover the refraction band plus a soft AA shoulder, but
    // kept modest so it doesn't overfill thin strokes (which destabilises the
    // coverage gradient -> normal on tight inner curves).
    readonly property real _sdfBlurPx: Math.max(5.0, glass.refractThickness * 0.8)

    // Rendering: 0 = Modern, 1 = Classic (the look before macOS 27). Only
    // the final shader changes; the blur is the same.
    property int highlightStyle: 0

    // Refract this item instead of the desktop wallpaper. The settings preview
    // uses it; widgets leave it null.
    property Item backdropSource: null

    // Reports this glass's geometry and a wallpaper snapshot to the settings
    // preview, so it can draw the glass exactly as here.
    GlassPreviewSync { glass: glass }

    readonly property var wallpaperItem: {
        if (backdropSource) return backdropSource
        const c = Plasmoid.containment
        if (!c) return null
        const w = c.wallpaperGraphicsObject
        if (!w) return null
        return findRenderableSource(w)
    }

    readonly property bool active: wallpaperItem !== null
                                   && wallpaperItem.width > 0
                                   && wallpaperItem.height > 0

    function isLoader(n) {
        return n && n.sourceComponent !== undefined && n.item !== undefined
    }
    function findRenderableSource(node) {
        if (!node) return null
        if (isLoader(node)) return findRenderableSource(node.item)
        if (node.width > 0 && node.height > 0) return node
        if (node.children && node.children.length > 0) {
            for (var i = 0; i < node.children.length; i++) {
                const inner = findRenderableSource(node.children[i])
                if (inner) return inner
            }
        }
        return null
    }

    property real _offX: 0
    Timer {
        id: wallpaperSettledTimer
        interval: 1600
        repeat: false
        onTriggered: glass.invalidateBackdrop()
    }

    // The blur chain settles one link per frame, so a stale backdrop is
    // flushed by letting it run live for a short burst, not by one
    // scheduleUpdate() per link.
    property bool _dirtyBurst: false
    Timer {
        id: settleTimer
        interval: 250
        onTriggered: glass._dirtyBurst = false
    }

    function invalidateBackdrop() {
        if (glass.solidMode || !glass.active) return
        wallpaperTex.scheduleUpdate()
        _dirtyBurst = true
        settleTimer.restart()
    }

    property real _offY: 0
    function updateGeometry() {
        if (!wallpaperItem) return
        const p = glass.mapToItem(wallpaperItem, 0, 0)
        let moved = false
        if (p.x !== _offX) { _offX = p.x; moved = true }
        if (p.y !== _offY) { _offY = p.y; moved = true }
        if (moved) {
            invalidateBackdrop()
            if (!realtimeRefraction) { movementBurst.active = true; movementBurst.restart() }
        }
    }

    Timer {
        id: movementBurst
        interval: 450
        repeat: false
        property bool active: false
        onTriggered: active = false
    }
    Timer {
        interval: glass.realtimeRefraction ? 16 : 250
        repeat: true
        running: !glass.solidMode && glass.active
                 && glass.visible && glass.width > 0 && glass.height > 0
        onTriggered: glass.updateGeometry()
    }
    Timer {
        id: movementTimer
        interval: 16
        repeat: true
        running: movementBurst.active && !glass.realtimeRefraction && glass.visible
        onTriggered: glass.updateGeometry()
    }
    Component.onCompleted: updateGeometry()

    readonly property real _widgetW: Math.max(1, glass.width)
    readonly property real _widgetH: Math.max(1, glass.height)
    readonly property vector2d _texel: Qt.vector2d(1.0 / _widgetW, 1.0 / _widgetH)
    readonly property vector2d _sizePx: Qt.vector2d(_widgetW, _widgetH)

    // =====================================================================
    //  Glyph mask capture + Gaussian distance ramp  (always live)
    // =====================================================================

    ShaderEffectSource {
        id: maskSrc
        anchors.fill: parent
        opacity: 0
        sourceItem: glass.maskSource
        live: true
        hideSource: false
        recursive: false
        smooth: true
        textureSize: Qt.size(Math.round(glass._widgetW), Math.round(glass._widgetH))
    }

    // Separable Gaussian on the mask coverage. radiusPx ≈ refractThickness so
    // the ramp spans the full refraction band.
    ShaderEffect {
        id: maskBlurH
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/blur_h.frag.qsb")
        property variant source: maskSrc
        property real radiusPx: glass._sdfBlurPx
        property vector2d sourceSizePx: glass._sizePx
    }
    ShaderEffectSource {
        id: maskBlurHTex; anchors.fill: parent; opacity: 0
        sourceItem: maskBlurH; live: true; hideSource: true; smooth: true
        textureSize: Qt.size(Math.round(glass._widgetW), Math.round(glass._widgetH))
    }
    ShaderEffect {
        id: maskBlurV
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/blur_v.frag.qsb")
        property variant source: maskBlurHTex
        property real radiusPx: glass._sdfBlurPx
        property vector2d sourceSizePx: glass._sizePx
    }
    ShaderEffectSource {
        id: maskBlurTex; anchors.fill: parent; opacity: 0
        sourceItem: maskBlurV; live: true; hideSource: true; smooth: true
        textureSize: Qt.size(Math.round(glass._widgetW), Math.round(glass._widgetH))
    }

    // Resolve the blurred coverage ramp into signed distance + edge normal.
    ShaderEffect {
        id: sdfPass
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/glyph_sdf.frag.qsb")
        property variant src: maskBlurTex
        property size size: Qt.size(glass._widgetW, glass._widgetH)
        property vector2d texel: glass._texel
        property real sdfRange: glass._sdfRange
        property real fastSDF: 1.0
        // px-per-coverage-unit: the Gaussian spreads the 0/1 step across
        // ~_sdfBlurPx, so a coverage delta of 0.5 ≈ _sdfBlurPx in distance.
        property real rampScale: glass._sdfBlurPx * 2.0
        // Sample the normal gradient over a few px (≈ half the ramp width) so
        // it reads the true slope, not 1-texel noise.
        property real gradStepPx: Math.max(2.0, glass._sdfBlurPx * 0.5)
    }
    ShaderEffectSource {
        id: sdfTexSrc
        anchors.fill: parent; opacity: 0
        sourceItem: sdfPass
        live: true; hideSource: true; smooth: true
        textureSize: Qt.size(Math.round(glass._widgetW), Math.round(glass._widgetH))
    }

    // =====================================================================
    //  Wallpaper capture + Dual Kawase blur (identical to LiquidGlass.qml)
    // =====================================================================

    ShaderEffectSource {
        id: wallpaperTex
        anchors.fill: parent
        opacity: 0
        sourceItem: glass.solidMode || glass._detachSource ? null : glass.wallpaperItem
        live: !glass.solidMode && glass.realtimeRefraction
        hideSource: false
        recursive: false
        smooth: true
        mipmap: true
        textureMirroring: ShaderEffectSource.MirrorVertically

        onSourceItemChanged: { scheduleUpdate(); glass.invalidateBackdrop(); wallpaperSettledTimer.restart() }
        Connections {
            target: glass
            function onWidthChanged()  { glass.invalidateBackdrop() }
            function onHeightChanged() { glass.invalidateBackdrop() }
            function onRealtimeRefractionChanged() { glass.invalidateBackdrop() }
            function onBlurRadiusChanged() { glass.invalidateBackdrop() }
            function onBlurAlgorithmChanged() { glass.invalidateBackdrop() }
            function onRefractThicknessChanged() { glass.invalidateBackdrop() }
            function onRefractIORChanged() { glass.invalidateBackdrop() }
            function onRefractScaleChanged() { glass.invalidateBackdrop() }
            function onSolidModeChanged() { glass.invalidateBackdrop() }
            function onSpecStrengthChanged() { glass.invalidateBackdrop() }
            function onVisibleChanged() { if (glass.visible) glass.invalidateBackdrop() }
        }
    }

    Connections {
        target: glass.wallpaperItem
        ignoreUnknownSignals: true
        function onAccentColorChanged() { glass.invalidateBackdrop(); wallpaperSettledTimer.restart() }
    }

    // A theme or color-scheme switch can change the wallpaper without any
    // geometry signal (same as LiquidGlass.qml).
    Kirigami.Theme.onColorsChanged: {
        invalidateBackdrop()
        wallpaperSettledTimer.restart()
    }

    // After suspend/resume the static capture can come back empty. As in
    // LiquidGlass.qml, detach the source on the first frame rendered after
    // wake-up and re-attach it on the next.
    property bool _resumePending: false
    property bool _detachSource: false
    Loader {
        id: resumeWatcher
        source: "ResumeWatcher.qml"
    }
    Connections {
        target: resumeWatcher.item
        function onResumed() {
            if (!glass.solidMode && !glass.realtimeRefraction)
                glass._resumePending = true
        }
    }
    Connections {
        target: glass._resumePending ? glass.Window.window : null
        function onFrameSwapped() {
            if (glass._detachSource) {
                glass._detachSource = false
                glass._resumePending = false
                glass.invalidateBackdrop()
            } else {
                glass._detachSource = true
            }
        }
    }

    readonly property bool _blurActive: !glass.solidMode && glass.blurRadius > 0 && glass.active

    readonly property vector2d _uvOff: glass.active
        ? Qt.vector2d(glass._offX / glass.wallpaperItem.width,
                      glass._offY / glass.wallpaperItem.height)
        : Qt.vector2d(0, 0)
    readonly property vector2d _uvSc: glass.active
        ? Qt.vector2d(glass.width  / glass.wallpaperItem.width,
                      glass.height / glass.wallpaperItem.height)
        : Qt.vector2d(1, 1)

    BackdropBlur {
        id: backdropBlur
        anchors.fill: parent
        source: wallpaperTex
        wallpaperSize: glass.active
            ? Qt.size(glass.wallpaperItem.width, glass.wallpaperItem.height)
            : Qt.size(1, 1)
        position: Qt.point(glass._offX, glass._offY)
        radius: glass.blurRadius
        algorithm: glass.blurAlgorithm
        realtime: glass.realtimeRefraction
        running: glass._blurActive
        live: glass._blurActive && (glass.realtimeRefraction || glass._dirtyBurst)
    }

    // =====================================================================
    //  Final glass shader (text-shaped)
    // =====================================================================

    // True when glass mode is requested but no wallpaper is available to
    // refract (plasmoidviewer, panels) — render a translucent glyph fill.
    readonly property bool _fallback: !glass.solidMode && !glass.active

    ShaderEffect {
        id: glassShader
        anchors.fill: parent
        visible: true
        fragmentShader: glass.highlightStyle === 1
            ? Qt.resolvedUrl("shaders/liquidglasstext_classic.frag.qsb")
            : Qt.resolvedUrl("shaders/liquidglasstext.frag.qsb")

        property variant backdrop: glass._blurActive ? backdropBlur.texture : wallpaperTex
        property variant sdfTex: sdfTexSrc
        property variant maskTex: maskSrc
        property size size: Qt.size(glass._widgetW, glass._widgetH)
        property real refractThickness: glass.solidMode ? 0.0 : glass.refractThickness
        property real refractIOR: glass.refractIOR
        property real refractScale: glass.solidMode ? 0.0 : glass.refractScale
        property real chromaStrength: glass.solidMode ? 0.0 : glass.chromaStrength
        property real sdfRange: glass._sdfRange
        property real solidMode: glass.solidMode ? 1.0 : 0.0
        property real fallbackMode: glass._fallback ? 1.0 : 0.0
        property real fallbackOpacity: glass.fallbackOpacity
        property vector4d tint: glass.solidMode
            ? Qt.vector4d(glass.solidColor.r, glass.solidColor.g, glass.solidColor.b, 1.0)
            : Qt.vector4d(glass.tint.r, glass.tint.g, glass.tint.b, glass.tintAlpha)
        property real specStrength: glass.specEnabled ? glass.specStrength : 0.0
        property real rimDepth: glass.rimDepth
        property real vibrancy: glass.solidMode ? 0.0 : glass.vibrancy
        property real bevelSteep: glass.bevelSteep

        property vector2d uvOffset: glass._blurActive
            ? backdropBlur.uvOffset : glass._uvOff
        property vector2d uvScale: glass._blurActive
            ? backdropBlur.uvScale : glass._uvSc
    }
}
