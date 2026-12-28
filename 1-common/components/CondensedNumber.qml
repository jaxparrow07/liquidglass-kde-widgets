import QtQuick
import QtQuick.Window

// Compressed clock digits, like Apple's World Clock and Clock widgets.
//
// Drawn with "SF Pro Clock" (1-common/fonts/sf_pro_clock.ttf): printable
// ASCII from Apple's variable SF Pro, which has a width axis (`wdth`, 30-150;
// Condensed is 60, Compressed 47) as well as weight. The narrow width is the
// font's own design, not a scaled normal width. Optical size is fixed at
// Display (28). See 1-common/fonts/README.md.
//
// The defaults were fitted to a screenshot of Apple's widget: the digits'
// width-to-height ratio and stroke thickness. Apple's named Compressed Medium
// (47 / 540) is close.
//
// Apple also draws them with slightly round corners, which SF Pro doesn't
// have: shaders/soften.frag rounds them, keeping the edges crisp and in place.
Item {
    id: root

    property string text: ""
    property string fontFamily: "SF Pro Clock"
    property real pixelSize: 48
    // SF Pro `wght`: 400 regular, 540 medium (compressed), 650 semibold.
    property real weight: 520
    // SF Pro `wdth`: 100 normal, 60 Condensed, 47 Compressed, down to 30.
    property real fontWidth: 45
    property color color: "#ffffff"
    // Fixed-width digits; off by default, as Apple's clock widgets use
    // proportional ones.
    property bool tabular: false
    // How far the corners are rounded, as a fraction of the font size
    // (0.02 matched Apple's widget on a screenshot).
    property real cornerSoftness: 0.02

    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight

    // Rendered at the screen's resolution, so it stays sharp at 200%.
    readonly property real _dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    layer.enabled: cornerSoftness > 0
    layer.textureSize: Qt.size(Math.ceil(width * _dpr), Math.ceil(height * _dpr))
    layer.smooth: true
    layer.effect: ShaderEffect {
        fragmentShader: Qt.resolvedUrl("shaders/soften.frag.qsb")
        property vector2d texel: Qt.vector2d(1 / Math.max(1, root.width * root._dpr),
                                             1 / Math.max(1, root.height * root._dpr))
        property real radius: root.pixelSize * root.cornerSoftness * root._dpr
    }

    Text {
        id: label
        text: root.text
        color: root.color
        font.family: root.fontFamily
        font.pixelSize: root.pixelSize
        // Without variable-font support (Qt < 6.7) this is all that applies.
        font.weight: Font.DemiBold
        font.features: root.tabular ? ({ "tnum": 1 }) : ({ "pnum": 1 })
        renderType: Text.CurveRendering
    }
    // Set through a Binding so Qt older than 6.7, which has no variable-font
    // axes, only warns instead of failing to load the widget.
    Binding {
        target: label
        property: "font.variableAxes"
        value: ({ "wght": root.weight, "wdth": root.fontWidth })
    }
}
