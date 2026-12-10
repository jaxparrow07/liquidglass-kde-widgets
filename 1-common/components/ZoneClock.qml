import QtQuick

// One time zone's clock, on any Plasma 6. Plasma 6.6 added the
// org.kde.plasma.clock module (ZoneClockNative.qml); older versions fall back
// to the "time" data engine (ZoneClockLegacy.qml). They are created at runtime
// so the import that is missing only fails its own file, not the widget.
//
// Read the time through `clock`, never through a binding on this object: the
// native one computes it when it is read, and not every change has a signal.
//   clock.dateTime        JS Date holding the zone's wall time
//   clock.timeZoneOffset  "UTC+09:00"
//   clock.valid
QtObject {
    id: zone

    property string timeZone: ""
    property bool trackSeconds: false
    signal timeChanged()

    readonly property QtObject clock: _create()

    function _create() {
        let component = Qt.createComponent("ZoneClockNative.qml")
        if (component.status !== Component.Ready)
            component = Qt.createComponent("ZoneClockLegacy.qml")
        const object = component.createObject(zone)
        object.timeZone = Qt.binding(() => zone.timeZone)
        object.trackSeconds = Qt.binding(() => zone.trackSeconds)
        object.timeChanged.connect(zone.timeChanged)
        object.timeZoneChanged.connect(zone.timeChanged)
        return object
    }
}
