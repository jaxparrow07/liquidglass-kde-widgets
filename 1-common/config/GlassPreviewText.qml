// The glass-text clock's part of GlassPreview.qml: glass glyphs instead of a
// squircle. Kept apart because only that widget ships TextGlass.qml; it is
// loaded by URL, so the other widgets never compile it.

import QtQuick
import "../components"

TextGlass {
    property var preview: null
    property var colors: null

    renderer: preview ? preview.renderer : 0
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
