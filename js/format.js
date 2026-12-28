// Durations, dates and ledger arithmetic. Pure. No Qt imports.
//
// Every calendar boundary here is computed in the USER'S timezone, not the
// machine's. The app groups a ledger by `started_at.in_time_zone(user.time_zone)`
// and treats an entry as belonging entirely to that day (Q6 — no splitting at
// midnight, the running one included). A laptop in another timezone that used
// its own clock would draw different day boundaries than the app for the very
// same entries: an 11pm entry lands on the 26th here and the 27th there.
//
// The timezone arrives as an offset in minutes east of UTC, resolved once by
// the caller (QML cannot convert an IANA name — there is no Intl in that
// engine). `undefined` means "not known yet", and only then does the machine's
// own offset stand in.
.pragma library

function pad2(n) { return (n < 10 ? "0" : "") + n }

// The offset to reckon days in. Explicit null/undefined means fall back to this
// machine — correct only until the server's answer arrives.
function offsetOrLocal(offsetMinutes, at) {
  if (offsetMinutes === undefined || offsetMinutes === null || !isFinite(offsetMinutes))
    return -(at === undefined ? new Date() : new Date(at)).getTimezoneOffset()
  return Number(offsetMinutes)
}

// A Date whose UTC fields read as the wall clock at `offsetMinutes`. Its own
// getUTCFullYear/Month/Date are then the user's calendar fields, which is what
// every day boundary below is built from. Never read its LOCAL fields.
function wallClock(ms, offsetMinutes) {
  var at = ms === undefined ? Date.now() : ms
  return new Date(at + offsetOrLocal(offsetMinutes, at) * 60000)
}

// Bar face: compact, no seconds. Seconds on a status bar are noise that
// forces a repaint every tick for a digit nobody reads.
function elapsedShort(ms) {
  var total = Math.max(0, Math.floor(Number(ms) / 1000))
  var h = Math.floor(total / 3600)
  var m = Math.floor((total % 3600) / 60)
  return h ? (h + "h" + pad2(m)) : (m + "m")
}

// Panel: the running clock, where seconds ARE the point — they are the proof
// the timer is live.
function elapsedClock(ms) {
  var total = Math.max(0, Math.floor(Number(ms) / 1000))
  var h = Math.floor(total / 3600)
  var m = Math.floor((total % 3600) / 60)
  var s = total % 60
  return h + ":" + pad2(m) + ":" + pad2(s)
}

// Ledger totals: hours with two decimals is how time-tracking reads back to a
// client, but the row-level display stays h/m.
function durationHM(ms) {
  var total = Math.max(0, Math.floor(Number(ms) / 1000))
  var h = Math.floor(total / 3600)
  var m = Math.round((total % 3600) / 60)
  if (m === 60) { h += 1; m = 0 }
  return h ? (h + "h" + pad2(m)) : (m + "m")
}

function entryDurationMs(entry, now) {
  if (!entry || !entry.started_at) return 0
  var start = Date.parse(entry.started_at)
  if (!isFinite(start)) return 0
  var end = entry.ended_at ? Date.parse(entry.ended_at) : (now === undefined ? Date.now() : now)
  if (!isFinite(end)) return 0
  return Math.max(0, end - start)
}

function isRunning(entry) { return Boolean(entry && entry.started_at && !entry.ended_at) }

// ISO 8601 WITH offset. The server rejects a bare date for `since`, and it
// also rejects a UTC "Z" stamp as a local week boundary — the window has to
// be expressed in the user's own offset or Sunday-night work lands in the
// wrong week. (Learned the hard way in the extension.)
// `ms` is a real instant; the stamp is written as the wall clock at
// `offsetMinutes`, with that offset spelled out. Passing the offset explicitly
// is what keeps the week boundary the user's own rather than the machine's.
function isoWithOffset(ms, offsetMinutes) {
  var at = ms instanceof Date ? ms.getTime() : ms
  var off = offsetOrLocal(offsetMinutes, at)
  var w = wallClock(at, off)
  var sign = off >= 0 ? "+" : "-"
  var abs = Math.abs(off)
  return w.getUTCFullYear() + "-" + pad2(w.getUTCMonth() + 1) + "-" + pad2(w.getUTCDate())
    + "T" + pad2(w.getUTCHours()) + ":" + pad2(w.getUTCMinutes()) + ":" + pad2(w.getUTCSeconds())
    + sign + pad2(Math.floor(abs / 60)) + ":" + pad2(abs % 60)
}

// Midnight starting the user's day, as a real instant (ms since epoch).
// Built from wall-clock fields so it is the user's midnight, not the machine's.
function startOfDayMs(ms, offsetMinutes) {
  var at = ms === undefined ? Date.now() : ms
  var off = offsetOrLocal(offsetMinutes, at)
  var w = wallClock(at, off)
  var midnightWall = Date.UTC(w.getUTCFullYear(), w.getUTCMonth(), w.getUTCDate())
  return midnightWall - off * 60000
}

// Monday 00:00 in the user's zone. getUTCDay() on the wall clock is 0 for
// Sunday, so (day + 6) % 7 makes Monday the zero — Sunday correctly counts as
// 6 days into the week, not -1.
function startOfWeekMs(ms, offsetMinutes) {
  var at = ms === undefined ? Date.now() : ms
  var off = offsetOrLocal(offsetMinutes, at)
  var w = wallClock(at, off)
  var daysSinceMonday = (w.getUTCDay() + 6) % 7
  var midnightWall = Date.UTC(w.getUTCFullYear(), w.getUTCMonth(), w.getUTCDate() - daysSinceMonday)
  return midnightWall - off * 60000
}

