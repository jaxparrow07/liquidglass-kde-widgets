.pragma library

// What an event is, worked out from what the calendar gives a widget (title,
// description, type), shared by every widget that shows events. Everything
// here returns ids and raw values; the labels shown to people are translated by
// the QML caller (i18n() isn't available in a library).
//
//   var m = EventInfo.findMeeting(description)   // { id: "zoom", name: "Zoom", url } or null
//   var k = EventInfo.kind({ title, description, eventType })   // "meeting", "birthday", ...
//   text  = EventInfo.linkify(description)       // rich text with clickable links

// The URL ends at white space, a quote or a bracket; trailing punctuation is trimmed after.
const _tail = "[^\\s<>\"')\\]]+"

// Video-call services. `name` is the service's own name (a brand, not translated).
const providers = [
    { id: "zoom",        name: "Zoom",            re: new RegExp("https?://[\\w.-]*zoom\\.(?:us|com)/" + _tail, "i") },
    { id: "meet",        name: "Google Meet",     re: new RegExp("https?://meet\\.google\\.com/" + _tail, "i") },
    { id: "teams",       name: "Microsoft Teams", re: new RegExp("https?://teams\\.(?:microsoft|live)\\.com/" + _tail, "i") },
    { id: "webex",       name: "Webex",           re: new RegExp("https?://[\\w.-]*webex\\.com/" + _tail, "i") },
    { id: "jitsi",       name: "Jitsi Meet",      re: new RegExp("https?://meet\\.jit\\.si/" + _tail, "i") },
    { id: "gotomeeting", name: "GoTo Meeting",    re: new RegExp("https?://(?:[\\w.-]*\\.)?(?:gotomeet\\.me|gotomeeting\\.com|goto\\.com/meeting)/" + _tail, "i") },
    { id: "whereby",     name: "Whereby",         re: new RegExp("https?://whereby\\.com/" + _tail, "i") },
    { id: "facetime",    name: "FaceTime",        re: new RegExp("https?://facetime\\.apple\\.com/" + _tail, "i") }
]

// A link at the end of a sentence doesn't include the full stop.
function _trim(url) {
    return url.replace(/[.,;:!?]+$/, "")
}

// The first video-call link in the text, or null.
function findMeeting(text) {
    if (!text) return null
    for (let i = 0; i < providers.length; i++) {
        const m = providers[i].re.exec(text)
        if (m) return { id: providers[i].id, name: providers[i].name, url: _trim(m[0]) }
    }
    return null
}

// What kind of event this is: "meeting", "birthday", "anniversary", "holiday",
// "task", "journal" or "event". `eventType` is the calendar plugin's own
// ("Event", "Todo", "Journal", "Holiday"). A caller that already knows the
// meeting (from more than the description) passes it as `ev.meeting`.
function kind(ev) {
    const type = ev.eventType || ""
    if (type === "Holiday") return "holiday"
    if (type === "Todo") return "task"
    if (type === "Journal") return "journal"
    if (ev.meeting || findMeeting(ev.description)) return "meeting"
    const title = ev.title || ""
    if (/\b(birthday|b-?day)\b/i.test(title)) return "birthday"
    if (/\banniversary\b/i.test(title)) return "anniversary"
    return "event"
}

function _escape(s) {
    return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
}

// Plain text to rich text: HTML escaped, line breaks kept, http(s) addresses
// made links. Safe for Text.RichText, as nothing the event says is kept as markup.
// `color` ("#rrggbb") is for the links: Text.linkColor does nothing to RichText.
function linkify(text, color) {
    if (!text) return ""
    return _escape(text).replace(/https?:\/\/[^\s<]+/g, function (u) {
        const url = _trim(u)
        return "<a href=\"" + url + "\"" + (color ? " style=\"color:" + color + "\"" : "") + ">" + url + "</a>" + u.slice(url.length)
    }).replace(/\r?\n/g, "<br>")
}
