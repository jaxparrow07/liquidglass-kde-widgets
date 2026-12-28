import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import "components"
import "widget"

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    WidgetActions { id: commonActions }

    PlasmaCore.Action {
        id: refreshAction
        text: i18n("Refresh")
        icon.name: "view-refresh"
        onTriggered: weatherData.forceRefresh()
    }

    Plasmoid.contextualActions: [refreshAction].concat(commonActions.list)
    preferredRepresentation: fullRepresentation

    MacOSColors {
        id: colors
        styleMode: plasmoid.configuration.styleMode
        autoStyle: plasmoid.configuration.autoStyle
        dimInactive: plasmoid.configuration.dimInactive
        appearance: plasmoid.configuration.appearance
        weatherGradientCategory: weatherData.gradientCategory
    }

    FontLoader { id: sfRegular; source: Qt.resolvedUrl("../fonts/sf_pro_display_regular.otf") }
    FontLoader { id: sfMedium;  source: Qt.resolvedUrl("../fonts/sf_pro_display_medium.otf") }
    FontLoader { id: sfBold;    source: Qt.resolvedUrl("../fonts/sf_pro_display_bold.otf") }

    WeatherData {
        id: weatherData
        location: plasmoid.configuration.location
        configLatitude: plasmoid.configuration.latitude
        configLongitude: plasmoid.configuration.longitude
        temperatureUnit: plasmoid.configuration.temperatureUnit
    }

    fullRepresentation: Item {
        id: full

        Layout.preferredWidth:  full.width  > 0 ? full.width  : 300
        Layout.preferredHeight: full.height > 0 ? full.height : 300
        Layout.minimumWidth: 160
        Layout.minimumHeight: 160

        readonly property real _minSide: Math.min(width, height)
        readonly property bool isWide: width >= height * 2
        readonly property bool isSmall: !isWide && _minSide < 350
        readonly property bool isBig: !isSmall && !isWide

        readonly property real labelSize: Math.max(10, Math.round(Math.min(full.height, 350) * 0.065))
        readonly property real bigLabelSize: Math.max(10, Math.round(Math.min(Math.min(full.height, full.width / 2), 350) * 0.065))

        // One scale (MacOSType) per text size: the small layout's own, the big
        // and wide layouts' (sized from their text size), and the wide
        // layout's temperature, which is sized from labelSize.
        MacOSType { id: smallType;  family: sfRegular.name; base: full.labelSize; compact: true }
        MacOSType { id: bigType;    family: sfRegular.name; base: bigLayout._t }
        MacOSType { id: wideType;   family: sfRegular.name; base: wideLayout._text }
        MacOSType { id: wideFigure; family: sfRegular.name; base: full.labelSize }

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
            solidColor: colors.isSolid ? colors.weatherGradientTop : colors.solidBackground
            solidColorBottom: colors.isSolid ? colors.weatherGradientBottom : "transparent"
            solidHalo: colors.isSolid ? colors.weatherHalo : "transparent"
        }

        // Everything below is content: it dims while a window has focus (DimLayer).
        DimLayer {
            styleColors: colors
            // ── Small Layout ─────────────────────────────────────────────
            Item {
                id: smallLayout
                visible: full.isSmall
                anchors.fill: parent
                anchors.margins: Math.round(full.height * 0.09)

                Row {
                    id: smallCity
                    anchors.top: parent.top
                    anchors.left: parent.left
                    spacing: Math.round(full.labelSize * 0.25)

                    Text {
                        text: weatherData.cityName || weatherData.location
                        color: colors.weatherForeground
                        font: smallType.title
                        // Stops short of the weather icon at the top right.
                        elide: Text.ElideRight
                        width: Math.min(implicitWidth, smallLayout.width - smallIcon.width
                                        - Math.round(full.labelSize * 1.1))
                    }

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(full.labelSize * 0.85)
                        height: width
                        source: Qt.resolvedUrl("icons/location.png")
                        smooth: true
                        mipmap: true
                    }
                }

                Text {
                    id: smallTemp
                    anchors.top: smallCity.bottom
                    anchors.left: parent.left
                    text: weatherData.currentTemp + "°"
                    color: colors.weatherForeground
                    font: smallType.hero
                }

                WeatherIcon {
                    id: smallIcon
                    anchors.top: parent.top
                    anchors.right: parent.right
                    iconName: weatherData.iconNameForCode(weatherData.weatherCode, weatherData.isNight)
                    iconSet: colors.weatherIconSet
                    iconSize: full.labelSize * 3
                }

                Column {
                    id: smallHighLow
                    anchors.top: smallIcon.bottom
                    anchors.topMargin: Math.round(full.labelSize * 0.3)
                    anchors.right: parent.right
                    spacing: Math.round(full.labelSize * 0.15)

                    Row {
                        spacing: Math.round(full.labelSize * 0.15)
                        Text {
                            text: "↑"
                            color: colors.weatherForeground
                            font: smallType.micro
                        }
                        Text {
                            text: weatherData.highTemp + "°"
                            color: colors.weatherForeground
                            font: smallType.stat
                        }
                    }
                    Row {
                        spacing: Math.round(full.labelSize * 0.15)
                        Text {
                            text: "↓"
                            color: colors.weatherForeground
                            opacity: smallType.secondary
                            font: smallType.micro
                        }
                        Text {
                            text: weatherData.lowTemp + "°"
                            color: colors.weatherForeground
                            opacity: smallType.secondary
                            font: smallType.stat
                        }
                    }
                }

                Column {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom

                    readonly property real _infoSize: Math.round(full.labelSize * 1.0)

                    spacing: 0

                    Text {
                        text: i18n("Precipitation")
                        color: colors.weatherForeground
                        font: smallType.headline
                    }
                    Text {
                        text: weatherData.precipitationSummary
                        color: colors.weatherForeground
                        opacity: smallType.tertiary
                        font: smallType.body
                        visible: weatherData.precipitationSummary !== ""
                    }

                    Item { width: 1; height: Math.round(full.labelSize * 0.35) }

                    Text {
                        text: i18n("Wind")
                        color: colors.weatherForeground
                        font: smallType.headline
                    }
                    Text {
                        text: weatherData.windSpeed + " " + weatherData.windUnit + " " + weatherData.windDirection
                        color: colors.weatherForeground
                        opacity: smallType.tertiary
                        font: smallType.body
                    }
                }
            }

            // ── Big Layout ───────────────────────────────────────────────
            // Sized from one text size, not from the height, so a taller widget
            // keeps every element at the same size and only gains room: spacing
            // first, then four more forecast days once it is 1.5x as tall as it
            // is wide.
            Item {
                id: bigLayout
                visible: full.isBig
                anchors.fill: parent
                anchors.margins: Math.round(full._minSide * 0.06)

                readonly property bool tall: full.height >= full.width * 1.5
                readonly property int days: tall ? 9 : 5

                // Natural sizes. All the text is one size; hierarchy is weight
                // and colour. The temperature and the header icon are the
                // exceptions.
                readonly property real _t0: Math.round(full.bigLabelSize * 1.0)
                // The city name is the largest text: 1.25x the rest.
                readonly property real _city0: Math.round(_t0 * 1.25)
                readonly property real _temp0: full.bigLabelSize * 3.1
                readonly property real _icon0: full.bigLabelSize * 3
                readonly property real _topH0: Math.max(_city0 * 1.3 + _temp0 * 1.1,
                                                        _icon0 + _t0 * 0.3 + 2 * _t0 * 1.25)
                readonly property real _hourlyH0: _t0 * 2.1 + 2 * _t0 * 1.25 + 2 * _t0 * 0.3
                readonly property real _needed: _topH0 + _hourlyH0 + 4 * _t0 * 0.6 + 2
                                                + days * _t0 * 1.9
                // Scales everything down together if even the tightest layout
                // doesn't fit; 1 for any widget that has the room.
                readonly property real _fit: Math.min(1, height / _needed)

                readonly property real _t: Math.max(9, Math.floor(_t0 * _fit))
                readonly property real _city: Math.max(11, Math.floor(_city0 * _fit))
                readonly property real _temp: Math.round(_temp0 * _fit)
                readonly property real _icon: Math.round(_icon0 * _fit)
                readonly property real _hourlyIcon: Math.round(_t * 2.1)
                readonly property real _dailyIcon: Math.round(_t * 1.8)
                readonly property real _topH: _topH0 * _fit
                readonly property real _hourlyH: _hourlyH0 * _fit

                // What is left goes to the forecast rows (up to a limit), then to
                // the gaps between the blocks.
                readonly property real _gapMin: _t * 0.6
                readonly property real _free: height - _topH - _hourlyH - 2 - 4 * _gapMin
                readonly property real _pitch: Math.max(_t * 1.9, Math.min(_t * 3.0, _free / days))
                readonly property real _gap: Math.max(_gapMin,
                    (height - _topH - _hourlyH - 2 - days * _pitch) / 4)

                Item {
                    id: bigTop
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: bigLayout._topH

                    Column {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        spacing: 0

                        Text {
                            text: weatherData.cityName || weatherData.location
                            color: colors.weatherForeground
                            font: bigType.title
                        }

                        Text {
                            text: weatherData.currentTemp + "°"
                            color: colors.weatherForeground
                            font: bigType.hero
                        }
                    }

                    Column {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        spacing: Math.round(bigLayout._t * 0.3)

                        WeatherIcon {
                            anchors.right: parent.right
                            iconName: weatherData.iconNameForCode(weatherData.weatherCode, weatherData.isNight)
                            iconSet: colors.weatherIconSet
                            iconSize: bigLayout._icon
                        }

                        Text {
                            anchors.right: parent.right
                            text: weatherData.condition
                            color: colors.weatherForeground
                            opacity: bigType.emphasis
                            font: bigType.label
                        }

                        Text {
                            anchors.right: parent.right
                            text: "H:" + weatherData.highTemp + "°  L:" + weatherData.lowTemp + "°"
                            color: colors.weatherForeground
                            opacity: bigType.secondary
                            font: bigType.label
                        }
                    }
                }

                Rectangle {
                    id: sep1
                    anchors.top: bigTop.bottom
                    anchors.topMargin: bigLayout._gap
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: colors.weatherSeparator
                }

                HourlyForecast {
                    id: bigHourly
                    anchors.top: sep1.bottom
                    anchors.topMargin: bigLayout._gap
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: bigLayout._hourlyH
                    slots: weatherData.hourlySlots
                    iconSet: colors.weatherIconSet
                    textColor: colors.weatherForeground
                    secondaryTextColor: colors.weatherForeground
                    secondaryOpacity: bigType.secondary
                    bodyFont: bigType.body
                    iconPx: bigLayout._hourlyIcon
                    gapPx: Math.round(bigLayout._t * 0.3)
                }

                Rectangle {
                    id: sep2
                    anchors.top: bigHourly.bottom
                    anchors.topMargin: bigLayout._gap
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: colors.weatherSeparator
                }

                DailyForecast {
                    anchors.top: sep2.bottom
                    anchors.topMargin: bigLayout._gap
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: bigLayout.days * bigLayout._pitch
                    rowSpacing: 0
                    days: bigLayout.tall ? weatherData.dailyForecastLong : weatherData.dailyForecast
                    overallLow: bigLayout.tall ? weatherData.overallLowLong : weatherData.overallLow
                    overallHigh: bigLayout.tall ? weatherData.overallHighLong : weatherData.overallHigh
                    iconSet: colors.weatherIconSet
                    textColor: colors.weatherForeground
                    secondaryColor: colors.weatherForeground
                    secondaryOpacity: bigType.secondary
                    rangeBarBg: colors.weatherRangeBarBg
                    rangeBarFill: colors.weatherRangeBarFill
                    bodyFont: bigType.body
                    labelFont: bigType.label
                    iconPx: bigLayout._dailyIcon
                    iconNameForCode: function(code, night) { return weatherData.iconNameForCode(code, night) }
                }
            }

            // ── Wide Layout ──────────────────────────────────────────────
            Column {
                id: wideLayout
                visible: full.isWide
                anchors.fill: parent
                anchors.margins: Math.round(full.height * 0.09)
                spacing: 0

                // One text size for everything in this layout (the temperature
                // and the icon aside); the hierarchy is weight and colour.
                readonly property real _text: Math.max(11, Math.round(full.labelSize * 0.95))

                Item {
                    id: wideTop
                    width: parent.width
                    Layout.fillWidth: true
                    height: parent.height * 0.50

                    Column {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        spacing: 0

                        Text {
                            text: weatherData.cityName || weatherData.location
                            color: colors.weatherForeground
                            font: wideType.title
                        }

                        Text {
                            text: weatherData.currentTemp + "°"
                            color: colors.weatherForeground
                            font: wideFigure.hero
                        }
                    }

                    Column {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        spacing: Math.round(full.labelSize * 0.3)

                        WeatherIcon {
                            anchors.right: parent.right
                            iconName: weatherData.iconNameForCode(weatherData.weatherCode, weatherData.isNight)
                            iconSet: colors.weatherIconSet
                            iconSize: full.labelSize * 3
                        }

                        Text {
                            anchors.right: parent.right
                            text: weatherData.condition
                            color: colors.weatherForeground
                            opacity: wideType.emphasis
                            font: wideType.label
                        }

                        Text {
                            anchors.right: parent.right
                            text: "H:" + weatherData.highTemp + "°  L:" + weatherData.lowTemp + "°"
                            color: colors.weatherForeground
                            opacity: wideType.secondary
                            font: wideType.label
                        }
                    }
                }

                HourlyForecast {
                    width: parent.width
                    height: parent.height - wideTop.height
                    slots: weatherData.hourlySlots
                    iconSet: colors.weatherIconSet
                    textColor: colors.weatherForeground
                    secondaryTextColor: colors.weatherForeground
                    secondaryOpacity: wideType.secondary
                    bodyFont: wideType.body
                }
            }

            MacSpinner {
                anchors.centerIn: parent
                width: Math.round(full._minSide * 0.14)
                height: width
                running: weatherData.isLoading && weatherData.currentTemp === "--"
                visible: running
                z: 5
            }

            MouseArea {
                anchors.fill: parent
                z: 10
                acceptedButtons: Qt.LeftButton
                propagateComposedEvents: true
                onClicked: {
                    weatherData.forceRefresh()
                    mouse.accepted = false
                }
            }
        }
    }
}
