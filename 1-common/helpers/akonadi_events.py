#!/usr/bin/env python3
"""Details of calendar events that Plasma's calendar plugin doesn't pass on:
attendees, organizer, location, the video-call link and which account and
calendar an event is from.

Plasma hands widgets only an event's title, times, colour and description.
Merkuro and KOrganizer keep the whole event, as iCalendar text, in Akonadi's
database, so this reads it from there. It only reads: the database is opened
read-only and nothing is written, cached or sent anywhere. Python 3 standard
library only.

    akonadi_events.py --from <epoch ms> --to <epoch ms>

prints one JSON object. Success:

    {"ok": true, "events": [ {uid, title, start, end, allDay, recurring,
                              location, description, organizer, attendees,
                              meetingUrl, account, calendar}, ... ]}

where the events are those that overlap the range (a recurring event once,
as its first occurrence, so a caller matches occurrences by title and time of
day) and start / end are epoch milliseconds. Failure: {"ok": false, "error":
"unsupported-backend" | "no-database" | "unreadable"}. The exit code is 0
either way, so the caller only has to read the output.

Only Akonadi's SQLite backend is supported (the default on current KDE
releases); with MySQL or MariaDB it reports "unsupported-backend".
"""
import argparse
import configparser
import datetime as dt
import json
import os
import re
import sqlite3
import sys

try:
    from zoneinfo import ZoneInfo
except ImportError:  # Python < 3.9
    ZoneInfo = None

EVENT_MIME = "application/x-vnd.akonadi.calendar.event"
# Properties that carry the video-call link, in order of preference.
MEETING_PROPS = (
    "X-KDE-LIBKGAPI-EVENTHANGOUTLINK",   # Google Meet, from KDE's Google resource
    "CONFERENCE",
    "X-GOOGLE-CONFERENCE",
    "X-MICROSOFT-SKYPETEAMSMEETINGURL",
    "X-MICROSOFT-ONLINEMEETINGEXTERNALLINK",
)


def _dirs():
    home = os.path.expanduser("~")
    config = os.environ.get("XDG_CONFIG_HOME") or os.path.join(home, ".config")
    data = os.environ.get("XDG_DATA_HOME") or os.path.join(home, ".local", "share")
    return config, data


def _ini(path):
    cp = configparser.ConfigParser(strict=False, interpolation=None)
    try:
        cp.read(path, encoding="utf-8")
    except (configparser.Error, OSError):
        pass
    return cp


def _get(cp, section, key):
    return cp.get(section, key, fallback="") if cp.has_section(section) else ""


class Fail(Exception):
    def __init__(self, code):
        super().__init__(code)
        self.code = code


def find_database(config, data):
    rc = _ini(os.path.join(config, "akonadi", "akonadiserverrc"))
    driver = _get(rc, "%General", "driver") or _get(rc, "General", "driver") or "QMYSQL"
    if driver != "QSQLITE":
        raise Fail("unsupported-backend")
    path = _get(rc, "QSQLITE", "name") or os.path.join(data, "akonadi", "akonadi.db")
    if not os.path.isfile(path):
        raise Fail("no-database")
    return path


def account_label(config, resource):
    """The account a resource syncs: the Google address, else the agent's own name."""
    account = _get(_ini(os.path.join(config, resource + "rc")), "General", "account")
    if account:
        return account
    return _get(_ini(os.path.join(config, "akonadi", "agent_config_" + resource)), "Agent", "name") or resource


def display_name(blob, fallback):
    """ENTITYDISPLAY is written as: ("Name" "icon-name" "" ())."""
    text = blob.decode("utf-8", "replace") if isinstance(blob, bytes) else (blob or "")
    m = re.match(r'\(\s*"((?:[^"\\]|\\.)*)"', text)
    return m.group(1) if m else fallback


# ── iCalendar ────────────────────────────────────────────────────────────────

