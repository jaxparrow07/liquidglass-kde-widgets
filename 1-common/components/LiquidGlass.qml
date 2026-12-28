import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid

// Reusable frosted/liquid-glass background.
// Place inside a PlasmoidItem, anchors.fill: parent.
//
// Pipeline:
//   wallpaperTex -> BackdropBlur (padded crop + Dual Kawase or Gaussian)
//     -> glassShader (bevel refraction + vibrancy + tint + rim)
//
// BackdropBlur.qml is shared with TextGlass.qml. When blurRadius <= 0 it is
// inert and the glass shader samples wallpaperTex directly.
//
// Falls back to a flat translucent rounded rect when wallpaperGraphicsObject
// is null or zero-size (panels, plasmoidviewer).
Item {
    id: glass

    // Shape
    property real radius: 100
    // Superellipse exponent: 2 = plain rounded rect, 5.5 ≈ iOS squircle
    property real roundness: 7.5

    // Glass effect — refraction through a bevel along the edge.
    // refractThickness is the bevel's width in pixels. refractIOR is the
    // glass index of refraction (1.0 = none, 1.5 ≈ real glass, higher
    // exaggerates). refractScale sets how deep the glass is relative to the
    // bevel width (100 = 1.5x), and so how far the edge pulls the backdrop.
    property real refractThickness: 24
    property real refractIOR: 1.5
    property real refractScale: 100
    property color tint: "#ffffff"
    property real tintAlpha: 0.10
    property real chromaStrength: 0.20

    // Blur spread in widget pixels; 0 = disabled.
    property real blurRadius: 6
    // 0 = Dual Kawase (fast), 1 = Gaussian (smoother, heavier).
    property int blurAlgorithm: 0

    // The macOS 27 edge. specStrength drives the highlights, rimDepth the dark
    // outline and bevel shade. Light vs dark balance follows the tint.
    property bool specEnabled: true
    property real specStrength: 0.75
    property real rimDepth: 0.60
    // Saturation boost and contrast compression applied to the backdrop.
    property real vibrancy: 0.40
    // Sine of the bevel's tilt at the very edge. Closer to 1 bends light harder
    // but compresses the outermost pixels more. Not exposed in settings.
    property real bevelSteep: 0.92
    // 0 = lit from above (macOS 27), 1 = a highlight that follows the cursor
    // (the look before that). rimDepth only applies to the first.
    property int highlightStyle: 0
    // 1 = the style's normal width.
    property real highlightWidth: 1

    // When false, the wallpaper remains statically captured except for
    // geometry changes and Plasma wallpaper transitions. Turn on for
    // animated / video wallpapers that need continuous updates.
    property bool realtimeRefraction: false

    property real fallbackOpacity: 0.55

    // Solid mode: skip wallpaper capture and refraction; render an opaque
    // squircle filled with `solidColor`. The squircle silhouette + corner
    // specular still render via the same shader (tint forced opaque), so
    // the macOS material feel is preserved.
    property bool solidMode: false
    property color solidColor: "#1A1B1E"
    property color solidColorBottom: "transparent"
    // A glow from the bottom centre on a solid fill: its colour, with the
    // alpha as its strength. Transparent = none.
    property color solidHalo: "transparent"

    property vector4d overlayDarken: Qt.vector4d(0, 0, 0, 0)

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
    // Pick the topmost sized item. ShaderEffectSource captures the whole
    // subtree, so descending into children is only needed when the outer
    // wrapper has no size yet (e.g. a Loader still resolving). Drilling
    // past a sized parent caused us to land on hidden iChannel Images
    // inside shader-wallpaper plugins (online.knowmad.shaderwallpaper).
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
    property real _offY: 0
    function updateGeometry() {
        if (!wallpaperItem) return
        const p = glass.mapToItem(wallpaperItem, 0, 0)
        let moved = false
        if (p.x !== _offX) { _offX = p.x; moved = true }
        if (p.y !== _offY) { _offY = p.y; moved = true }
        // If realtime is off, force a one-shot backdrop recapture so the
        // sampled wallpaper stays aligned after the widget moves.
        if (moved && !realtimeRefraction) wallpaperTex.scheduleUpdate()
        if (moved) markDirty()
    }

    // --- Redraw gating -------------------------------------------------
    //
    // The blur pyramid below is a chain of ShaderEffectSources feeding one
    // another. Leaving every link `live` means the scene graph never reaches
    // a resting state: each link dirties the next, so plasmashell re-blurs
    // the wallpaper at full framerate for as long as the widget exists, even
    // though a static wallpaper produces byte-identical output every frame.
    //
    // So the chain only runs in bursts. Anything that can change a pixel
    // calls markDirty(), which lets the chain render freely for a short
    // while and then parks it. The burst is deliberately several frames
    // long rather than a single scheduleUpdate() per link: the links settle
    // one stage per frame, and a burst lets the whole pyramid flush through
    // without having to hand-order the updates.
    property bool _dirtyBurst: false
    function markDirty() {
        _dirtyBurst = true
        settleTimer.restart()
    }
    Timer {
        id: settleTimer
        interval: 250
        onTriggered: glass._dirtyBurst = false
    }

    // Synchronise static wallpaper captures with events that can make the
    // cached wallpaper stale: Plasma slideshow transitions and restoration
    // of a widget that was temporarily hidden. During a slideshow transition,
    // temporarily enable live capture so the existing blur chain follows the
    // animated wallpaper, then return to a static capture once the new image
    // is fully opaque.
    property bool _wallpaperTransition: false
    property var _wallpaperStackView: null
    property var _wallpaperCurrentItem: null
    // Optional owner whose visibility lifecycle should trigger a fresh
    // wallpaper capture when the glass becomes visible again.
    property Item visibilitySource: null

    function findWallpaperStackView() {
        if (!wallpaperItem || !wallpaperItem.children)
            return null

        for (let i = 0; i < wallpaperItem.children.length; i++) {
            const child = wallpaperItem.children[i]
            if (child
                    && child.currentItem !== undefined
                    && child.busy !== undefined)
                return child
        }

        return null
    }

    function updateWallpaperStackView() {
        _wallpaperStackView = findWallpaperStackView()
        _wallpaperCurrentItem = _wallpaperStackView
                ? _wallpaperStackView.currentItem
                : null
    }

    function refreshWallpaperCapture() {
        if (!solidMode && !realtimeRefraction && active) {
            wallpaperTex.scheduleUpdate()
            markDirty()
        }
    }

    Connections {
        target: glass._wallpaperStackView

        function onCurrentItemChanged() {
            glass._wallpaperCurrentItem =
                    glass._wallpaperStackView.currentItem

            if (glass.solidMode
                    || glass.realtimeRefraction
                    || !glass.active)
                return

            glass._wallpaperTransition = true

            // Ensure the transition begins from a fresh capture, then let
            // live capture follow Plasma's animated wallpaper item.
            wallpaperTex.scheduleUpdate()
            glass.markDirty()

            // Some wallpaper implementations may replace the current item
            // without animating its opacity.
            if (glass._wallpaperCurrentItem
                    && glass._wallpaperCurrentItem.opacity >= 1.0) {
                glass._wallpaperTransition = false
                glass.refreshWallpaperCapture()
            }
        }
    }

    Connections {
        target: glass._wallpaperCurrentItem

        function onOpacityChanged() {
            if (!glass._wallpaperTransition)
                return

            if (glass._wallpaperCurrentItem.opacity >= 1.0) {
                glass._wallpaperTransition = false
                glass.refreshWallpaperCapture()
            } else {
                // Keep the existing blur chain live for the duration of
                // Plasma's fade. markDirty() extends the existing burst
                // without changing the blur pipeline itself.
                glass.markDirty()
            }
        }
    }

    Connections {
        target: glass.visibilitySource

        function onVisibleChanged() {
            if (glass.visibilitySource && glass.visibilitySource.visible)
                glass.refreshWallpaperCapture()
        }
    }

    // After suspend/resume the static capture can come back empty (black
    // glass). The desktop isn't drawn under the lock screen, so wait for
    // the first frame rendered after wake-up, then re-attach the capture
    // source (what a Solid -> Glass switch does, which is known to fix it).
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
        // Detach on one rendered frame and re-attach on the next, so the
        // scene graph really drops and rebuilds the capture.
        function onFrameSwapped() {
            if (glass._detachSource) {
                glass._detachSource = false
                glass._resumePending = false
                glass.markDirty()
            } else {
                glass._detachSource = true
            }
        }
    }

    // A global theme / color-scheme switch can change what is behind the
    // widget (e.g. a light/dark wallpaper pair) without any geometry or
    // StackView signal, so the static capture stays stale until the widget
    // moves (entering edit mode, for example, happens to do that). Recapture when the
    // system colors change. Event-driven only: no polling, so idle cost stays flat.
    Kirigami.Theme.onColorsChanged: {
        refreshWallpaperCapture()
    }
    // End of wallpaper synchronisation

    readonly property bool _chainLive: glass._blurActive
                                       && (glass.realtimeRefraction || glass._dirtyBurst)

    // Re-blur whenever the inputs to the blur actually change.
    onWidthChanged: markDirty()
    onHeightChanged: markDirty()
    onBlurRadiusChanged: markDirty()
    onBlurAlgorithmChanged: markDirty()
    onSolidModeChanged: markDirty()
    onWallpaperItemChanged: {
        markDirty()
        updateWallpaperStackView()
    }
    onRealtimeRefractionChanged: {
        markDirty()
        if (!realtimeRefraction)
            refreshWallpaperCapture()
    }
    // _blurActive has no bindable handler name (the leading underscore makes
    // one ambiguous), so burst on its three inputs instead.
    onActiveChanged: markDirty()

    // --- Mouse tracking: the light leans toward the cursor ---
    // _mouseU/_mouseV are in widget-local UV (0..1). (-1,-1) means no hover.
    property real _mouseU: -1
    property real _mouseV: -1
    property real _mouseFade: 0

    Behavior on _mouseFade {
        NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: glass.specEnabled
        acceptedButtons: Qt.NoButton   // never consume clicks
        propagateComposedEvents: true

        onPositionChanged: (mouse) => {
            glass._mouseU = mouse.x / Math.max(1, glass.width)
            glass._mouseV = mouse.y / Math.max(1, glass.height)
            glass._mouseFade = 1
        }
        onEntered: glass._mouseFade = 1
        // The last position is kept, so the light eases back with _mouseFade
        // instead of snapping.
        onExited: glass._mouseFade = 0
    }
    // A widget's position can change without any signal we can bind to (an
    // ancestor moves, the containment relayouts), so the offset has to be
    // polled. But it only changes while something is being dragged, and a
    // desktop widget sits still for days at a time -- polling mapToItem at
    // 60 Hz forever to learn that nothing moved is the expensive way to
    // find out. Poll slowly at rest, and drop to frame rate for a second
    // after a move is seen so a drag still tracks smoothly.
    Timer {
        interval: glass._dirtyBurst ? 16 : 500
        repeat: true
        // Solid mode doesn't need geometry updates (no wallpaper sample),
        // but we still want the timer disabled until the widget has size.
        running: !glass.solidMode && glass.active
                 && glass.visible && glass.width > 0 && glass.height > 0
        onTriggered: glass.updateGeometry()
    }
    Component.onCompleted: {
        updateGeometry()
        updateWallpaperStackView()
        refreshWallpaperCapture()
    }

    // --- Wallpaper capture ---

    ShaderEffectSource {
        id: wallpaperTex
        anchors.fill: parent
        opacity: 0
        sourceItem: glass.solidMode || glass._detachSource ? null : glass.wallpaperItem
        live: !glass.solidMode
              && (glass.realtimeRefraction || glass._wallpaperTransition)
        hideSource: false
        recursive: false
        smooth: true
        // Mipmap the full-res capture so the crop pass (which minifies a
        // large wallpaper — e.g. a 4K video frame — into the small
        // widget-sized texture) samples from a pre-filtered mip level
        // instead of undersampling with a single bilinear tap. Without
        // this, high-res / detailed wallpapers alias and shimmer, reading
        // as a "cheap", low-quality blur, especially at low blur radius
        // where the shallow Kawase pyramid can't mask the aliasing.
        mipmap: true
        textureMirroring: ShaderEffectSource.MirrorVertically

        onSourceItemChanged: scheduleUpdate()
        Connections {
            target: glass
            function onWidthChanged()  { if (!glass.solidMode && !glass.realtimeRefraction) wallpaperTex.scheduleUpdate() }
            function onHeightChanged() { if (!glass.solidMode && !glass.realtimeRefraction) wallpaperTex.scheduleUpdate() }
        }
    }

    // --- Frosted-glass blur ---
    // When blurRadius <= 0 or in solid mode the chain is inert and the glass
    // shader samples wallpaperTex directly through _uvOff/_uvSc.

    readonly property bool _blurActive: !glass.solidMode && glass.blurRadius > 0 && glass.active

    readonly property vector2d _uvOff: glass.active
        ? Qt.vector2d(glass._offX / glass.wallpaperItem.width,
                      glass._offY / glass.wallpaperItem.height)
        : Qt.vector2d(0, 0)
    readonly property vector2d _uvSc: glass.active
        ? Qt.vector2d(glass.width  / glass.wallpaperItem.width,
                      glass.height / glass.wallpaperItem.height)
        : Qt.vector2d(1, 1)

    readonly property real _widgetW: Math.max(1, glass.width)
    readonly property real _widgetH: Math.max(1, glass.height)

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
        live: glass._chainLive
    }

    // --- Glass shader (bevel refraction + vibrancy + tint + rim + mask) ---
    //
    // When blur is active, backdrop is the blurred crop in widget-local
    // UV (uvOffset=0, uvScale=1). Refraction displaces into the blurred
    // image. When blur is off, falls back to wallpaperTex with the
    // standard offset/scale mapping.

    ShaderEffect {
        id: glassShader
        anchors.fill: parent
        visible: glass.solidMode || glass.active
        fragmentShader: Qt.resolvedUrl("shaders/liquidglass.frag.qsb")

        property variant backdrop: glass._blurActive
            ? backdropBlur.texture : wallpaperTex
        property size size: Qt.size(glass._widgetW, glass._widgetH)
        property real radius: glass.radius
        property real roundness: glass.roundness
        property real refractThickness: glass.solidMode ? 0.0 : glass.refractThickness
        property real refractIOR: glass.refractIOR
        property real refractScale: glass.solidMode ? 0.0 : glass.refractScale
        property real chromaStrength: glass.solidMode ? 0.0 : glass.chromaStrength
        property vector4d tint: glass.solidMode
            ? Qt.vector4d(glass.solidColor.r, glass.solidColor.g, glass.solidColor.b, 1.0)
            : Qt.vector4d(glass.tint.r, glass.tint.g, glass.tint.b, glass.tintAlpha)
        property vector4d tintBottom: glass.solidMode && glass.solidColorBottom.a > 0
            ? Qt.vector4d(glass.solidColorBottom.r, glass.solidColorBottom.g, glass.solidColorBottom.b, 1.0)
            : Qt.vector4d(0, 0, 0, 0)
        property vector4d solidHalo: glass.solidMode
            ? Qt.vector4d(glass.solidHalo.r, glass.solidHalo.g, glass.solidHalo.b, glass.solidHalo.a)
            : Qt.vector4d(0, 0, 0, 0)

        property vector2d mousePos: Qt.vector2d(glass._mouseU, glass._mouseV)
        property real mouseFade: glass._mouseFade
        property real specStrength: glass.specEnabled ? glass.specStrength : 0.0
        property vector4d overlayDarken: glass.overlayDarken
        property real rimDepth: glass.rimDepth
        property real vibrancy: glass.solidMode ? 0.0 : glass.vibrancy
        property real bevelSteep: glass.bevelSteep
        property real highlightFollow: glass.highlightStyle === 1 ? 1 : 0
        property real highlightWidth: glass.highlightWidth

        property vector2d uvOffset: glass._blurActive
            ? backdropBlur.uvOffset : glass._uvOff
        property vector2d uvScale: glass._blurActive
            ? backdropBlur.uvScale : glass._uvSc
    }

    // --- Fallback ---
    // Used when the wallpaper containment is unavailable (panels,
    // plasmoidviewer) AND we're in glass mode. In solid mode the shader
    // above already renders an opaque tinted squircle, so no fallback
    // needed.

    Rectangle {
        id: fallback
        anchors.fill: parent
        visible: !glass.solidMode && !glass.active
        color: glass.tint
        opacity: glass.fallbackOpacity
        radius: glass.radius
    }
}
