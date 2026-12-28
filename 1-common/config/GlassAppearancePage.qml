// Shared, tabbed "Appearance" config page for every Liquid Glass widget.
//
// Canonical copy lives in 1-common/config/ and is symlinked into each
// package's contents/ui/config/ next to the ConfigAppearance.qml that uses
// it (QML resolves the type from that directory). SliderField.qml must be
// symlinked alongside it.
//
// Tabs:
//   Style              - the everyday settings (style, appearance, shape)
//                        plus any widget-specific `styleExtras`
//   Glass              - material preset and tint; the other values of the
//                        glass body sit behind "Advanced"
//   Edge               - the bevel's width and its highlight
//   Blur & performance - blur algorithm + radius, realtime capture
//
// All tabs share a live preview (GlassPreview.qml, symlinked next to this
// file) that follows the fields before Apply.
//
// Every control stays instantiated (tabs only toggle visibility), so all
// `cfg_*` aliases keep working and Apply saves every tab at once.
//
// Variants (analog clocks, glass-text clock) use this as their root type:
//   GlassAppearancePage {
//       property alias cfg_myKey: myCheck.checked
//       styleExtras: [ CheckBox { id: myCheck; Kirigami.FormData.label: ... } ]
//       serializeExtras: (o) => { o.mk = myCheck.checked }
//       deserializeExtras: (o) => { if (o.mk !== undefined) myCheck.checked = o.mk }
//   }

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCMUtils
import org.kde.plasma.plasmoid