def _split_unquoted(s, sep, limit=0):
    parts, cur, quoted = [], [], False
    for ch in s:
        if ch == '"':
            quoted = not quoted
        if ch == sep and not quoted and (not limit or len(parts) < limit):
            parts.append("".join(cur))
            cur = []
        else:
            cur.append(ch)
    parts.append("".join(cur))
    return parts


def _unescape(s):
    return re.sub(r"\\([nN,;\\])", lambda m: "\n" if m.group(1) in "nN" else m.group(1), s)


def parse_events(ics):
    """Each VEVENT as {NAME: [(params, value), ...]}. Alarms inside are skipped."""
    out, cur, nested = [], None, 0
    for line in re.sub(r"\r?\n[ \t]", "", ics).splitlines():
        if line == "BEGIN:VEVENT":
            cur, nested = {}, 0
        elif line == "END:VEVENT":
            if cur is not None:
                out.append(cur)
            cur = None
        elif cur is None:
            continue
        elif line.startswith("BEGIN:"):
            nested += 1
        elif line.startswith("END:"):
            nested -= 1
        elif nested == 0:
            pieces = _split_unquoted(line, ":", 1)
            if len(pieces) < 2:
                continue
            fields = _split_unquoted(pieces[0], ";")
            params = {}
            for f in fields[1:]:
                k, _, v = f.partition("=")
                params[k.upper()] = v.strip('"')
            cur.setdefault(fields[0].upper(), []).append((params, pieces[1]))
    return out


def _first(ev, name):
    return ev[name][0] if name in ev else None


def _local_zone():
    return dt.datetime.now().astimezone().tzinfo


def to_ms(value, params):
    """(epoch ms, is a date without a time)."""
    v = value.strip()
    if params.get("VALUE") == "DATE" or re.fullmatch(r"\d{8}", v):
        d = dt.datetime.strptime(v[:8], "%Y%m%d")  # local midnight
        return int(d.timestamp() * 1000), True
    utc = v.endswith("Z")
    d = dt.datetime.strptime(v.rstrip("Z"), "%Y%m%dT%H%M%S")
    if utc:
        d = d.replace(tzinfo=dt.timezone.utc)
    else:
        zone = None
        tzid = params.get("TZID")
        if tzid and ZoneInfo:
            try:
                zone = ZoneInfo(tzid)
            except Exception:
                zone = None
        d = d.replace(tzinfo=zone or _local_zone())
    return int(d.timestamp() * 1000), False


def _duration_ms(v):
    m = re.fullmatch(r"([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?", v.strip())
    if not m:
        return 0
    sign = -1 if m.group(1) == "-" else 1
    w, d, h, mi, s = (int(g or 0) for g in m.groups()[1:])
    return sign * (((w * 7 + d) * 24 + h) * 60 + mi) * 60000 + sign * s * 1000


def _person(params, value):
    email = re.sub(r"^mailto:", "", value.strip(), flags=re.I)
    return {"name": _unescape(params.get("CN", "")), "email": email}


