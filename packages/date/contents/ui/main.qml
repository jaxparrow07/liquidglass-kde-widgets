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

    // The weekday and month are SF Pro Semibold (the variable SF Pro, as the clocks), the day number SF Pro
    // Soft (rounded corners, square ends). Both are bundled, so SF Pro needn't
    // be installed.
    FontLoader { id: sfHeader; source: Qt.resolvedUrl("../fonts/sf_pro_clock.ttf") }
    FontLoader { id: sfSoft; source: Qt.resolvedUrl("../fonts/ios_default_sbold_soft.otf") }

    // --- Date state ---
    property date today: new Date()
    readonly property var locale: Qt.locale()

    // Rolls over at midnight: one single-shot Timer aimed at the next one, not
    // a poll (see calendar's midnightTimer).
    Timer {
        id: midnightTimer
        repeat: false
        onTriggered: root.refresh()
    }

    function refresh() {
        root.today = new Date();
        const n = root.today;
        // A few seconds past midnight, so the timer can't fire just before it.
        const next = new Date(n.getFullYear(), n.getMonth(), n.getDate() + 1, 0, 0, 2);
        midnightTimer.interval = Math.max(1000, next.getTime() - n.getTime());
        midnightTimer.restart();
    }

    Component.onCompleted: refresh()

    // A Timer doesn't count the time the machine was asleep, so after a night
    // of suspend the midnight one is late: look again on wake.
    Loader {
        source: "components/ResumeWatcher.qml"
        onLoaded: item.resumed.connect(root.refresh)
    }

    fullRepresentation: Item {
        id: full
        Layout.preferredWidth:  full.width  > 0 ? full.width  : 300
        Layout.preferredHeight: full.height > 0 ? full.height : 300
        Layout.minimumWidth: 100
        Layout.minimumHeight: 100

        // Weekday and month cap height is 0.122 of the tile: with SF Pro's
        // cap height of 0.705 em, that is a base of 0.173.
        MacOSType {
            id: type
            family: sfHeader.name
            softFamily: sfSoft.name
            base: Math.max(1, Math.min(full.width, full.height) * 0.173)
        }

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

        DimLayer {
            styleColors: colors
            DateFace {
                anchors.fill: parent
                typeScale: type
                weekday: root.locale.dayName(root.today.getDay(), Locale.ShortFormat)
                month: root.locale.monthName(root.today.getMonth(), Locale.ShortFormat)
                day: root.today.getDate()
                weekdayColor: colors.dateWeekday
                textColor: colors.foreground
                monthOpacity: type.tertiary
                dayOpacity: type.emphasis
            }
        }
    }
}
