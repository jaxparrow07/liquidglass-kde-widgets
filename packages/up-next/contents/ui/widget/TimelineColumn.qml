import QtQuick
import "../components/eventFormat.js" as EventFormat

// One column of the timeline: hour lines, event blocks, the now line, and what
// goes above (a day's name, all-day events) and below ("2 more events").
Item {
    id: column

    property var face
    // From TimelineView: { from, count, top, step, blocks, more, whole, wholeY, day, now }
    property var plan
    readonly property real u: face.u
    // The hours are right-aligned before this, where the lines and blocks start.
    readonly property real _lineX: face.px(15.25 * u)

    function _laneWidth(block) { return (width - _lineX + 2 * u) / block.lanes }

    // The [left, right] stretches of an hour line that no block covers.
    function _freeSpans(y) {
        const over = plan.blocks.filter(b => b.y < y - u && b.y + b.height > y + u)
            .map(b => [_lineX + b.lane * _laneWidth(b), _lineX + (b.lane + 1) * _laneWidth(b)])
            .sort((a, b) => a[0] - b[0])
        const out = []
        let x = _lineX
        for (const [left, right] of over) {
            if (left - x > 4 * u) out.push([x, left - 2 * u])
            x = Math.max(x, right)
        }
        if (width - x > 4 * u) out.push([x, width])
        return out
    }

    DayLabel {
        visible: column.plan.day !== null
        face: column.face
        baseY: 28 * column.u
        x: column._lineX
        width: column.width - x
        text: column.plan.day ? column.face.dayTitle(column.plan.day) : ""
    }

    // The current time, in hours from the column's first, and where that is. The
    // only things here that follow the minute.
    readonly property real _nowAt: face.now.getHours() + face.now.getMinutes() / 60 - plan.from
    readonly property bool _hasNow: plan.now && _nowAt >= 0 && _nowAt < plan.count
    readonly property real _nowY: plan.top + _nowAt * plan.step

    AllDayLine {
        visible: column.plan.whole.length > 0
        face: column.face
        events: column.plan.whole
        x: column._lineX + 1.75 * column.u
        y: column.face.px(column.plan.wholeY)
        width: column.width - x
    }

    Repeater {
        model: column.plan.count + 1
        Item {
            id: hour
            required property int index
            readonly property real lineY: column.plan.top + index * column.plan.step
            // Bold: Apple's hours are heavier than its day names.
            Text {
                y: column.face.px(hour.lineY + 3.5 * column.u) - baselineOffset
                font: column.face.type.eventTitle
                color: column.face.styleColors.foreground
                opacity: column.face.type.tertiary
                // The now line's dot would sit on it.
                visible: !column._hasNow || Math.abs(hour.lineY - column._nowY) >= 6 * column.u
                // Wide enough for any hour, which starts left of the column.
                x: 11.75 * column.u + font.letterSpacing - width
                width: 24 * column.u
                horizontalAlignment: Text.AlignRight
                text: EventFormat.hour(new Date(2000, 0, 1, (column.plan.from + hour.index) % 24), column.face.h24)
            }
            // Hardly there behind a block: they are see-through, and the line
            // would strike out their text.
            Rectangle {
                x: column._lineX
                y: column.face.px(hour.lineY - height / 2)
                width: column.width - x
                height: Math.max(1 / column.face._dpr, column.face.px(column.u))
                color: column.face.styleColors.foreground
                opacity: column.face.styleColors.hourLineOpacity * 0.12
            }
            Repeater {
                model: column._freeSpans(hour.lineY)
                Rectangle {
                    required property var modelData
                    x: modelData[0]
                    y: column.face.px(hour.lineY - height / 2)
                    width: modelData[1] - modelData[0]
                    height: Math.max(1 / column.face._dpr, column.face.px(column.u))
                    color: column.face.styleColors.foreground
                    opacity: column.face.styleColors.hourLineOpacity
                }
            }
        }
    }

    Repeater {
        model: column.plan.blocks
        EventSurface {
            id: block
            required property var modelData
            readonly property real _lane: column._laneWidth(modelData)
            readonly property real _textWidth: width - textX - 3 * column.u
            readonly property real _line: 13 * column.u
            // The start needs a second line, and a whole one: its time, or the
            // date if it was on another day.
            readonly property bool _timed: height >= 30 * column.u
                                           && time.implicitWidth <= _textWidth

            face: column.face
            event: modelData.event
            corner: 3
            cutTop: modelData.cutTop
            cutBottom: modelData.cutBottom
            washOpacity: face.styleColors.eventBlockOpacity
            x: column._lineX + modelData.lane * _lane
            y: column.face.px(modelData.y)
            width: _lane - 2 * column.u
            height: column.face.px(modelData.height)

            Text {
                id: title
                x: block.textX
                y: 13 * column.u - baselineOffset
                width: block._textWidth
                visible: width > 12 * column.u
                text: block.event.title
                textFormat: Text.PlainText
                font: column.face.type.eventTitle
                color: block.ink
                elide: Text.ElideRight
                // Too narrow for most words: one line, cut off, beats broken words.
                wrapMode: maximumLineCount > 1 && width >= 50 * column.u ? Text.Wrap : Text.NoWrap
                lineHeightMode: Text.FixedHeight
                lineHeight: block._line
                maximumLineCount: Math.max(1, Math.floor((block.height - 4 * column.u) / block._line) - (block._timed ? 1 : 0))
            }
            Text {
                id: time
                visible: block._timed
                x: block.textX
                y: (13 + 13 * Math.max(1, title.lineCount)) * column.u - baselineOffset
                textFormat: Text.RichText
                text: block.event.start < block.event.dayStart
                    ? column.face.locale.toString(block.event.start, "d MMM")
                    : EventFormat.pointRich(block.event.start, column.face.h24, column.face.suffixPx)
                font: column.face.type.eventTime
                color: block.ink
                opacity: column.face.type.secondary
            }
        }
    }

    MoreEvents {
        visible: column.plan.more.length > 0
        face: column.face
        events: column.plan.more
        x: column._lineX
        y: column.face.px(column.plan.top + column.plan.count * column.plan.step + 8.5 * column.u)
        width: column.width - x
    }

    Item {
        visible: column._hasNow
        y: column.face.px(column._nowY)
        width: column.width

        Rectangle {
            x: 3 * column.u
            y: -height / 2
            width: parent.width - x
            height: column.face.px(2 * column.u)
            color: column.face.styleColors.dateWeekday
        }
        Rectangle {
            y: -height / 2
            width: column.face.px(6 * column.u)
            height: width
            radius: width / 2
            color: column.face.styleColors.dateWeekday
        }
    }
}
