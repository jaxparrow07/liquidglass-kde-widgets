import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kcmutils as KCMUtils
import "components"
import "widget"

// City II — world clock built on clock-analog-2's minimal-marks dial.
// Same layout shell as City I (1x1 / 2x2 / 4x2); the face has 12 hour lines
// and no numerals. Grid discs flip light(day)/dark(night) per city; the outer
// squircle is solid-dark by default and turns glass when "Fully opaque
// background" is off.

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    WidgetActions { id: commonActions }

    PlasmaCore.Action {
        id: timeAction
        text: i18n("Adjust Date and Time…")
        icon.name: "preferences-system-time"
        onTriggered: KCMUtils.KCMLauncher.openSystemSettings("kcm_clock")
    }

    Plasmoid.contextualActions: [timeAction].concat(commonActions.list)
    preferredRepresentation: fullRepresentation

    MacOSColors {
        id: colors
        styleMode: plasmoid.configuration.styleMode
        autoStyle: plasmoid.configuration.autoStyle
        dimInactive: plasmoid.configuration.dimInactive
        appearance: plasmoid.configuration.appearance
    }

    readonly property bool _realLight: plasmoid.configuration.appearance === 1
        || (plasmoid.configuration.appearance === 2 && !colors.systemIsDark)

    FontLoader {
        id: sfProRounded
        source: Qt.resolvedUrl("../fonts/sf_pro_rounded.otf")
    }

    fullRepresentation: Item {
        id: full
        Layout.preferredWidth:  full.width  > 0 ? full.width  : 300
        Layout.preferredHeight: full.height > 0 ? full.height : 300
        Layout.minimumWidth: 160
        Layout.minimumHeight: 160

        WorldClock {
            id: world
            clocks: plasmoid.configuration.clocks
            // Seconds sweep in every mode (single + grid faces share the setting).
            needsSeconds: (plasmoid.configuration.showSeconds && colors.showMotion)
            active: full.visible
        }

        readonly property int _count: Math.max(1, Math.min(world.count, 4))
        readonly property bool _single: _count <= 1
        readonly property bool _wide: !_single && width >= height * 2
        readonly property int _cols: _single ? 1 : (_wide ? _count : 2)

        function _discColor(isDay) { return isDay ? "#ffffff" : "#343436" }
        function _markColor(isDay) { return isDay ? "#1A1B1E" : "#ffffff" }

        StyleFade { styleColors: colors; duration: plasmoid.configuration.styleFadeMs }

        LiquidGlass {
            id: glass
            anchors.fill: parent
            radius: plasmoid.configuration.cornerRadius
            roundness: plasmoid.configuration.roundnessX10 / 10
            refractThickness: plasmoid.configuration.refractThickness
            refractIOR: plasmoid.configuration.refractIORx100 / 100
            refractScale: plasmoid.configuration.refractScale
            tint: colors.glassTint
            tintAlpha: plasmoid.configuration.tintAlphaPct / 100
            chromaStrength: plasmoid.configuration.chromaStrengthPct / 100
            specStrength: plasmoid.configuration.specStrengthPct / 100
            rimDepth: plasmoid.configuration.rimDepthPct / 100
            vibrancy: plasmoid.configuration.vibrancyPct / 100
            blurRadius: plasmoid.configuration.blurRadiusPx
            blurAlgorithm: plasmoid.configuration.blurAlgorithm
            realtimeRefraction: plasmoid.configuration.realtimeRefraction
            highlightStyle: plasmoid.configuration.highlightStyle
            highlightWidth: plasmoid.configuration.highlightWidthPct / 100
            fallbackOpacity: colors.glassFallbackOpacity
            solidMode: colors.isSolid && plasmoid.configuration.opaqueBackground
            solidColor: colors.opaqueDarkTop
            solidColorBottom: colors.opaqueDarkBottom
        }

        // Everything below is content: it dims while a window has focus (DimLayer).
        DimLayer {
            styleColors: colors
            // ==================== SINGLE (1x1) ====================
            Item {
                id: singleView
                anchors.fill: parent
                visible: full._single

                readonly property var e: world.entries.length ? world.entries[0] : null
                readonly property real _r: Math.min(width, height) * 0.42

                ClockFace {
                    anchors.fill: parent
                    anchors.margins: Math.min(full.width, full.height) * 0.08
                    showSeconds: (plasmoid.configuration.showSeconds && colors.showMotion)
                    hourAngle:   singleView.e ? singleView.e.hourAngle : 0
                    minuteAngle: singleView.e ? singleView.e.minuteAngle : 0
                    secondAngle: world.sweepAngle
                    discVisible: true
                    discColor: colors.isGlass ? Qt.rgba(1, 1, 1, 0.20)
                                              : (root._realLight ? "#ffffff" : "#343436")
                    markColor: colors.foreground
                    markOpacity: 0.75
                    handOpacity: colors.clockHandOpacity
                }

                // Code above the hinge, offset (number only, e.g. "+12") below it —
                // centered as a group, same color/opacity as the dial marks.
                ClockType { id: singleType; family: sfProRounded.name; radius: singleView._r }
                readonly property real _annoInset: singleView._r * 0.40
                // Match City Digital's lowered annotation opacity (both modes).
                readonly property real _annoOpacity: colors.clockAnnotationOpacity

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height / 2 - singleView._annoInset - height / 2
                    text: singleView.e ? singleView.e.code : ""
                    font: singleType.annotation
                    color: colors.foreground
                    opacity: singleView._annoOpacity
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height / 2 + singleView._annoInset - height / 2
                    text: singleView.e ? singleView.e.offsetLabel.replace("HRS", "") : ""
                    font: singleType.annotation
                    color: colors.foreground
                    opacity: singleView._annoOpacity
                }
            }

            // ==================== GRID (2x2) / ROW (4x2) ====================
            GridLayout {
                id: grid
                anchors.fill: parent
                anchors.margins: Math.round(Math.min(full.width, full.height) * 0.06)
                visible: !full._single
                columns: full._cols
                // Tighter gap between clocks than the outer padding.
                rowSpacing: Math.round(anchors.margins * 0.4)
                columnSpacing: Math.round(anchors.margins * 0.4)

                Repeater {
                    // Bind to a stable COUNT, not the entries array. `world.entries`
                    // is reassigned wholesale every second, which would tear down and
                    // recreate every delegate (Canvas faces vanish/reappear → the
                    // "blinking"). With an int model the delegates persist and only
                    // the live `modelData` binding below re-evaluates.
                    model: full._single ? 0 : world.count

                    delegate: Item {
                        id: cell
                        required property int index
                        readonly property var modelData: world.entries[index] || ({})
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        readonly property bool wide: full._wide
                        readonly property real infoH: wide ? Math.round(height * 0.34) : 0
                        // Inset between the face and its cell edges: 10px in the 2x2
                        // grid, and a small wide-mode inset so adjacent 4x2 faces don't
                        // crowd each other (margin between faces — faces stay full size).
                        readonly property real _faceInset: wide ? Math.round(width * 0.08) : 10
                        readonly property real faceSize: Math.max(0, Math.min(width - _faceInset, height - infoH))

                        // Group the face + (wide) label and center it in the cell. The
                        // group height is the face plus the label's REAL content height
                        // (not the infoH reservation) so centerIn centers the visible
                        // block instead of leaving dead space below the text.
                        Item {
                            id: group
                            width: cell.faceSize
                            height: cell.faceSize + (cell.wide ? cityLabel.fullContentHeight
                                                                     + Math.round(cell.faceSize * 0.04)
                                                               : 0)
                            anchors.centerIn: parent

                            ClockFace {
                                id: gridFace
                                width: cell.faceSize
                                height: cell.faceSize
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.top: parent.top
                                showSeconds: (plasmoid.configuration.showSeconds && colors.showMotion)
                                thickSecond: true
                                // Grid faces step the second hand once per second
                                // (per-city secondAngle), not the 60fps sweep — the
                                // simultaneous per-frame Canvas repaints across all
                                // faces is what caused the blinking.
                                secondAngle: cell.modelData.secondAngle
                                hourAngle:   cell.modelData.hourAngle
                                minuteAngle: cell.modelData.minuteAngle
                                discVisible: true
                                discColor: full._discColor(cell.modelData.isDay)
                                markColor: full._markColor(cell.modelData.isDay)
                                markOpacity: 0.75
                                handOpacity: 0.92
                            }

    ClockType { id: cellType; family: sfProRounded.name; radius: 0; cell: cell.faceSize }

                            // City code INSIDE the face, toward the TOP (same edge
                            // margin the bottom placement used), code only.
                            Text {
                                anchors.horizontalCenter: gridFace.horizontalCenter
                                y: gridFace.y + cell.faceSize * 0.30 - height / 2
                                text: cell.modelData.code
                                font: cellType.cityName
                                color: full._markColor(cell.modelData.isDay)
                                opacity: colors.clockAnnotationOpacity
                            }

                            CityLabel {
                                id: cityLabel
                                visible: cell.wide
                                anchors.top: gridFace.bottom
                                anchors.topMargin: Math.round(cell.faceSize * 0.04)
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: fullContentHeight
                                mode: "full"
                                nameFont: cellType.cityName
                                detailFont: cellType.cityDetail
                                code: cell.modelData.code
                                // Prefer the user's typed label; it already falls
                                // back to the resolved city name when left blank.
                                name: cell.modelData.label
                                dayWord: cell.modelData.dayWord
                                offsetLabel: cell.modelData.offsetLabel
                                textColor: colors.foreground
                                primaryOpacity:   1.0
                                secondaryOpacity: colors.isGlass ? 0.85 : 0.6
                            }
                        }
                    }
                }
            }
        }
    }
}
