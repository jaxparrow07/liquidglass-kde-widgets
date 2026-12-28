import QtQuick

// Everything a widget draws on its glass or solid background goes in here:
//
//     DimLayer { styleColors: colors
//         Text { ... }
//     }
//
// While a window has focus (and "Dim when a window is focused" is on) the
// whole layer fades to MacOSColors.contentOpacity. Qt multiplies the opacity
// down the tree, so every child, whatever its own opacity or colour alpha,
// scales by the same factor and the hierarchy between them is kept: no
// per-element arithmetic, and none to forget. The material itself
// (LiquidGlass, StyleFade) stays outside.
Item {
    id: layer

    property QtObject styleColors: null

    anchors.fill: parent
    opacity: styleColors ? styleColors.contentOpacity : 1.0
    // 280 ms, the content-transition timing (DESIGN.md, Motion).
    Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
}
