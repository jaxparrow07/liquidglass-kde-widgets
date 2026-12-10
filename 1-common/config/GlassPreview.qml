// Live glass preview for the shared Appearance page.
//
// Runs the real pipeline (LiquidGlass / TextGlass + BackdropBlur) in the
// settings window and draws it 1:1 with the desktop: the widget reports its
// size, its position on the wallpaper and a snapshot of the rendered
// wallpaper (GlassPreviewSync.qml), and the preview places glass of that
// size at that spot on that image, unscaled. Without that report (widget in
// a panel, plasmoidviewer) it falls back to a pattern and a sample size.
//
// Every value is bound to the page's fields, so the preview follows the
// sliders before Apply. Drag to move the glass; hover tilts the light as on
// the desktop.
//
// Symlinked into each package's contents/ui/config/ next to
// GlassAppearancePage.qml; "../components" is then the package's own
// symlinked components directory.

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../components"

ColumnLayout {
    id: preview

    // ── Glass values, in the units the widgets pass to the components ───
    property int renderer: 0
    property int appearance: 0
    property real cornerRadius: 30
    property real roundness: 7.5
    property real refractThickness: 28
    property real refractIOR: 1.5
    property real refractScale: 100
    property real tintAlpha: 0.18
    property real chromaStrength: 0.2
    property real specStrength: 0.75
    property real rimDepth: 0.6
    property real vibrancy: 0.4
    property real blurRadius: 12
    property int blurAlgorithm: 0
    property bool realtimeRefraction: false
    // Glass-text clock: preview glass glyphs instead of a squircle.
    property bool textMode: false
    // Show the Solid style (no wallpaper behind the shape), as the widget would.
    property bool solid: false
    // Strip the refraction and edge so only the blur shows.
    property bool blurOnly: false
    // Preview shapes this widget offers, "square" and/or "rectangle"; the
    // first is shown first. With more than one, a switch inside the preview
    // changes it. It only changes the preview and isn't saved.
    property var shapes: ["square"]
    property string shape: shapes.length ? shapes[0] : "square"
    onShapesChanged: shape = shapes.length ? shapes[0] : "square"
    // The two preview sizes, in px: the size widgets are added at (a small
    // widget) and Music's (a wide one). Not the widget's own size, which can
    // be anything and made the preview awkward.
    readonly property size _squareSize: Qt.size(160, 160)
    readonly property size _rectangleSize: Qt.size(352, 160)
    // The widget's glassPreviewState (JSON written by GlassPreviewSync).
    property string widgetState: ""
    // Reload the snapshot only when the widget took a new one; a report
    // that only moved the widget keeps the image (reloading a full-screen
    // image on every move stalled plasmashell while dragging).
    readonly property real _snapStamp: _state && _state.snap ? _state.snap : 0
    on_SnapStampChanged: snapshot.reloads = 0

    spacing: Kirigami.Units.smallSpacing

    MacOSColors {
        id: colors
        styleMode: preview.solid ? 1 : 0
        autoStyle: false
        appearance: preview.appearance
    }

    readonly property var _state: {
        try {
            const s = JSON.parse(widgetState)
            return s && s.w > 0 && s.h > 0 && s.ww > 0 && s.wh > 0 && s.img ? s : null
        } catch (e) {
            return null
        }
    }
    readonly property bool _actual: _state !== null && snapshot.status !== Image.Error

    // Scene: the wallpaper, in the widget's own units.
    readonly property real _sceneW: _actual ? _state.ww : frame.width
    readonly property real _sceneH: _actual ? _state.wh : frame.height
    readonly property real _glassW: shape === "rectangle" ? _rectangleSize.width : _squareSize.width
    readonly property real _glassH: shape === "rectangle" ? _rectangleSize.height : _squareSize.height
    // Centred where the widget really is, kept on the wallpaper.
    readonly property real _homeX: _actual
        ? Math.max(0, Math.min(_sceneW - _glassW, _state.x + _state.w / 2 - _glassW / 2))
        : (_sceneW - _glassW) / 2
    readonly property real _homeY: _actual
        ? Math.max(0, Math.min(_sceneH - _glassH, _state.y + _state.h / 2 - _glassH / 2))
        : (_sceneH - _glassH) / 2

    // The window onto the scene, centred on the widget and fixed, so moving
    // the glass doesn't scroll the wallpaper under it.
    function _viewOrigin(home, glass, view, scene) {
        if (scene <= view) return (scene - view) / 2
        return Math.max(0, Math.min(scene - view, home + glass / 2 - view / 2))
    }
    readonly property real _viewX: _viewOrigin(_homeX, _glassW, frame.width, _sceneW)
    readonly property real _viewY: _viewOrigin(_homeY, _glassH, frame.height, _sceneH)

    function resetPosition() {
        glassHolder.x = Qt.binding(() => preview._homeX)
        glassHolder.y = Qt.binding(() => preview._homeY)
    }

    Rectangle {
        id: frame
        Layout.fillWidth: true
        // 1:1 on the wallpaper, with some of it around the glass.
        Layout.preferredHeight: Math.max(Kirigami.Units.gridUnit * 10,
                                         preview._glassH + Kirigami.Units.gridUnit * 3)
        radius: Kirigami.Units.cornerRadius
        color: "transparent"
        border.color: Kirigami.ColorUtils.linearInterpolation(
            Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.2)
        border.width: 1
        clip: true

        Item {
            id: scene
            x: -preview._viewX
            y: -preview._viewY
            // Glide when the widget is moved on the desktop meanwhile.
            Behavior on x { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
            width: preview._sceneW
            height: preview._sceneH

            // ── Backdrop: what the glass refracts ───────────────────────
            Item {
                id: backdrop
                anchors.fill: parent
                // The glass keeps a static capture, so it needs a fresh one
                // whenever this changes size or content.
                onWidthChanged: glassHolder.recapture()
                onHeightChanged: glassHolder.recapture()

                Image {
                    id: snapshot
                    anchors.fill: parent
                    visible: preview._actual
                    cache: false
                    smooth: true
                    // Decoded off the GUI thread: it is a full-screen image,
                    // and plasmashell draws the desktop on that thread.
                    asynchronous: true
                    property int reloads: 0
                    source: preview._state ? preview._state.img + "?r=" + reloads : ""
                    onStatusChanged: if (status === Image.Ready) glassHolder.recapture()
                    onVisibleChanged: glassHolder.recapture()
                }
                // Keep showing the previous image while a new one loads
                // (Qt 6.8+; through a Binding so older Qt only warns).
                Binding {
                    target: snapshot
                    property: "retainWhileLoading"
                    value: true
                }
                // The widget saves the snapshot as the dialog opens, which can
                // be just after this page loads: look again shortly after.
                Timer {
                    interval: 700
                    repeat: true
                    running: preview._state !== null && snapshot.reloads < 3
                    onTriggered: snapshot.reloads++
                }

                // Sample artwork standing in for a wallpaper, not UI, so its
                // colors are fixed rather than taken from MacOSColors.
                Item {
                    id: pattern
                    anchors.fill: parent
                    visible: !preview._actual

                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "#3a2a8c" }
                            GradientStop { position: 0.55; color: "#b04a9a" }
                            GradientStop { position: 1.0; color: "#f29a4a" }
                        }
                    }
                    Repeater {
                        model: [
                            { x: 0.12, y: 0.30, r: 0.34, c: "#4fd0ff" },
                            { x: 0.48, y: 0.78, r: 0.30, c: "#ffd34f" },
                            { x: 0.80, y: 0.20, r: 0.26, c: "#7dff9a" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            width: pattern.height * modelData.r * 2
                            height: width
                            radius: width / 2
                            x: pattern.width * modelData.x - width / 2
                            y: pattern.height * modelData.y - height / 2
                            color: modelData.c
                            opacity: 0.85
                        }
                    }
                    // Thin stripes show how the edge bends straight lines.
                    Repeater {
                        model: Math.ceil(pattern.width / 14)
                        delegate: Rectangle {
                            required property int index
                            x: index * 14
                            width: 2
                            height: pattern.height
                            color: "#ffffff"
                            opacity: 0.35
                        }
                    }
                }
            }

            // ── Glass, at the widget's size and position ─────────────────
            Item {
                id: glassHolder
                width: preview._glassW
                height: preview._glassH
                x: preview._homeX
                y: preview._homeY
                // Glide to the widget's new place when it is moved on the
                // desktop; not while the glass is being dragged here.
                Behavior on x {
                    enabled: !dragArea.pressed
                    NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                }
                Behavior on y {
                    enabled: !dragArea.pressed
                    NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                }

                function recapture() {
                    if (squircle.item) squircle.item.refreshWallpaperCapture()
                    if (glyphs.item) glyphs.item.invalidateBackdrop()
                }
                function moved() {
                    if (squircle.item) squircle.item.updateGeometry()
                    if (glyphs.item) glyphs.item.updateGeometry()
                }
                onXChanged: moved()
                onYChanged: moved()

                Loader {
                    id: squircle
                    anchors.fill: parent
                    active: !preview.textMode
                    sourceComponent: LiquidGlass {
                        backdropSource: backdrop
                        renderer: preview.renderer
                        radius: preview.cornerRadius
                        roundness: preview.roundness
                        refractThickness: preview.refractThickness
                        refractIOR: preview.refractIOR
                        refractScale: preview.blurOnly ? 0 : preview.refractScale
                        tint: colors.glassTint
                        tintAlpha: preview.tintAlpha
                        chromaStrength: preview.blurOnly ? 0 : preview.chromaStrength
                        specStrength: preview.blurOnly ? 0 : preview.specStrength
                        rimDepth: preview.blurOnly ? 0 : preview.rimDepth
                        vibrancy: preview.vibrancy
                        blurRadius: preview.blurRadius
                        blurAlgorithm: preview.blurAlgorithm
                        realtimeRefraction: preview.realtimeRefraction
                        solidMode: colors.isSolid
                        solidColor: colors.solidBackground
                    }
                }

                Text {
                    id: glyphMask
                    visible: false
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: Qt.formatTime(new Date(2026, 0, 1, 9, 41), "h:mm")
                    color: "#ffffff"
                    fontSizeMode: Text.Fit
                    minimumPixelSize: 8
                    font.pixelSize: height * 0.8
                    font.weight: Font.Bold
                }

                // Only the glass-text clock ships TextGlass.qml, so this is
                // loaded by URL: other widgets never compile it.
                Loader {
                    id: glyphs
                    anchors.fill: parent
                    source: preview.textMode ? "GlassPreviewText.qml" : ""
                    onLoaded: {
                        item.preview = preview
                        item.colors = colors
                        item.backdropSource = backdrop
                        item.maskSource = glyphMask
                    }
                }
            }
        }

        // Behind the glass: the glass's own hover area takes no buttons, so a
        // press anywhere reaches this. Tracked in frame coordinates by hand,
        // and kept so at least a quarter of the glass stays in view.
        // preventStealing: the page scrolls, and would otherwise take over the
        // drag as soon as it moved vertically.
        MouseArea {
            id: dragArea
            anchors.fill: parent
            z: -1
            preventStealing: true
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property point _press
            property point _start
            onPressed: (mouse) => {
                _press = Qt.point(mouse.x, mouse.y)
                _start = Qt.point(glassHolder.x, glassHolder.y)
            }
            onPositionChanged: (mouse) => {
                if (!pressed) return
                const minX = preview._viewX - glassHolder.width * 0.75
                const maxX = preview._viewX + frame.width - glassHolder.width * 0.25
                const minY = preview._viewY - glassHolder.height * 0.75
                const maxY = preview._viewY + frame.height - glassHolder.height * 0.25
                glassHolder.x = Math.max(minX, Math.min(maxX, _start.x + mouse.x - _press.x))
                glassHolder.y = Math.max(minY, Math.min(maxY, _start.y + mouse.y - _press.y))
            }
        }

        // Preview shape, inside the preview so the page around it doesn't
        // change. Only for widgets with more than one layout.
        Rectangle {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: Kirigami.Units.smallSpacing
            visible: preview.shapes.length > 1
            width: shapeRow.implicitWidth + Kirigami.Units.smallSpacing
            height: shapeRow.implicitHeight + Kirigami.Units.smallSpacing
            radius: height / 2
            color: Qt.rgba(Kirigami.Theme.backgroundColor.r, Kirigami.Theme.backgroundColor.g,
                           Kirigami.Theme.backgroundColor.b, 0.85)

            Row {
                id: shapeRow
                anchors.centerIn: parent
                Repeater {
                    model: preview.shapes
                    QQC2.ToolButton {
                        id: shapeButton
                        required property string modelData
                        checkable: true
                        autoExclusive: true
                        checked: preview.shape === modelData
                        display: QQC2.AbstractButton.IconOnly
                        icon.name: modelData === "rectangle" ? "view-split-left-right" : "view-grid"
                        text: modelData === "rectangle"
                            ? i18nc("preview shape", "Rectangle")
                            : i18nc("preview shape", "Square")
                        QQC2.ToolTip.text: text
                        QQC2.ToolTip.visible: hovered
                        // Round, to sit inside the pill. A fixed size: KDE's style
                        // works out a ToolButton's height from its background,
                        // so a width taken from the height came out 0 x 0.
                        // The icon is drawn here too: KDE's style pads a ToolButton
                        // more than this small circle leaves room for, and drops
                        // the icon.
                        implicitWidth: Math.round(Kirigami.Units.gridUnit * 1.6)
                        implicitHeight: implicitWidth
                        padding: 0
                        contentItem: Item {
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: Kirigami.Units.iconSizes.small
                                height: width
                                source: shapeButton.icon.name
                                color: Kirigami.Theme.textColor
                            }
                        }
                        background: Rectangle {
                            radius: height / 2
                            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g,
                                           Kirigami.Theme.textColor.b,
                                           parent.checked ? 0.18 : parent.hovered ? 0.08 : 0)
                            border.width: parent.visualFocus ? 1 : 0
                            border.color: Kirigami.Theme.focusColor
                        }
                        onClicked: {
                            preview.shape = modelData
                            preview.resetPosition()
                        }
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.7
            font: Kirigami.Theme.smallFont
            text: preview._actual
                ? i18n("Actual size, on your wallpaper where the widget is. Drag to move the glass. Changes show before you apply them.")
                : i18n("Drag the glass to move it. The preview follows your changes before you apply them.")
        }

        QQC2.ToolButton {
            icon.name: "transform-move"
            text: i18n("Reset the glass position")
            display: QQC2.AbstractButton.IconOnly
            QQC2.ToolTip.text: text
            QQC2.ToolTip.visible: hovered
            onClicked: preview.resetPosition()
        }
    }
}
