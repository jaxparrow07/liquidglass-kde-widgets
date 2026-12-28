import QtQuick
import QtCore
import org.kde.plasma.plasmoid

// Gives the settings preview (config/GlassPreview.qml) what it needs to draw
// the glass exactly as on the desktop. The settings window is a separate
// window, so it can't capture the desktop itself.
//
// - glassPreviewState (config): the glass's size, its position on the
//   wallpaper, the wallpaper's size and the snapshot's path. Written when it
//   changes, after a short settle.
// - The snapshot: the rendered wallpaper (whatever the plugin draws), saved
//   to the cache when the settings dialog opens.
//
// LiquidGlass.qml and TextGlass.qml each create one for themselves.
QtObject {
    id: sync

    // The LiquidGlass / TextGlass this reports on.
    property Item glass: null

    readonly property bool _enabled: glass !== null && !glass.backdropSource
                                     && glass.active
                                     && Plasmoid.configuration.glassPreviewState !== undefined

    // A function, not a binding: the preview's own glass never needs it.
    function snapshotPath() {
        const dir = String(StandardPaths.writableLocation(StandardPaths.CacheLocation))
        return dir.replace(/^file:\/\//, "") + "/liquidglass-preview-" + Plasmoid.id + ".png"
    }

    function _state() {
        const w = glass.wallpaperItem
        // Measured here rather than read from the glass's _offX/_offY: the
        // glass only tracks its position while it shows Glass, so in Solid
        // (e.g. switched automatically while the desktop is focused) those
        // stay at 0,0.
        const p = glass.mapToItem(w, 0, 0)
        return JSON.stringify({
            x: Math.round(p.x), y: Math.round(p.y),
            w: Math.round(glass.width), h: Math.round(glass.height),
            ww: Math.round(w.width), wh: Math.round(w.height),
            img: "file://" + snapshotPath(),
            // When the snapshot was taken: the preview reloads the image only
            // when this changes, not on every move.
            snap: sync._snapStamp
        })
    }

    function writeState() {
        if (!_enabled) return
        const s = _state()
        if (Plasmoid.configuration.glassPreviewState !== s)
            Plasmoid.configuration.glassPreviewState = s
    }

    property real _snapStamp: 0
    function snapshot() {
        if (!_enabled) return
        const path = snapshotPath()
        glass.wallpaperItem.grabToImage(r => {
            if (r.saveToFile(path)) {
                sync._snapStamp = Date.now()
                sync.writeState()
            }
        })
    }

    // Geometry only changes on a drag or resize; write once it settles, so
    // the preview follows a move in edit mode soon after it stops. In Solid
    // a move isn't seen here, but opening the settings writes anyway.
    property Timer _settle: Timer {
        interval: 400
        onTriggered: sync.writeState()
    }
    readonly property string geometryKey: glass
        ? [glass._offX, glass._offY, glass.width, glass.height, glass.active].join()
        : ""
    onGeometryKeyChanged: _settle.restart()
    property Connections _configuring: Connections {
        target: Plasmoid
        function onUserConfiguringChanged() {
            // Also when it closes: Apply writes back the value the dialog
            // read, which is stale if the widget moved meanwhile.
            sync.writeState()
            if (Plasmoid.userConfiguring) sync.snapshot()
        }
    }
}
