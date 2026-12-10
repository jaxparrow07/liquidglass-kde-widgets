import QtQuick

// Shared frosted-backdrop blur for LiquidGlass.qml and TextGlass.qml.
//
//   source (full wallpaper) -> crop (widget + padding)
//     Performance: Dual Kawase, down 1..N then up N..1
//     Quality:     down 1..L, then a separable Gaussian at 1/2^L size
//
// Both are driven by one target sigma, so a given "Blur radius" looks about
// the same on either, and it changes smoothly across the whole slider.
//
// The crop is padded: it takes `pad` px of real wallpaper on every side, so
// the blur at the widget's border mixes in what is really next to it instead
// of repeating the edge texel. Sample the result through uvOffset/uvScale.
//
// The owner decides when the chain renders (`live`): leaving every link live
// forever keeps the scene graph from ever resting (see LiquidGlass.qml).
Item {
    id: blur

    // ShaderEffectSource holding the whole wallpaper.
    property variant source: null
    property size wallpaperSize: Qt.size(1, 1)
    // This widget's top-left, in wallpaper px.
    property point position: Qt.point(0, 0)
    // The "Blur radius" setting; 0 disables the chain.
    property real radius: 6
    // 0 = Dual Kawase (fast), 1 = Gaussian (smoother, heavier).
    property int algorithm: 0
    property bool realtime: false
    property bool running: false
    property bool live: false

    readonly property variant texture: algorithm === 1 ? gaussVTex : up1Tex
    // Widget UV -> blurred texture UV.
    readonly property vector2d uvOffset: Qt.vector2d(_pad / _padW, _pad / _padH)
    readonly property vector2d uvScale: Qt.vector2d(_w / _padW, _h / _padH)

    // Target Gaussian sigma in widget px.
    readonly property real sigma: Math.max(0, radius) * 0.7

    readonly property real _w: Math.max(1, width)
    readonly property real _h: Math.max(1, height)
    // In 16 px steps: the downsample grid is anchored to the padded rect, so a
    // pad that changed with every radius step would shift it each time.
    readonly property int _pad: running
        ? Math.min(64, 16 * Math.ceil((sigma * 2.5 + 2) / 16)) : 0
    readonly property real _padW: Math.round(_w) + 2 * _pad
    readonly property real _padH: Math.round(_h) + 2 * _pad

    // On a moving (video) wallpaper the widget/32 and widget/64 levels are
    // only a few texels wide and visibly pump between frames, so realtime
    // mode stops at 4 levels.
    readonly property int _maxIters: realtime ? 4 : 6

    // Dual Kawase: how far n levels blur at tap offset o, as a Gaussian sigma
    // in px, is close to linear in o:  sigma = base + slope * o. The table was
    // measured on a step edge (bilinear sampling makes it impossible to derive
    // cleanly). Each depth hands over to the next at maxOffset, chosen so the
    // two ranges meet and the slider has no jumps.
    readonly property var _kawase: [
        { base: 0.21,  slope: 1.21,  maxOffset: 1.5 },
        { base: 0.46,  slope: 2.68,  maxOffset: 1.5 },
        { base: 0.93,  slope: 5.52,  maxOffset: 1.5 },
        { base: 1.88,  slope: 11.09, maxOffset: 2.0 },
        { base: 11.48, slope: 18.25, maxOffset: 1.5 },
        { base: 14.45, slope: 38.53, maxOffset: 2.5 }
    ]
    readonly property int _iters: {
        for (let n = 1; n < _maxIters; n++) {
            const k = _kawase[n - 1]
            if (sigma <= k.base + k.slope * k.maxOffset) return n
        }
        return _maxIters
    }
    readonly property real _kawaseOffset: {
        const k = _kawase[_iters - 1]
        return Math.max(0.5, Math.min(2.5, (sigma - k.base) / k.slope))
    }

    // Gaussian: pick the downsample level that keeps the working sigma <= 4
    // texels, then remove the blur the down/up resampling already adds.
    readonly property int _gaussLevel: {
        for (let l = 1; l < 5; l++)
            if (sigma / Math.pow(2, l) <= 4) return l
        return 5
    }
    readonly property real _gaussSigma: {
        const t2 = Math.pow(4, _gaussLevel)
        const resample = (t2 - 1) / 24 + t2 / 6
        return Math.sqrt(Math.max(0.09 * t2, sigma * sigma - resample)
                         / t2)
    }

    readonly property int _levels: !running ? 0 : (algorithm === 1 ? _gaussLevel : _iters)
    readonly property real _downOffset: algorithm === 1 ? 1.0 : _kawaseOffset

    function _levelSize(k) {
        return Qt.size(Math.max(1, Math.round(_padW / Math.pow(2, k))),
                       Math.max(1, Math.round(_padH / Math.pow(2, k))))
    }
    function _halfpixel(size) {
        return Qt.vector2d(0.5 / Math.max(1, size.width), 0.5 / Math.max(1, size.height))
    }

    // --- Padded crop ---

    ShaderEffect {
        id: cropPass
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/crop.frag.qsb")
        property variant source: blur.source
        property vector2d uvOffset: Qt.vector2d(
            (blur.position.x - blur._pad) / Math.max(1, blur.wallpaperSize.width),
            (blur.position.y - blur._pad) / Math.max(1, blur.wallpaperSize.height))
        property vector2d uvScale: Qt.vector2d(
            blur._padW / Math.max(1, blur.wallpaperSize.width),
            blur._padH / Math.max(1, blur.wallpaperSize.height))
    }
    ShaderEffectSource {
        id: cropTex; anchors.fill: parent; opacity: 0
        sourceItem: blur.running ? cropPass : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._levelSize(0)
    }

    // --- Downsample chain (shared by both algorithms) ---

    ShaderEffect {
        id: down1
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/kawase_down.frag.qsb")
        property variant source: cropTex
        property vector2d halfpixel: blur._halfpixel(blur._levelSize(0))
        property real offset: blur._downOffset
    }
    ShaderEffectSource {
        id: down1Tex; anchors.fill: parent; opacity: 0
        sourceItem: blur._levels >= 1 ? down1 : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._levelSize(1)
    }

    ShaderEffect {
        id: down2
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/kawase_down.frag.qsb")
        property variant source: down1Tex
        property vector2d halfpixel: blur._halfpixel(blur._levelSize(1))
        property real offset: blur._downOffset
    }
    ShaderEffectSource {
        id: down2Tex; anchors.fill: parent; opacity: 0
        sourceItem: blur._levels >= 2 ? down2 : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._levelSize(2)
    }

    ShaderEffect {
        id: down3
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/kawase_down.frag.qsb")
        property variant source: down2Tex
        property vector2d halfpixel: blur._halfpixel(blur._levelSize(2))
        property real offset: blur._downOffset
    }
    ShaderEffectSource {
        id: down3Tex; anchors.fill: parent; opacity: 0
        sourceItem: blur._levels >= 3 ? down3 : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._levelSize(3)
    }

    ShaderEffect {
        id: down4
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/kawase_down.frag.qsb")
        property variant source: down3Tex
        property vector2d halfpixel: blur._halfpixel(blur._levelSize(3))
        property real offset: blur._downOffset
    }
    ShaderEffectSource {
        id: down4Tex; anchors.fill: parent; opacity: 0
        sourceItem: blur._levels >= 4 ? down4 : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._levelSize(4)
    }

    ShaderEffect {
        id: down5
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/kawase_down.frag.qsb")
        property variant source: down4Tex
        property vector2d halfpixel: blur._halfpixel(blur._levelSize(4))
        property real offset: blur._downOffset
    }
    ShaderEffectSource {
        id: down5Tex; anchors.fill: parent; opacity: 0
        sourceItem: blur._levels >= 5 ? down5 : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._levelSize(5)
    }

    ShaderEffect {
        id: down6
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/kawase_down.frag.qsb")
        property variant source: down5Tex
        property vector2d halfpixel: blur._halfpixel(blur._levelSize(5))
        property real offset: blur._downOffset
    }
    ShaderEffectSource {
        id: down6Tex; anchors.fill: parent; opacity: 0
        sourceItem: blur._levels >= 6 ? down6 : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._levelSize(6)
    }

    // --- Dual Kawase upsample chain ---
    // upK reads level K and writes level K-1.

    ShaderEffect {
        id: up6
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/kawase_up.frag.qsb")
        property variant source: down6Tex
        property vector2d halfpixel: blur._halfpixel(blur._levelSize(6))
        property real offset: blur._kawaseOffset
    }
    ShaderEffectSource {
        id: up6Tex; anchors.fill: parent; opacity: 0
        sourceItem: blur.running && blur.algorithm === 0 && blur._iters >= 6 ? up6 : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._levelSize(5)
    }

    ShaderEffect {
        id: up5
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/kawase_up.frag.qsb")
        property variant source: blur._iters >= 6 ? up6Tex : down5Tex
        property vector2d halfpixel: blur._halfpixel(blur._levelSize(5))
        property real offset: blur._kawaseOffset
    }
    ShaderEffectSource {
        id: up5Tex; anchors.fill: parent; opacity: 0
        sourceItem: blur.running && blur.algorithm === 0 && blur._iters >= 5 ? up5 : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._levelSize(4)
    }

    ShaderEffect {
        id: up4
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/kawase_up.frag.qsb")
        property variant source: blur._iters >= 5 ? up5Tex : down4Tex
        property vector2d halfpixel: blur._halfpixel(blur._levelSize(4))
        property real offset: blur._kawaseOffset
    }
    ShaderEffectSource {
        id: up4Tex; anchors.fill: parent; opacity: 0
        sourceItem: blur.running && blur.algorithm === 0 && blur._iters >= 4 ? up4 : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._levelSize(3)
    }

    ShaderEffect {
        id: up3
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/kawase_up.frag.qsb")
        property variant source: blur._iters >= 4 ? up4Tex : down3Tex
        property vector2d halfpixel: blur._halfpixel(blur._levelSize(3))
        property real offset: blur._kawaseOffset
    }
    ShaderEffectSource {
        id: up3Tex; anchors.fill: parent; opacity: 0
        sourceItem: blur.running && blur.algorithm === 0 && blur._iters >= 3 ? up3 : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._levelSize(2)
    }

    ShaderEffect {
        id: up2
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/kawase_up.frag.qsb")
        property variant source: blur._iters >= 3 ? up3Tex : down2Tex
        property vector2d halfpixel: blur._halfpixel(blur._levelSize(2))
        property real offset: blur._kawaseOffset
    }
    ShaderEffectSource {
        id: up2Tex; anchors.fill: parent; opacity: 0
        sourceItem: blur.running && blur.algorithm === 0 && blur._iters >= 2 ? up2 : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._levelSize(1)
    }

    ShaderEffect {
        id: up1
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/kawase_up.frag.qsb")
        property variant source: blur._iters >= 2 ? up2Tex : down1Tex
        property vector2d halfpixel: blur._halfpixel(blur._levelSize(1))
        property real offset: blur._kawaseOffset
    }
    ShaderEffectSource {
        id: up1Tex; anchors.fill: parent; opacity: 0
        sourceItem: blur.running && blur.algorithm === 0 && blur._iters >= 1 ? up1 : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._levelSize(0)
    }

    // --- Gaussian at 1/2^L, upsampled for free by whoever samples it ---

    readonly property variant _gaussSource: _gaussLevel === 1 ? down1Tex
        : _gaussLevel === 2 ? down2Tex
        : _gaussLevel === 3 ? down3Tex
        : _gaussLevel === 4 ? down4Tex : down5Tex
    readonly property size _gaussSize: _levelSize(_gaussLevel)

    ShaderEffect {
        id: gaussH
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/gauss.frag.qsb")
        property variant source: blur._gaussSource
        property real sigma: blur._gaussSigma
        property vector2d direction: Qt.vector2d(1 / blur._gaussSize.width, 0)
    }
    ShaderEffectSource {
        id: gaussHTex; anchors.fill: parent; opacity: 0
        sourceItem: blur.running && blur.algorithm === 1 ? gaussH : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._gaussSize
    }
    ShaderEffect {
        id: gaussV
        anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl("shaders/gauss.frag.qsb")
        property variant source: gaussHTex
        property real sigma: blur._gaussSigma
        property vector2d direction: Qt.vector2d(0, 1 / blur._gaussSize.height)
    }
    ShaderEffectSource {
        id: gaussVTex; anchors.fill: parent; opacity: 0
        sourceItem: blur.running && blur.algorithm === 1 ? gaussV : null
        live: blur.live; hideSource: true; smooth: true
        textureSize: blur._gaussSize
    }
}
