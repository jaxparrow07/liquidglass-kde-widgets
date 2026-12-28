import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kcmutils as KCMUtils
import "components"
import "widget"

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

    // SF Pro with a width axis, bundled (see 1-common/fonts/README.md), so
    // the system's SF Pro isn't needed.
    FontLoader {
        id: clockFont
        source: Qt.resolvedUrl("../fonts/sf_pro_clock.ttf")
    }
    readonly property string timeFontFamily: clockFont.name

    // --- Time state ---
    // City Digital shows a single configured city (1x1 only). The digital
    // readout reads hour/minute from the world-clock model (updated once a
    // second); the second-hand sweep below reads Date.now() directly.
    WorldClock {
        id: world
        clocks: plasmoid.configuration.clocks
        needsSeconds: false
    }
    readonly property var _e: world.entries.length ? world.entries[0] : null
    readonly property bool use24Hour: plasmoid.configuration.use24Hour
    readonly property int hour24: _e ? _e.hour : new Date().getHours()
    readonly property int hourDisplay: use24Hour ? hour24 : ((hour24 + 11) % 12) + 1
    readonly property int minute: _e ? _e.minute : new Date().getMinutes()

    fullRepresentation: Item {
        id: full
        Layout.preferredWidth:  full.width  > 0 ? full.width  : 300
        Layout.preferredHeight: full.height > 0 ? full.height : 300
        Layout.minimumWidth: 160
        Layout.minimumHeight: 160

        ClockType { id: clockType }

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
            solidMode: colors.isSolid
            solidColor: colors.solidBackground
            solidColorBottom: colors.solidBackgroundBottom
        }

        readonly property real _annoSide: Math.min(full.width, full.height)
        readonly property real _annoFont: Math.max(8, _annoSide * clockType.annotationCap / 0.7046)
        readonly property real _annoTop: _annoSide * 0.135 - _annoFont * (0.9521 - 0.7046)
        readonly property real _annoBottom: _annoSide * 0.132 - _annoFont * 0.2412
        readonly property real _annoOpacity: colors.clockAnnotationOpacity

        // Everything below is content: it dims while a window has focus (DimLayer).
        DimLayer {
            styleColors: colors
            TickRing {
                id: ticks
                anchors.fill: parent
                cornerRadius: glass.radius
                roundness: glass.roundness
                baseOpacity: colors.isGlass ? 0.18 : 0.30
                tickColor: colors.foreground
                animated: colors.showMotion
            }

            // Smoothly advance the second hand at ~60fps while visible.
            // Don't gate on application state — Plasma desktop widgets must
            // keep ticking even when no Qt window has keyboard focus.
            Timer {
                interval: 16
                repeat: true
                running: full.visible && colors.showMotion
                onTriggered: {
                    const ms = Date.now() % 60000;
                    ticks.secondHandAngle = (ms / 60000) * 360;
                }
            }

            DigitalTime {
                anchors.centerIn: parent
                fontFamily: root.timeFontFamily
                // Digits 0.434 of the widget tall, as in Apple's widget (the
                // digits are 0.7206 em). A two-digit hour shrinks to fit: sized
                // for the widest digits, the time stays inside the ticks (which
                // end 0.08 in from the edge); "21:22" comes out 0.36 tall, near
                // Apple's 0.37.
                fontPixelSize: Math.min(full.width, full.height) * clockType.timeHeight / 0.7206
                availableWidth: Math.max(40, full.width - 2 * Math.min(full.width, full.height) * 0.075)
                hour: root.hourDisplay
                use24Hour: root.use24Hour
                minute: root.minute
                digitOpacity: colors.clockNumeralOpacity
                textColor: colors.foreground
            }

            // City code above the time, offset below, as in Apple's widget
            // (measured on a screenshot, as fractions of the widget's smaller
            // side): regular-width SF Pro Medium, their ink 0.135 from the top
            // and bottom edges. Caps are 0.064 tall, 10% under Apple's 0.071,
            // and the opacity is the one the other world clocks use for their
            // code and offset (city-1's single view, city-3).
            // sf_pro_clock.ttf: caps are 0.7046 em, the ascent 0.9521 em and the
            // descent 0.2412 em, which turn those into Text anchors.

            Text {
                id: codeLabel
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: full._annoTop
                text: root._e ? root._e.code : ""
                font.family: root.timeFontFamily
                font.pixelSize: full._annoFont
                font.weight: clockType.weight
                color: colors.foreground
                opacity: full._annoOpacity
            }
            Text {
                id: offsetLabel
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: full._annoBottom
                text: root._e ? root._e.offsetLabel : ""
                font.family: root.timeFontFamily
                font.pixelSize: full._annoFont
                font.weight: clockType.weight
                color: colors.foreground
                opacity: full._annoOpacity
            }
            // Normal width, Medium. Through Bindings so Qt < 6.7 only warns.
            Binding {
                target: codeLabel
                property: "font.variableAxes"
                value: ({ "wght": clockType.annotationWeight, "wdth": clockType.annotationWidth })
            }
            Binding {
                target: offsetLabel
                property: "font.variableAxes"
                value: ({ "wght": clockType.annotationWeight, "wdth": clockType.annotationWidth })
            }
        }
    }
}
