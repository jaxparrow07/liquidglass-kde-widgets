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
//   Glass              - material preset and tint; every other glass value
//                        sits behind "Advanced"
//   Blur & performance - blur algorithm + radius, realtime capture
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

KCMUtils.SimpleKCM {
    id: root

    // ── Config bindings ───────────────────────────────────────────────────
    // Keys a widget doesn't define are simply never read or written by the
    // config dialog, so these are safe for every package.
    property alias cfg_styleMode: styleCombo.currentIndex
    property alias cfg_autoStyle: autoStyleCheck.checked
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
    property alias cfg_blurAlgorithm: blurAlgorithmCombo.currentIndex
    property alias cfg_blurRadiusPx: blurRadiusField.value
    property alias cfg_realtimeRefraction: realtimeCheck.checked

    // Per-widget defaults, injected by the config dialog. The fallbacks
    // match the most common main.xml values. They make up the Regular preset
    // and are used by the Reset buttons.
    property int cfg_tintAlphaPctDefault: 18
    property int cfg_refractThicknessDefault: 28
    property int cfg_refractIORx100Default: 150
    property int cfg_refractScaleDefault: 100
    property int cfg_chromaStrengthPctDefault: 20
    property int cfg_specStrengthPctDefault: 75
    property int cfg_rimDepthPctDefault: 60
    property int cfg_vibrancyPctDefault: 40
    property int cfg_blurAlgorithmDefault: 0
    property int cfg_blurRadiusPxDefault: 12
    property bool cfg_realtimeRefractionDefault: false
    property bool cfg_autoStyleDefault: true

    // ── Variant hooks ─────────────────────────────────────────────────────
    // Widgets without these settings (e.g. the glass-text clock) hide them.
    property bool showShape: true
    property bool showTint: true
    // False for widgets that don't offer automatic Glass/Solid switching.
    property bool showAutoStyle: true
    // False for widgets that switch style without a StyleFade.
    property bool showFade: true
    // Whether the glass backdrop is in use; analog clocks also use it in
    // Solid style unless the background is fully opaque.
    property bool glassBackdropActive: styleCombo.currentIndex === 0 || autoStyleCheck.checked
    // Extra controls appended to the Style tab's form.
    property list<Item> styleExtras
    // Copy/paste style support for the extras.
    property var serializeExtras: (o) => {}
    property var deserializeExtras: (o) => {}

    // ── Material presets ──────────────────────────────────────────────────
    // A preset is nothing but a set of slider values, and it isn't stored: the
    // combo shows whichever preset the current values match, else "Custom".
    // So it can't disagree with a hand-tuned or pasted style. "Regular" is the
    // widget's own defaults (music blurs more, the glass-text clock less).
    // Order matches the combo.
    readonly property var _presets: [
        { tint: 4,  thickness: 32, scale: 120, ior: 150, chroma: 25,
          spec: 80, rim: 50, vibrancy: 25, blur: 2 },
        { tint: cfg_tintAlphaPctDefault, thickness: cfg_refractThicknessDefault,
          scale: cfg_refractScaleDefault, ior: cfg_refractIORx100Default,
          chroma: cfg_chromaStrengthPctDefault, spec: cfg_specStrengthPctDefault,
          rim: cfg_rimDepthPctDefault, vibrancy: cfg_vibrancyPctDefault,
          blur: cfg_blurRadiusPxDefault },
        { tint: 24, thickness: 24, scale: 90, ior: 150, chroma: 12,
          spec: 70, rim: 60, vibrancy: 55, blur: 32 },
        { tint: 55, thickness: 22, scale: 80, ior: 150, chroma: 8,
          spec: 65, rim: 65, vibrancy: 45, blur: 28 }
    ]
    readonly property int _regularPreset: 1

    readonly property var _presetFields: ({
        tint: tintField, thickness: thicknessField, scale: scaleField,
        ior: iorField, chroma: chromaField, spec: specField,
        rim: rimDepthField, vibrancy: vibrancyField, blur: blurRadiusField
    })

    // Widgets without a glass tint ignore that part of a preset.
    function _presetKeys() {
        return Object.keys(_presetFields).filter(k => showTint || k !== "tint")
    }

    readonly property int _presetIndex: {
        const keys = _presetKeys()
        for (let i = 0; i < _presets.length; i++)
            if (keys.every(k => _presetFields[k].value === _presets[i][k])) return i
        return _presets.length  // Custom
    }

    function _applyPreset(index) {
        const keys = _presetKeys()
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
        QQC2.TabButton { text: i18n("Blur & performance") }
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        // ── Style ─────────────────────────────────────────────────────────
        Kirigami.FormLayout {
            id: styleForm
            Layout.fillWidth: true
            visible: tabBar.currentIndex === 0
            twinFormLayouts: [shareForm, glassForm, blurForm]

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
            twinFormLayouts: [styleForm, glassForm, blurForm]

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
                twinFormLayouts: [styleForm, shareForm, blurForm]

                QQC2.ComboBox {
                    id: presetCombo
                    Kirigami.FormData.label: i18n("Material:")
                    model: [i18nc("glass preset", "Clear"), i18nc("glass preset", "Regular"),
                            i18nc("glass preset", "Frosted"), i18nc("glass preset", "Tinted"),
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

                // Collapsed every time the dialog opens.
                QQC2.Button {
                    id: glassAdvancedButton
                    flat: true
                    checkable: true
                    icon.name: checked ? "arrow-down" : "arrow-right"
                    text: i18n("Advanced")
                }

                SliderField {
                    id: thicknessField
                    visible: glassAdvancedButton.checked
                    Kirigami.FormData.label: i18n("Edge thickness:")
                    from: 1; to: 80
                    format: (v) => i18nc("pixels", "%1 px", v)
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
                    id: specField
                    visible: glassAdvancedButton.checked
                    Kirigami.FormData.label: i18n("Edge highlight:")
                    from: 0; to: 100; stepSize: 5
                    format: (v) => i18nc("percentage", "%1%", v)
                }

                SliderField {
                    id: rimDepthField
                    visible: glassAdvancedButton.checked
                    Kirigami.FormData.label: i18n("Edge depth:")
                    from: 0; to: 100; stepSize: 5
                    format: (v) => i18nc("percentage", "%1%", v)
                }

                SliderField {
                    id: vibrancyField
                    visible: glassAdvancedButton.checked
                    Kirigami.FormData.label: i18n("Vibrancy:")
                    from: 0; to: 100; stepSize: 5
                    format: (v) => i18nc("percentage", "%1%", v)
                }

                // Includes the blur radius, which lives on the next tab but is
                // part of every preset.
                QQC2.Button {
                    icon.name: "edit-reset"
                    text: i18n("Reset glass settings")
                    onClicked: root._applyPreset(root._regularPreset)
                }
            }
        }

        // ── Blur & performance ───────────────────────────────────────────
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
                id: blurForm
                Layout.fillWidth: true
                enabled: root.glassBackdropActive
                twinFormLayouts: [styleForm, shareForm, glassForm]

                SliderField {
                    id: blurRadiusField
                    Kirigami.FormData.label: i18n("Blur radius:")
                    from: 0; to: 100
                    format: (v) => v === 0 ? i18n("Off") : i18nc("pixels", "%1 px", v)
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
