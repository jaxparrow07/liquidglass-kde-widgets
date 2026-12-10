import QtQuick
import org.kde.plasma.plasma5support as P5Support

// Backend of ZoneClock.qml for Plasma older than 6.6: the parts of
// org.kde.plasma.clock's Clock we use, on top of the "time" data engine.
QtObject {
    id: root

    property string timeZone: ""
    property bool trackSeconds: false
    signal timeChanged()

    // Seconds east of UTC; undefined until the engine has the zone.
    readonly property var _offset: _source.data[timeZone]?.["Offset"]
    readonly property bool valid: _offset !== undefined

    readonly property string timeZoneOffset: {
        if (!valid) return ""
        const minutes = Math.abs(_offset) / 60
        const pad = (n) => String(Math.floor(n)).padStart(2, "0")
        return "UTC" + (_offset < 0 ? "-" : "+") + pad(minutes / 60) + ":" + pad(minutes % 60)
    }

    // JS dates only know the local zone, so shift the time by the difference.
    // Recomputed on every tick, before timeChanged is emitted.
    readonly property var dateTime: { _tick; return _now() }
    property int _tick: 0
    function _now() {
        const now = new Date()
        if (!valid) return now
        return new Date(now.getTime() + (now.getTimezoneOffset() * 60 + _offset) * 1000)
    }

    readonly property P5Support.DataSource _source: P5Support.DataSource {
        engine: "time"
        connectedSources: root.timeZone ? [root.timeZone] : []
        interval: root.trackSeconds ? 1000 : 60000
        intervalAlignment: root.trackSeconds ? P5Support.Types.NoAlignment
                                             : P5Support.Types.AlignToMinute
        onNewData: {
            root._tick++
            root.timeChanged()
        }
    }
}
