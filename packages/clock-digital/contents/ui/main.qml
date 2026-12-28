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
    // `now` is the minute-level clock used to drive digital display +
    // hour label. Bumped once per minute by minuteWatchdog. The
    // second-hand sweep does NOT read `now` — it reads Date.now()
    // directly every frame (avoids per-frame property churn).
    property date now: new Date()
    readonly property bool use24Hour: plasmoid.configuration.use24Hour
    readonly property int hourDisplay: use24Hour
        ? now.getHours()
        : ((now.getHours() + 11) % 12) + 1
    readonly property int minute: now.getMinutes()

    Timer {
        id: minuteWatchdog
        interval: 1000
        repeat: true
        running: true
        onTriggered: {
            const n = new Date();
            if (n.getMinutes() !== root.now.getMinutes() || n.getHours() !== root.now.getHours() || n.getDate() !== root.now.getDate()) {
                root.now = n;
            }
        }
    }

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

            // Advance the second hand while visible; smooth mode is an explicit opt-in.
            // Don't gate on application state — Plasma desktop widgets must
            // keep ticking even when no Qt window has keyboard focus.
            Timer {
                id: secondTimer
                interval: plasmoid.configuration.smoothSeconds
                    ? 16 : Math.max(1, 1000 - (Date.now() % 1000))
                repeat: true
                running: full.visible && colors.showMotion
                onTriggered: {
                    const ms = Date.now() % 60000;
                    ticks.secondHandAngle = plasmoid.configuration.smoothSeconds
                        ? (ms / 60000) * 360 : Math.floor(ms / 1000) * 6;
                    // Keep stepped updates aligned to the next wall-clock second.
                    if (!plasmoid.configuration.smoothSeconds)
                        secondTimer.interval = Math.max(1, 1000 - (Date.now() % 1000));
                }
            }

            Connections {
                target: plasmoid.configuration
                function onSmoothSecondsChanged() {
                    secondTimer.stop()
                    secondTimer.interval = plasmoid.configuration.smoothSeconds
                        ? 16 : Math.max(1, 1000 - (Date.now() % 1000))
                    secondTimer.running = Qt.binding(() => full.visible && colors.showMotion)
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
        }
    }
}
