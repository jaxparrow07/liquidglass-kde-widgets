import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import "components"
import "widget"

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    WidgetActions { id: commonActions }

    // Runs a shell command and discards the result.
    P5Support.DataSource {
        id: launcher
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => disconnectSource(source)
        function run(cmd) { connectSource(cmd) }
    }

    function openCalendar() {
        launcher.run("kstart --application org.kde.merkuro.calendar || kstart --application org.kde.korganizer")
    }

    PlasmaCore.Action {
        id: openCalendarAction
        text: i18n("Open Calendar")
        icon.name: "view-calendar"
        onTriggered: root.openCalendar()
    }
    PlasmaCore.Action {
        id: newEventAction
        text: i18n("New Event…")
        icon.name: "appointment-new"
        // Starts KOrganizer if needed, waits for its D-Bus name, then opens the editor.
        onTriggered: launcher.run("sh -c 'dbus-send --session --dest=org.freedesktop.DBus --print-reply --type=method_call /org/freedesktop/DBus org.freedesktop.DBus.NameHasOwner string:org.kde.korganizer | grep -q true || { kstart --application org.kde.korganizer; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do sleep 1; dbus-send --session --dest=org.freedesktop.DBus --print-reply --type=method_call /org/freedesktop/DBus org.freedesktop.DBus.NameHasOwner string:org.kde.korganizer | grep -q true && break; done; }; dbus-send --session --type=method_call --dest=org.kde.korganizer /Calendar org.kde.Korganizer.Calendar.openEventEditor'")
    }
    PlasmaCore.Action {
        id: manageCalendarsAction
        text: i18n("Manage Calendars…")
        icon.name: "configure"
        onTriggered: launcher.run("kstart --application org.kde.akonadi.configdialog")
    }
    Plasmoid.contextualActions: [openCalendarAction, newEventAction, manageCalendarsAction].concat(commonActions.list)

    MacOSColors {
        id: colors
        styleMode: plasmoid.configuration.styleMode
        autoStyle: plasmoid.configuration.autoStyle
        dimInactive: plasmoid.configuration.dimInactive
        appearance: plasmoid.configuration.appearance
    }

    // Bundled, so SF Pro needn't be installed. Qt picks the weight's file by family.
    FontLoader { id: sfRegular; source: Qt.resolvedUrl("../fonts/sf_pro_display_regular.otf") }
    FontLoader { source: Qt.resolvedUrl("../fonts/sf_pro_display_medium.otf") }
    FontLoader { source: Qt.resolvedUrl("../fonts/sf_pro_display_bold.otf") }
    FontLoader { id: sfHeader; source: Qt.resolvedUrl("../fonts/sf_pro_clock.ttf") }

    // Set by the face: only the timeline draws the current time.
    property bool showsTimeline: false

    EventSource {
        id: events
        enabledPlugins: plasmoid.configuration.enabledCalendarPlugins
        useHelper: plasmoid.configuration.useAkonadiHelper
        minuteTicks: root.showsTimeline
        // The line would otherwise be up to a minute behind when it appears.
        onMinuteTicksChanged: if (minuteTicks) refresh()
    }

    fullRepresentation: Item {
        id: full
        Layout.preferredWidth:  full.width  > 0 ? full.width  : 352
        Layout.preferredHeight: full.height > 0 ? full.height : 160
        Layout.minimumWidth: 160
        Layout.minimumHeight: 160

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
            UpNextFace {
                id: upNext
                anchors.fill: parent
                source: events
                styleColors: colors
                family: sfRegular.name
                headerFamily: sfHeader.name
            }
        }
        Binding { target: root; property: "showsTimeline"; value: upNext.layout === "timeline" }
    }
}
