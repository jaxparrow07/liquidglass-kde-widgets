// The glass-text clock's part of GlassPreview.qml: glass glyphs instead of a
// squircle. Kept apart because only that widget ships TextGlass.qml; it is
// loaded by URL, so the other widgets never compile it.

import QtQuick
import "../components"
import "../widget"

TextGlass {
    property var preview: null
    property var colors: null
    readonly property var _config: preview && preview.textConfig ? preview.textConfig : ({})

    // The same fonts, in the same order, as main.qml (and the digit font combo).
    FontLoader { id: fontSoft;    source: Qt.resolvedUrl("../../fonts/ios_default_sbold_soft.otf") }
    FontLoader { id: fontRounded; source: Qt.resolvedUrl("../../fonts/ios_rounded.otf") }
    FontLoader { id: fontRails;   source: Qt.resolvedUrl("../../fonts/ios_rails.otf") }
    FontLoader { id: fontNewYork; source: Qt.resolvedUrl("../../fonts/ios_newyork.otf") }
    FontLoader { id: fontStencil; source: Qt.resolvedUrl("../../fonts/ios_stencil.otf") }
    readonly property var _fonts: [fontSoft.name, fontRounded.name, fontRails.name,
                                   fontNewYork.name, fontStencil.name]
    readonly property string _font: {
        const i = _config.glyphFont
        return (i >= 0 && i < _fonts.length) ? _fonts[i] : fontSoft.name
    }

    // The digits as the widget lays them out (see its main.qml), at a fixed
    // time so the preview doesn't change with the clock.
    readonly property real _bigFont: Math.min(width * 0.42, height * 0.62)
    readonly property real _avail: Math.max(40, width * 0.86)

    GlassClockText {
        id: mask
        visible: false
        anchors.centerIn: parent
        width: parent.width
        height: parent.height
        fontFamily: parent._font
        dayFontFamily: fontSoft.name
        fontPixelSize: parent._bigFont
        availableWidth: parent._avail
        hour: 9
        minute: 41
        dayText: Qt.formatDate(new Date(), "d  dddd")
        glyphColor: "#ffffff"
        glyphOpacity: 1.0
    }

    // Tinted text above the glass; the widget hides it at 0% and in Solid.
    GlassClockText {
        visible: colors && colors.isGlass && parent._config.textTint > 0
        anchors.centerIn: parent
        width: parent.width
        height: parent.height
        fontFamily: parent._font
        dayFontFamily: fontSoft.name
        fontPixelSize: parent._bigFont
        availableWidth: parent._avail
        hour: mask.hour
        minute: mask.minute
        dayText: mask.dayText
        glyphColor: parent._config.textColor ? parent._config.textColor : "#ffffff"
        glyphOpacity: parent._config.textTint ? parent._config.textTint : 0
    }

    maskSource: mask

    highlightStyle: preview ? preview.highlightStyle : 0
    refractThickness: preview ? preview.refractThickness : 22
    refractIOR: preview ? preview.refractIOR : 1.5
    refractScale: !preview || preview.blurOnly ? 0 : preview.refractScale
    tint: colors ? colors.glassTint : "#000000"
    tintAlpha: 0
    chromaStrength: !preview || preview.blurOnly ? 0 : preview.chromaStrength
    specStrength: !preview || preview.blurOnly ? 0 : preview.specStrength
    rimDepth: !preview || preview.blurOnly ? 0 : preview.rimDepth
    vibrancy: preview ? preview.vibrancy : 0
    blurRadius: preview ? preview.blurRadius : 0
    blurAlgorithm: preview ? preview.blurAlgorithm : 0
    realtimeRefraction: preview ? preview.realtimeRefraction : false
    solidMode: colors ? colors.isSolid : false
    solidColor: colors ? colors.solidBackground : "#1A1B1E"
}