KCMUtils.SimpleKCM {
    id: root

    // ── Config bindings ───────────────────────────────────────────────────
    // Keys a widget doesn't define are simply never read or written by the
    // config dialog, so these are safe for every package.
    property alias cfg_styleMode: styleCombo.currentIndex
    property alias cfg_autoStyle: autoStyleCheck.checked
    property alias cfg_dimInactive: dimCheck.checked
    property alias cfg_styleFadeMs: fadeField.value
    property alias cfg_appearance: appearanceCombo.currentIndex
    property alias cfg_cornerRadius: radiusField.value
    property alias cfg_roundnessX10: roundnessField.value
    property alias cfg_tintAlphaPct: tintField.value
    property alias cfg_refractThickness: thicknessField.value
    property alias cfg_refractIORx100: iorField.value
    property alias cfg_refractScale: scaleField.value
    property alias cfg_chromaStrengthPct: chromaField.value
    property alias cfg_specStrengthPct: specField.value
    property alias cfg_rimDepthPct: rimDepthField.value
    property alias cfg_vibrancyPct: vibrancyField.value
    property alias cfg_highlightStyle: highlightField.currentIndex
    property alias cfg_highlightWidthPct: highlightWidthField.value
    property alias cfg_blurAlgorithm: blurAlgorithmCombo.currentIndex
    property alias cfg_blurRadiusPx: blurRadiusField.value
    property alias cfg_realtimeRefraction: realtimeCheck.checked

    // Per-widget defaults, injected by the config dialog. The fallbacks
    // match the main.xml values (the macOS preset). The blur Reset button uses them.
    property int cfg_tintAlphaPctDefault: 10
    property int cfg_refractThicknessDefault: 29
    property int cfg_refractIORx100Default: 205
    property int cfg_refractScaleDefault: 130
    property int cfg_chromaStrengthPctDefault: 55
    property int cfg_specStrengthPctDefault: 65
    property int cfg_rimDepthPctDefault: 50
    property int cfg_vibrancyPctDefault: 35
    property int cfg_highlightStyleDefault: 0
    property int cfg_highlightWidthPctDefault: 100
    property int cfg_blurAlgorithmDefault: 0
    property int cfg_blurRadiusPxDefault: 6
    property bool cfg_realtimeRefractionDefault: false
    property bool cfg_autoStyleDefault: true
    property bool cfg_dimInactiveDefault: true
    // Written by the widget (GlassPreviewSync.qml) for the preview; not a
    // setting, so nothing on the page changes it.
    property string cfg_glassPreviewState: ""
    // Read live as well: the widget writes it again as the dialog opens,
    // which can be after this page has loaded.
    readonly property string _previewState: {
        try {
            const live = Plasmoid.configuration.glassPreviewState
            return live ? live : cfg_glassPreviewState
        } catch (e) {
            return cfg_glassPreviewState
        }
    }

    // ── Variant hooks ─────────────────────────────────────────────────────
    // Widgets without these settings (e.g. the glass-text clock) hide them.
    property bool showShape: true
    property bool showTint: true
    // Glass glyphs are too thin for a wider highlight.
    property bool showHighlightWidth: !previewText
    // False for widgets that don't offer automatic Glass/Solid switching.
    property bool showAutoStyle: true
    // False for widgets that never dim while a window has focus.
    property bool showDim: true
    // False for widgets that switch style without a StyleFade.
    property bool showFade: true
    // Whether the glass backdrop is in use; analog clocks also use it in
    // Solid style unless the background is fully opaque.
    property bool glassBackdropActive: styleCombo.currentIndex === 0 || autoStyleCheck.checked
    // The glass-text clock previews glass glyphs instead of a squircle.
    property bool previewText: false
    // Extra inputs of that preview (see GlassPreview.textConfig).
    property var previewTextConfig: ({})
    // Which widget this page belongs to ("music", "calendar", ...), from the
    // page's own location: installed widgets live in a folder named after
    // their id (".../com.jaxparrow07.macoswidgets.music/contents/..."), the
    // repo in packages/<name>/. Plasmoid.pluginName isn't reliably available
    // in the settings window, so it is only a fallback.
    function _widgetName() {
        const url = String(Qt.resolvedUrl("."))
        let m = url.match(/macoswidgets\.([^\/]+)\/contents\//)
        if (!m) m = url.match(/\/packages\/([^\/]+)\/contents\//)
        if (m) return m[1]
        let id = ""
        try { id = String(Plasmoid.pluginName || "") } catch (e) {}
        return id.slice(id.lastIndexOf(".") + 1)
    }

    // Shapes the preview offers (GlassPreview.shapes), first one shown first.
    // Every widget gets both; it starts on the one it is added as.
    property var previewShapes: {
        const name = _widgetName()
        const wideFirst = previewText || name === "music" || name === "photos"
        return wideFirst ? ["rectangle", "square"] : ["square", "rectangle"]
    }
    // Extra controls appended to the Style tab's form.
    property list<Item> styleExtras
    // Copy/paste style support for the extras.
    property var serializeExtras: (o) => {}
    property var deserializeExtras: (o) => {}

    // ── Material presets ──────────────────────────────────────────────────
    // A preset is nothing but a set of slider values, and it isn't stored: the
    // combo shows whichever preset the current values match, else "Custom".
    // So it can't disagree with a hand-tuned or pasted style. The macOS
    // preset is the default: every main.xml has its values, so change both
    // together. Regular differs in two widgets (regularOverrides).
    // Order matches the combo.
    readonly property var _presets: [
        // Tuned by eye against the macOS 27 widgets: less tint, more colour
        // fringing and vibrancy than Regular, and a light blur.
        { tint: 10, thickness: 29, scale: 130, ior: 205, chroma: 55,
          spec: 65, rim: 50, vibrancy: 35, blur: 6,
          light: 0, width: 100 },
        { tint: 25, thickness: 29, scale: 130, ior: 205, chroma: 29,
          spec: 65, rim: 50, vibrancy: 25, blur: 2,
          light: 0, width: 100 },
        // The default before macOS: Clear with a soft blur.
        Object.assign({ tint: 15, thickness: 29, scale: 130, ior: 205, chroma: 29,
          spec: 65, rim: 50, vibrancy: 25, blur: 12,
          light: 0, width: 100 }, regularOverrides),
        // The look before macOS 27: an edge that mirrors the middle of the
        // glass, plain colours and a highlight that follows the cursor.
        { tint: 15, thickness: 29, scale: 300, ior: 205, chroma: 29,
          spec: 65, rim: 50, vibrancy: 0, blur: 12,
          light: 1, width: 100 },
        { tint: 55, thickness: 22, scale: 80, ior: 150, chroma: 8,
          spec: 20, rim: 65, vibrancy: 45, blur: 28,
          light: 0, width: 100 },
        { tint: 24, thickness: 24, scale: 90, ior: 150, chroma: 12,
          spec: 70, rim: 60, vibrancy: 55, blur: 32,
          light: 0, width: 100 }
    ]
    // What the Reset buttons go back to.
    readonly property int _defaultPreset: 0
    // Music's Regular blurs more, under the lyrics; the glass-text clock's not at
    // all, with a thinner edge, to suit its strokes.
    readonly property var regularOverrides: previewText ? { thickness: 20, blur: 0 }
        : _widgetName() === "music" ? { blur: 30 } : ({})

    readonly property var _presetFields: ({
        tint: tintField, thickness: thicknessField, scale: scaleField,
        ior: iorField, chroma: chromaField, spec: specField,
        rim: rimDepthField, vibrancy: vibrancyField, blur: blurRadiusField,
        light: highlightField, width: highlightWidthField
    })

    // Widgets without a setting ignore that part of a preset.
    function _presetKeys() {
        return Object.keys(_presetFields).filter(k => (showTint || k !== "tint")
            && (showHighlightWidth || k !== "width"))
    }

    readonly property int _presetIndex: {
        const keys = _presetKeys()
        for (let i = 0; i < _presets.length; i++)
            if (keys.every(k => _presetFields[k].value === _presets[i][k])) return i
        return _presets.length  // Custom
    }

    // `only`: the keys to apply, instead of all of them.
    function _applyPreset(index, only) {
        const keys = _presetKeys().filter(k => !only || only.indexOf(k) >= 0)
        for (let i = 0; i < keys.length; i++)
            _presetFields[keys[i]].value = _presets[index][keys[i]]
    }

    Component.onCompleted: {
        for (let i = 0; i < styleExtras.length; i++)
            styleExtras[i].parent = styleForm
    }

    // ── Copy / paste style ────────────────────────────────────────────────
    function _serialize() {
        const o = {
            s: styleCombo.currentIndex,
            as: autoStyleCheck.checked,
            di: dimCheck.checked,
            a: appearanceCombo.currentIndex,
            cr: radiusField.value,
            rn: roundnessField.value,
            ta: tintField.value,
            rt: thicknessField.value,
            ri: iorField.value,
            rs: scaleField.value,
            ca: chromaField.value,
            ss: specField.value,
            rd: rimDepthField.value,
            vb: vibrancyField.value,
            hs: highlightField.value,
            hw: highlightWidthField.value,
            ba: blurAlgorithmCombo.currentIndex,
            br: blurRadiusField.value,
            rr: realtimeCheck.checked,
            fd: fadeField.value
        }
        serializeExtras(o)
        return JSON.stringify(o)
    }

    function _deserialize(text) {
        try {
            const o = JSON.parse(text)
            if (o.s  !== undefined) styleCombo.currentIndex = o.s
            if (showAutoStyle && o.as !== undefined) autoStyleCheck.checked = o.as
            if (showDim && o.di !== undefined) dimCheck.checked = o.di
            if (o.a  !== undefined) appearanceCombo.currentIndex = o.a
            if (o.cr !== undefined) radiusField.value = o.cr
            if (o.rn !== undefined) roundnessField.value = o.rn
            if (o.ta !== undefined) tintField.value = o.ta
            if (o.rt !== undefined) thicknessField.value = o.rt
            if (o.ri !== undefined) iorField.value = o.ri
            if (o.rs !== undefined) scaleField.value = o.rs
            if (o.ca !== undefined) chromaField.value = o.ca
            if (o.ss !== undefined) specField.value = o.ss
            if (o.rd !== undefined) rimDepthField.value = o.rd
            if (o.vb !== undefined) vibrancyField.value = o.vb
            if (o.hs !== undefined) highlightField.value = o.hs
            if (o.hw !== undefined) highlightWidthField.value = o.hw
            if (o.ba !== undefined) blurAlgorithmCombo.currentIndex = o.ba
            else if (o.blurAlgorithm !== undefined) blurAlgorithmCombo.currentIndex = o.blurAlgorithm
            if (o.br !== undefined) blurRadiusField.value = o.br
            if (o.rr !== undefined) realtimeCheck.checked = o.rr
            if (o.fd !== undefined) fadeField.value = o.fd
            deserializeExtras(o)
            _showStatus(i18n("Style applied. Press Apply to keep it."))
        } catch (e) {
            _showStatus(i18n("The clipboard doesn't contain a copied style."))
        }
    }

    function _showStatus(text) {
        pasteStatus.text = text
        pasteStatus.visible = true
        statusTimer.restart()
    }

    Timer {
        id: statusTimer
        interval: 4000
        onTriggered: pasteStatus.visible = false
    }

    QQC2.TextField {
        id: clipboardBridge
        visible: false
    }

    // ── Tabs ──────────────────────────────────────────────────────────────
    // Tabs run edge to edge, like other KDE tabbed settings pages.
    // Through a Binding: Frameworks 6.0 doesn't have the property, and only warns.
    Binding { target: root; property: "headerPaddingEnabled"; value: false }
    header: QQC2.TabBar {
        id: tabBar
        objectName: "configTabBar"
        QQC2.TabButton { text: i18n("Style") }
        QQC2.TabButton { text: i18n("Glass") }
        QQC2.TabButton { text: i18n("Edge") }
        QQC2.TabButton { text: i18n("Blur & performance") }
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        // ── Live preview (every tab) ─────────────────────────────────────
        GlassPreview {
            id: glassPreview
            Layout.fillWidth: true
            textMode: root.previewText
            textConfig: root.previewTextConfig
            shapes: root.previewShapes
            solid: !root.glassBackdropActive
            styleMode: styleCombo.currentIndex
            autoStyle: root.showAutoStyle && autoStyleCheck.checked
            dimInactive: root.showDim && dimCheck.checked
            highlightStyle: highlightField.value
            highlightWidth: highlightWidthField.value / 100
            appearance: appearanceCombo.currentIndex
            cornerRadius: radiusField.value
            roundness: roundnessField.value / 10
            refractThickness: thicknessField.value
            refractIOR: iorField.value / 100
            refractScale: scaleField.value
            tintAlpha: root.showTint ? tintField.value / 100 : 0
            chromaStrength: chromaField.value / 100
            specStrength: specField.value / 100
            rimDepth: rimDepthField.value / 100
            vibrancy: vibrancyField.value / 100
            blurRadius: blurRadiusField.value
            blurAlgorithm: blurAlgorithmCombo.currentIndex
            realtimeRefraction: realtimeCheck.checked
            blurOnly: tabBar.currentIndex === 3 && blurOnlyCheck.checked
            // The Out of focus switch belongs with the style settings; the
            // other tabs show the glass alone, as Glass.
            focusDemo: tabBar.currentIndex === 0
            styleFadeMs: fadeField.value
            widgetState: root._previewState
        }

        // ── Style ─────────────────────────────────────────────────────────
        Kirigami.FormLayout {
            id: styleForm
            Layout.fillWidth: true
            visible: tabBar.currentIndex === 0
            twinFormLayouts: [shareForm, glassForm, blurForm, edgeForm]

            QQC2.ComboBox {
                id: styleCombo
                Kirigami.FormData.label: i18n("Style:")
                model: [i18n("Glass"), i18n("Solid")]
                enabled: !autoStyleCheck.checked
            }

            QQC2.CheckBox {
                id: autoStyleCheck
                visible: root.showAutoStyle
                text: i18n("Switch automatically")
            }

            QQC2.Label {
                Layout.fillWidth: true
                visible: autoStyleCheck.checked
                wrapMode: Text.WordWrap
                opacity: 0.7
                text: i18n("Solid when the desktop is focused, Glass when a window is focused.")
            }

            QQC2.CheckBox {
                id: dimCheck
                visible: root.showDim
                text: i18n("Dim when a window is focused")
            }

            QQC2.Label {
                Layout.fillWidth: true
                visible: root.showDim && dimCheck.checked
                wrapMode: Text.WordWrap
                opacity: 0.7
                text: i18n("Content fades and moving parts stop while a window is focused, as on macOS.")
            }

            // Collapsed every time the dialog opens.
            QQC2.Button {
                id: advancedButton
                visible: root.showFade && autoStyleCheck.checked
                flat: true
                checkable: true
                icon.name: checked ? "arrow-down" : "arrow-right"
                text: i18n("Advanced")
            }

            SliderField {
                id: fadeField
                Kirigami.FormData.label: i18n("Automatic switch fade:")
                visible: advancedButton.visible && advancedButton.checked
                from: 0; to: 600; stepSize: 50
                format: (v) => v === 0 ? i18n("Off") : i18nc("milliseconds", "%1 ms", v)
            }

            QQC2.ComboBox {
                id: appearanceCombo
                Kirigami.FormData.label: i18n("Appearance:")
                model: [i18n("Dark"), i18n("Light"), i18n("Follow system")]
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Shape")
                visible: root.showShape
            }

            SliderField {
                id: radiusField
                Kirigami.FormData.label: i18n("Corner radius:")
                visible: root.showShape
                from: 0; to: 200
                format: (v) => i18nc("pixels", "%1 px", v)
            }

            SliderField {
                id: roundnessField
                Kirigami.FormData.label: i18n("Corner smoothness:")
                visible: root.showShape
                from: 20; to: 100
                format: (v) => (v / 10).toFixed(1)
            }

            // styleExtras are reparented here, after this point.
        }

        // Kept in its own form (twinned for label alignment) so widget
        // extras land above it.
        Kirigami.FormLayout {
            id: shareForm
            Layout.fillWidth: true
            visible: tabBar.currentIndex === 0
            twinFormLayouts: [styleForm, glassForm, blurForm, edgeForm]

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Share")
            }

            RowLayout {
                Kirigami.FormData.label: i18n("Style preset:")
                spacing: Kirigami.Units.smallSpacing

                QQC2.Button {
                    icon.name: "edit-copy"
                    text: i18n("Copy style")
                    onClicked: {
                        clipboardBridge.text = root._serialize()
                        clipboardBridge.selectAll()
                        clipboardBridge.copy()
                        root._showStatus(i18n("Copied. Paste it into another Liquid Glass widget."))
                    }
                }

                QQC2.Button {
                    icon.name: "edit-paste"
                    text: i18n("Paste style")
                    onClicked: {
                        clipboardBridge.text = ""
                        clipboardBridge.paste()
                        root._deserialize(clipboardBridge.text)
                    }
                }
            }

            QQC2.Label {
                id: pasteStatus
                visible: false
                Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                wrapMode: Text.WordWrap
                font.italic: true
                opacity: 0.75
            }
        }

        // ── Glass ─────────────────────────────────────────────────────────
        ColumnLayout {
            visible: tabBar.currentIndex === 1
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: !root.glassBackdropActive
                type: Kirigami.MessageType.Information
                text: i18n("These settings only apply to the Glass style.")
            }

            Kirigami.FormLayout {
                id: glassForm
                Layout.fillWidth: true
                enabled: root.glassBackdropActive
                // Shared label column across tabs, so fields don't jump on switch.
                twinFormLayouts: [styleForm, shareForm, blurForm, edgeForm]

                QQC2.ComboBox {
                    id: presetCombo
                    Kirigami.FormData.label: i18n("Material Presets:")
                    model: [i18nc("glass preset", "macOS"), i18nc("glass preset", "Clear"),
                            i18nc("glass preset", "Regular"), i18nc("glass preset", "Classic"),
                            i18nc("glass preset", "Tinted"), i18nc("glass preset", "Frosted"),
                            i18nc("glass preset", "Custom")]
                    currentIndex: root._presetIndex
                    onActivated: (index) => {
                        if (index < root._presets.length) root._applyPreset(index)
                        // Choosing sets currentIndex directly; follow the values
                        // again ("Custom" just snaps back to what they match).
                        currentIndex = Qt.binding(() => root._presetIndex)
                    }
                }

                SliderField {
                    id: tintField
                    Kirigami.FormData.label: i18n("Glass tint:")
                    visible: root.showTint
                    from: 0; to: 100
                    format: (v) => i18nc("percentage", "%1%", v)
                }

                // Open every time the dialog opens; the user can fold it away.
                QQC2.Button {
                    id: glassAdvancedButton
                    flat: true
                    checkable: true
                    checked: true
                    icon.name: checked ? "arrow-down" : "arrow-right"
                    text: i18n("Advanced")
                }

                SliderField {
                    id: scaleField
                    visible: glassAdvancedButton.checked
                    Kirigami.FormData.label: i18n("Refraction strength:")
                    from: 0; to: 300; stepSize: 5
                    format: (v) => i18nc("percentage", "%1%", v)
                }

                SliderField {
                    id: iorField
                    visible: glassAdvancedButton.checked
                    Kirigami.FormData.label: i18n("Refraction index:")
                    from: 100; to: 400; stepSize: 5
                    format: (v) => (v / 100).toFixed(2)
                }

                SliderField {
                    id: chromaField
                    visible: glassAdvancedButton.checked
                    Kirigami.FormData.label: i18n("Color fringing:")
                    from: 0; to: 100
                    format: (v) => i18nc("percentage", "%1%", v)
                }

                SliderField {
                    id: vibrancyField
                    visible: glassAdvancedButton.checked
                    Kirigami.FormData.label: i18n("Vibrancy:")
                    from: 0; to: 100; stepSize: 5
                    format: (v) => i18nc("percentage", "%1%", v)
                }

                // Includes the edge and the blur radius: they are on other
                // tabs but part of every preset.
                QQC2.Button {
                    icon.name: "edit-reset"
                    text: i18n("Reset glass settings")
                    onClicked: root._applyPreset(root._defaultPreset)
                }
            }

            // A tip, apart from the settings it mentions.
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.smallSpacing
                opacity: 0.75

                Kirigami.Icon {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: Kirigami.Units.iconSizes.small
                    source: "starred-symbolic"
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    font: Kirigami.Theme.smallFont
                    text: i18n("The macOS preset comes closest to the macOS 27 widgets.")
                }
            }
        }

        // ── Edge ─────────────────────────────────────────────────────────
        ColumnLayout {
            visible: tabBar.currentIndex === 2
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: !root.glassBackdropActive
                type: Kirigami.MessageType.Information
                text: i18n("These settings only apply to the Glass style.")
            }

            Kirigami.FormLayout {
                id: edgeForm
                Layout.fillWidth: true
                enabled: root.glassBackdropActive
                twinFormLayouts: [styleForm, shareForm, glassForm, blurForm]

                SliderField {
                    id: thicknessField
                    Kirigami.FormData.label: i18n("Edge thickness:")
                    from: 1; to: 80
                    format: (v) => i18nc("pixels", "%1 px", v)
                }

                Kirigami.Separator {
                    Kirigami.FormData.isSection: true
                    Kirigami.FormData.label: i18n("Highlight")
                }

                QQC2.ComboBox {
                    id: highlightField
                    // Same name as the sliders' value, for the presets.
                    property alias value: highlightField.currentIndex
                    Kirigami.FormData.label: i18n("Highlight style:")
                    model: [i18nc("glass edge highlight", "Light from above"),
                            i18nc("glass edge highlight", "Follows the cursor")]
                }

                SliderField {
                    id: specField
                    Kirigami.FormData.label: i18n("Highlight strength:")
                    from: 0; to: 100; stepSize: 5
                    format: (v) => i18nc("percentage", "%1%", v)
                }

                SliderField {
                    id: highlightWidthField
                    visible: root.showHighlightWidth
                    Kirigami.FormData.label: i18n("Highlight width:")
                    from: 50; to: 600; stepSize: 25
                    format: (v) => i18nc("percentage", "%1%", v)
                }

                // The dark outline belongs to the light from above.
                SliderField {
                    id: rimDepthField
                    enabled: highlightField.value === 0
                    Kirigami.FormData.label: i18n("Edge depth:")
                    from: 0; to: 100; stepSize: 5
                    format: (v) => i18nc("percentage", "%1%", v)
                }

                QQC2.Button {
                    icon.name: "edit-reset"
                    text: i18n("Reset edge settings")
                    onClicked: root._applyPreset(root._defaultPreset,
                                                 ["thickness", "light", "spec", "width", "rim"])
                }
            }
        }

        // ── Blur & performance ───────────────────────────────────────────
        ColumnLayout {
            visible: tabBar.currentIndex === 3
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: !root.glassBackdropActive
                type: Kirigami.MessageType.Information
                text: i18n("These settings only apply to the Glass style.")
            }

            Kirigami.FormLayout {
                id: blurForm
                Layout.fillWidth: true
                enabled: root.glassBackdropActive
                twinFormLayouts: [styleForm, shareForm, glassForm, edgeForm]

                SliderField {
                    id: blurRadiusField
                    Kirigami.FormData.label: i18n("Blur radius:")
                    from: 0; to: 100
                    format: (v) => v === 0 ? i18n("Off") : i18nc("pixels", "%1 px", v)
                }

                QQC2.CheckBox {
                    id: blurOnlyCheck
                    Kirigami.FormData.label: i18n("Preview:")
                    text: i18n("Show only the blur")
                }

                QQC2.ComboBox {
                    id: blurAlgorithmCombo
                    Kirigami.FormData.label: i18n("Blur quality:")
                    model: [i18n("Performance (Dual Kawase)"), i18n("Quality (Gaussian)")]
                }

                QQC2.Label {
                    visible: blurAlgorithmCombo.currentIndex === 1
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                    wrapMode: Text.WordWrap
                    opacity: 0.75
                    text: i18n("Smoother blur, but uses more GPU.")
                }

                QQC2.CheckBox {
                    id: realtimeCheck
                    Kirigami.FormData.label: i18n("Animated wallpapers:")
                    text: i18n("Update the glass every frame")
                }

                QQC2.Label {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                    wrapMode: Text.WordWrap
                    opacity: 0.75
                    text: realtimeCheck.checked
                        ? i18n("Runs at about 60 FPS and can noticeably increase CPU/GPU usage. Only needed for video or animated wallpapers.")
                        : i18n("Only needed for video or animated wallpapers. Static wallpapers and slideshows update automatically.")
                }

                QQC2.Button {
                    icon.name: "edit-reset"
                    text: i18n("Reset blur settings")
                    onClicked: {
                        blurRadiusField.value = root.cfg_blurRadiusPxDefault
                        blurAlgorithmCombo.currentIndex = root.cfg_blurAlgorithmDefault
                        realtimeCheck.checked = root.cfg_realtimeRefractionDefault
                    }
                }
            }
        }
    }
}