function startOfWeekISO(ms, offsetMinutes) {
  return isoWithOffset(startOfWeekMs(ms, offsetMinutes), offsetMinutes)
}

// Two instants falling on the same calendar day in the user's zone.
function sameDayMs(a, b, offsetMinutes) {
  return startOfDayMs(a, offsetMinutes) === startOfDayMs(b, offsetMinutes)
}

// A Date carrying the user's calendar fields in its LOCAL slots, for handing to
// a locale-aware formatter. Qt's formatters read local fields, so passing a
// wall-clock Date (whose fields live in the UTC slots) prints the machine's day
// — off by one at either end of the day, which is the whole bug this file
// exists to avoid. The instant is meaningless; only the fields are.
function calendarDate(ms, offsetMinutes) {
  var w = wallClock(ms, offsetMinutes)
  return new Date(w.getUTCFullYear(), w.getUTCMonth(), w.getUTCDate())
}

// Time of day for a ledger row, in the user's zone: "09:32".
function clockOf(iso, offsetMinutes) {
  var t = Date.parse(iso)
  if (!isFinite(t)) return ""
  var w = wallClock(t, offsetMinutes)
  return pad2(w.getUTCHours()) + ":" + pad2(w.getUTCMinutes())
}

// Group a week's entries into days, newest first, each with its own total.
// The running entry is included and keeps ticking, so "today" reflects work in
// progress rather than only what has been stopped.
//
// An entry belongs ENTIRELY to the day of its started_at in the user's zone,
// never split at midnight — the app's Q6 rule. Grouping by anything else would
// make the bar's ledger disagree with the app's for the same data.
function groupByDay(entries, now, offsetMinutes) {
  var stamp = now === undefined ? Date.now() : now
  var list = Array.isArray(entries) ? entries : []
  var buckets = {}
  var order = []

  for (var i = 0; i < list.length; i++) {
    var entry = list[i]
    var started = Date.parse(entry && entry.started_at)
    if (!isFinite(started)) continue
    var key = startOfDayMs(started, offsetMinutes)
    if (!buckets[key]) {
      // `date` carries the user's calendar fields in its UTC slots, so a
      // caller formatting the heading must read it as UTC.
      buckets[key] = { key: key, date: wallClock(key, offsetMinutes), entries: [], totalMs: 0 }
      order.push(key)
    }
    buckets[key].entries.push(entry)
    buckets[key].totalMs += entryDurationMs(entry, stamp)
  }

  order.sort(function (a, b) { return b - a })
  var out = []
  for (var j = 0; j < order.length; j++) {
    var bucket = buckets[order[j]]
    bucket.entries.sort(function (a, b) { return Date.parse(b.started_at) - Date.parse(a.started_at) })
    out.push(bucket)
  }
  return out
}

// The entry on show: the one the user picked while it still runs, else the most
// recently started (the CLI lists newest first).
function pickTimer(timers, selectedId) {
  for (var i = 0; i < timers.length; i++) if (timers[i].id === selectedId) return timers[i]
  return timers.length ? timers[0] : null
}

function totalMs(entries, now) {
  var stamp = now === undefined ? Date.now() : now
  var list = Array.isArray(entries) ? entries : []
  var sum = 0
  for (var i = 0; i < list.length; i++) sum += entryDurationMs(list[i], stamp)
  return sum
}

// The manual-entry form works in the user's wall clock: someone logging
// "09:00" means nine in their own day, which is also what the app would show.
// Symmetric with parseLocalInput below, so a round trip never shifts the clock.
function toLocalInput(ms, offsetMinutes) {
  var at = ms instanceof Date ? ms.getTime() : (ms === undefined ? Date.now() : ms)
  var w = wallClock(at, offsetMinutes)
  return w.getUTCFullYear() + "-" + pad2(w.getUTCMonth() + 1) + "-" + pad2(w.getUTCDate())
    + " " + pad2(w.getUTCHours()) + ":" + pad2(w.getUTCMinutes())
}

// Accepts "YYYY-MM-DD HH:MM" (or with a T), read as wall clock in the user's
// zone. Returns the instant in ms, or null when unparseable — so the form can
// refuse to submit instead of posting an Invalid Date to the server.
function parseLocalInput(text, offsetMinutes) {
  var m = String(text || "").replace(/^\s+|\s+$/g, "")
    .match(/^(\d{4})-(\d{2})-(\d{2})[ T](\d{1,2}):(\d{2})(?::(\d{2}))?$/)
  if (!m) return null
  var year = Number(m[1]), month = Number(m[2]) - 1, day = Number(m[3])
  var wall = Date.UTC(year, month, day, Number(m[4]), Number(m[5]), m[6] ? Number(m[6]) : 0)
  var probe = new Date(wall)
  // Reject overflow ("2026-02-31" would otherwise silently become March 3).
  if (probe.getUTCMonth() !== month || probe.getUTCDate() !== day) return null
  if (Number(m[4]) > 23 || Number(m[5]) > 59) return null
  return wall - offsetOrLocal(offsetMinutes, wall) * 60000
}
