import QtQuick

// The all-day events behind "2 all-day events", to pick one from. It takes the
// place of the content, like the details; a tap beside the rows closes it.
Item {
    id: picker

    property var face
    property bool open: false
    property var events: []

    function show(list) { events = list; rows.contentY = 0; open = true }
    function close() { open = false }

    opacity: open ? 1 : 0
    visible: opacity > 0
    enabled: open
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    TapHandler { onTapped: picker.close() }

    ListView {
        id: rows
        anchors.fill: parent
        anchors.margins: 18 * picker.face.u
        clip: true
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        spacing: 4 * picker.face.u
        model: picker.events
        delegate: EventRow {
            id: row
            required property var modelData
            width: ListView.view.width
            face: picker.face
            event: modelData
        }
    }
}
