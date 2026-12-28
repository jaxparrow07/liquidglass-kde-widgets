.pragma library

// How an event's times are written on the event widgets (Events, Up Next), the
// way Apple's Calendar widgets do: "4:30" with a small "PM" after it, a range that
// names the half of the day once ("4:30 – 4:45PM"), and whole hours without
// their minutes in a range ("5 – 6PM"). A 24-hour locale gets "16:30".
//
//   EventFormat.uses24h(Qt.locale())
//   EventFormat.clock(date, h24)             // { time: "4:30", suffix: "PM" }
//   EventFormat.rangeRich(start, end, h24, suffixPx)   // rich text
//   EventFormat.pointRich(date, h24, suffixPx)          // "5PM", rich text

function uses24h(locale) {
    // Locale.ShortFormat = 1. "AP" / "ap" / "a" marks a 12-hour clock.
    return !/a/i.test(locale.timeFormat(1).replace(/'[^']*'/g, ""))
}

function _two(n) { return n < 10 ? "0" + n : "" + n }

function hour(date, h24) {
    const h = date.getHours()
    return h24 ? h : (h % 12 === 0 ? 12 : h % 12)
}

// `short`: leave ":00" out (12-hour clock only; "17" alone doesn't read as a time).
function clock(date, h24, short) {
    const m = date.getMinutes()
    if (h24) return { time: _two(date.getHours()) + ":" + _two(m), suffix: "" }
    return {
        time: hour(date, false) + (short && m === 0 ? "" : ":" + _two(m)),
        suffix: date.getHours() < 12 ? "AM" : "PM"
    }
}

function _rich(c, px) {
    return c.suffix === "" ? c.time
        : c.time + "<span style=\"font-size:" + Math.max(1, Math.round(px)) + "px\">" + c.suffix + "</span>"
}

function clockRich(date, h24, suffixPx) { return _rich(clock(date, h24, false), suffixPx) }

function pointRich(date, h24, suffixPx) { return _rich(clock(date, h24, true), suffixPx) }

function rangeRich(start, end, h24, suffixPx) {
    if (!end || end.getTime() <= start.getTime()) return pointRich(start, h24, suffixPx)
    const a = clock(start, h24, true), b = clock(end, h24, true)
    // The first half-day mark is only needed when the range crosses noon or midnight.
    if (a.suffix === b.suffix) a.suffix = ""
    // Thin spaces around the dash, as Apple sets it.
    return _rich(a, suffixPx) + "\u2009\u2013\u2009" + _rich(b, suffixPx)
}
