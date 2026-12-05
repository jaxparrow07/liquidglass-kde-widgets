import org.kde.plasma.workspace.dbus as DBus

// Emits resumed() when the system wakes from suspend (logind PrepareForSleep).
// LiquidGlass.qml loads this through a Loader: SignalWatcher needs Plasma 6.4+,
// and on older Plasma only this file fails to load, not the widget.
DBus.SignalWatcher {
    signal resumed()

    busType: DBus.BusType.System
    service: "org.freedesktop.login1"
    path: "/org/freedesktop/login1"
    iface: "org.freedesktop.login1.Manager"

    function dbusPrepareForSleep(sleeping) {
        if (!sleeping) resumed()
    }
}
