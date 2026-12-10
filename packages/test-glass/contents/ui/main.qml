import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import "components"

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    WidgetActions { id: commonActions }

    Plasmoid.contextualActions: commonActions.list
    preferredRepresentation: fullRepresentation

    MacOSColors {
        id: colors
        styleMode: plasmoid.configuration.styleMode
        autoStyle: plasmoid.configuration.autoStyle
        appearance: plasmoid.configuration.appearance
    }

    fullRepresentation: Item {
        Layout.preferredWidth:  width  > 0 ? width  : 200
        Layout.preferredHeight: height > 0 ? height : 200
        Layout.minimumWidth: 120
        Layout.minimumHeight: 120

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

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 4

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "Liquid glASS"
                color: colors.foreground
                font.pixelSize: 28
                font.weight: Font.DemiBold
            }
        }
    }
}
