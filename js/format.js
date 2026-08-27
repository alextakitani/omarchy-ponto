// Durations, dates and ledger arithmetic. Pure. No Qt imports.
.pragma library

function pad2(n) { return (n < 10 ? "0" : "") + n }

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
function isoWithOffset(date) {
  var off = -date.getTimezoneOffset()          // minutes east of UTC
  var sign = off >= 0 ? "+" : "-"
  var abs = Math.abs(off)
  return date.getFullYear() + "-" + pad2(date.getMonth() + 1) + "-" + pad2(date.getDate())
    + "T" + pad2(date.getHours()) + ":" + pad2(date.getMinutes()) + ":" + pad2(date.getSeconds())
    + sign + pad2(Math.floor(abs / 60)) + ":" + pad2(abs % 60)
}

// Monday 00:00 local. getDay() is 0 for Sunday, so (day + 6) % 7 makes Monday
// the zero — Sunday correctly counts as 6 days into the week, not -1.
function startOfWeek(now) {
  var base = now === undefined ? new Date() : new Date(now)
  var d = new Date(base.getFullYear(), base.getMonth(), base.getDate())
  d.setDate(d.getDate() - ((d.getDay() + 6) % 7))
  return d
}
function startOfWeekISO(now) { return isoWithOffset(startOfWeek(now)) }

function startOfDay(now) {
  var base = now === undefined ? new Date() : new Date(now)
  return new Date(base.getFullYear(), base.getMonth(), base.getDate())
}

function sameDay(a, b) {
  return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate()
}

// Local time of day for a ledger row: "09:32".
function clockOf(iso) {
  var t = Date.parse(iso)
  if (!isFinite(t)) return ""
  var d = new Date(t)
  return pad2(d.getHours()) + ":" + pad2(d.getMinutes())
}

// Group a week's entries into days, newest first, each with its own total.
// The running entry is included and keeps ticking, so "today" reflects work
// in progress rather than only what has been stopped.
function groupByDay(entries, now) {
  var stamp = now === undefined ? Date.now() : now
  var list = Array.isArray(entries) ? entries : []
  var buckets = {}
  var order = []

  for (var i = 0; i < list.length; i++) {
    var entry = list[i]
    var started = Date.parse(entry && entry.started_at)
    if (!isFinite(started)) continue
    var day = startOfDay(new Date(started))
    var key = day.getTime()
    if (!buckets[key]) { buckets[key] = { key: key, date: day, entries: [], totalMs: 0 }; order.push(key) }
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

function totalMs(entries, now) {
  var stamp = now === undefined ? Date.now() : now
  var list = Array.isArray(entries) ? entries : []
  var sum = 0
  for (var i = 0; i < list.length; i++) sum += entryDurationMs(list[i], stamp)
  return sum
}

// Local datetime for the manual-entry form's default, and the parser that
// reads it back. Kept symmetric so a round trip never shifts the clock.
function toLocalInput(date) {
  var d = date === undefined ? new Date() : new Date(date)
  return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate())
    + " " + pad2(d.getHours()) + ":" + pad2(d.getMinutes())
}

// Accepts "YYYY-MM-DD HH:MM" (or with a T). Returns null when unparseable, so
// the form can refuse to submit instead of posting Invalid Date to the server.
function parseLocalInput(text) {
  var m = String(text || "").replace(/^\s+|\s+$/g, "")
    .match(/^(\d{4})-(\d{2})-(\d{2})[ T](\d{1,2}):(\d{2})(?::(\d{2}))?$/)
  if (!m) return null
  var d = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]),
                   Number(m[4]), Number(m[5]), m[6] ? Number(m[6]) : 0)
  // Reject overflow ("2026-02-31" would otherwise silently become March 3).
  if (d.getMonth() !== Number(m[2]) - 1 || d.getDate() !== Number(m[3])) return null
  return d
}