def to_record(ev, account, calendar):
    summary = _first(ev, "SUMMARY")
    dtstart = _first(ev, "DTSTART")
    if not dtstart:
        return None
    status = (_first(ev, "STATUS") or ({}, ""))[1].upper()
    if status == "CANCELLED":
        return None
    start, all_day = to_ms(dtstart[1], dtstart[0])
    if "DTEND" in ev:
        end, _ = to_ms(ev["DTEND"][0][1], ev["DTEND"][0][0])
    elif "DURATION" in ev:
        end = start + _duration_ms(ev["DURATION"][0][1])
    else:
        end = start + (86400000 if all_day else 0)

    organizer = None
    if "ORGANIZER" in ev:
        organizer = _person(*ev["ORGANIZER"][0])
    attendees = []
    for params, value in ev.get("ATTENDEE", []):
        p = _person(params, value)
        p["status"] = params.get("PARTSTAT", "NEEDS-ACTION").upper()
        p["role"] = params.get("ROLE", "REQ-PARTICIPANT").upper()
        p["me"] = bool(account) and p["email"].lower() == account.lower()
        attendees.append(p)

    meeting = ""
    for name in MEETING_PROPS:
        if name in ev:
            meeting = ev[name][0][1].strip()
            break

    rrule = _first(ev, "RRULE")
    until = None
    if rrule:
        m = re.search(r"UNTIL=(\d{8}(?:T\d{6}Z?)?)", rrule[1])
        if m:
            until = to_ms(m.group(1), {})[0]
    return {
        "uid": (_first(ev, "UID") or ({}, ""))[1],
        "title": _unescape(summary[1]) if summary else "",
        "start": start, "end": end, "allDay": all_day,
        "recurring": bool(rrule or "RDATE" in ev),
        "until": until,
        "location": _unescape((_first(ev, "LOCATION") or ({}, ""))[1]),
        "description": _unescape((_first(ev, "DESCRIPTION") or ({}, ""))[1]),
        "organizer": organizer,
        "attendees": attendees,
        "meetingUrl": meeting,
        "account": account,
        "calendar": calendar,
    }


def overlaps(rec, lo, hi):
    if rec["recurring"]:
        return rec["start"] < hi and (rec["until"] is None or rec["until"] >= lo)
    return rec["end"] > lo and rec["start"] < hi or (rec["start"] == rec["end"] and lo <= rec["start"] < hi)


# ── Akonadi ──────────────────────────────────────────────────────────────────

def load(lo, hi):
    config, data = _dirs()
    db = find_database(config, data)
    try:
        con = sqlite3.connect("file:%s?mode=ro" % db, uri=True, timeout=3)
        rows = con.execute(
            "SELECT cl.id, cl.name, r.name, p.data, p.storage, "
            "(SELECT a.value FROM CollectionAttributeTable a WHERE a.collectionId = cl.id AND a.type = 'ENTITYDISPLAY') "
            "FROM PimItemTable i "
            "JOIN MimeTypeTable m ON m.id = i.mimeTypeId "
            "JOIN CollectionTable cl ON cl.id = i.collectionId "
            "JOIN ResourceTable r ON r.id = cl.resourceId "
            "JOIN PartTable p ON p.pimItemId = i.id "
            "JOIN PartTypeTable t ON t.id = p.partTypeId "
            "WHERE m.name = ? AND t.ns = 'PLD' AND t.name = 'RFC822'", (EVENT_MIME,)).fetchall()
    except sqlite3.Error:
        raise Fail("unreadable")

    accounts = {}
    events = []
    for _cid, cname, resource, blob, storage, entity in rows:
        if storage:  # the payload is a file next to the database
            try:
                with open(os.path.join(data, "akonadi", "file_db_data", blob.decode() if isinstance(blob, bytes) else blob), "rb") as f:
                    blob = f.read()
            except OSError:
                continue
        text = blob.decode("utf-8", "replace") if isinstance(blob, bytes) else blob
        if resource not in accounts:
            accounts[resource] = account_label(config, resource)
        calendar = display_name(entity, cname)
        for ev in parse_events(text):
            try:
                rec = to_record(ev, accounts[resource], calendar)
            except (ValueError, KeyError):
                continue
            if rec and overlaps(rec, lo, hi):
                events.append(rec)
    return events


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--from", dest="lo", type=int, required=True, help="range start, epoch ms")
    ap.add_argument("--to", dest="hi", type=int, required=True, help="range end, epoch ms")
    args = ap.parse_args()
    try:
        result = {"ok": True, "events": load(args.lo, args.hi)}
    except Fail as e:
        result = {"ok": False, "error": e.code}
    except Exception as e:  # never leave the caller with no JSON
        print("akonadi_events: %r" % (e,), file=sys.stderr)
        result = {"ok": False, "error": "unreadable"}
    json.dump(result, sys.stdout, ensure_ascii=False)


if __name__ == "__main__":
    main()
