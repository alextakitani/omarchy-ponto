// Settings normalisation. Pure. No Qt imports.
//
// Note what is NOT here: credentials. The `ponto` CLI owns the token (mode 600
// under ~/.config/ponto, or the system keyring) and the named profiles. This
// plugin never reads, writes or holds the token, which is the main reason it
// talks to the CLI instead of the HTTP API.
.pragma library

// The bar polls the CLI; the elapsed clock ticks locally between polls. Floor
// of 5s so a mistyped setting cannot spawn a subprocess storm.
var MIN_INTERVAL = 5000
var MAX_INTERVAL = 600000
var DEFAULT_INTERVAL = 30000

// Forgotten-timer reminder, mirroring the extension: default 9h, 0 disables.
var DEFAULT_REMINDER_HOURS = 9

function clampInterval(ms) {
  var n = Number(ms)
  if (!isFinite(n) || n <= 0) return DEFAULT_INTERVAL
  return Math.max(MIN_INTERVAL, Math.min(MAX_INTERVAL, Math.round(n)))
}

function clampReminderHours(value) {
  var n = Number(value)
  if (!isFinite(n) || n < 0) return DEFAULT_REMINDER_HOURS
  return Math.min(24 * 7, n)
}

function normalize(settings) {
  var s = settings || {}
  return {
    // Empty means the CLI's active profile, which is the right default: the
    // user already chose it with `ponto auth switch`.
    profile: String(s.profile || "").replace(/^\s+|\s+$/g, ""),
    intervalMs: clampInterval(s.intervalMs),
    reminderHours: clampReminderHours(s.reminderHours),
    // What the bar face shows beside the clock. Description can be long and
    // turns the bar into a dashboard; project is short and stays useful.
    showDescription: s.showDescription !== false,
    showProject: s.showProject === true,
    // How much description fits on the bar before it is elided.
    maxLabelChars: clampLabel(s.maxLabelChars),
    // undefined = let the server apply its default project.
    // null       = explicitly start with no project.
    defaultProjectId: s.defaultProjectId === undefined ? undefined : s.defaultProjectId
  }
}

function clampLabel(value) {
  var n = Number(value)
  if (!isFinite(n) || n <= 0) return 24
  return Math.max(6, Math.min(60, Math.round(n)))
}

// The settings object written back into shell.json. Only keys the user can
// change from the panel; `id` is required by the bar registry.
function toEntry(moduleName, cfg) {
  var out = {
    id: moduleName,
    intervalMs: cfg.intervalMs,
    reminderHours: cfg.reminderHours,
    showDescription: cfg.showDescription,
    showProject: cfg.showProject,
    maxLabelChars: cfg.maxLabelChars
  }
  if (cfg.profile) out.profile = cfg.profile
  if (cfg.defaultProjectId !== undefined) out.defaultProjectId = cfg.defaultProjectId
  return out
}

// Bar label: elide in the MIDDLE. A long description is often "Refactor the
// billing importer (part 2)" — cutting the tail hides the part that
// distinguishes it from part 1.
function elide(text, max) {
  var s = String(text || "")
  var limit = clampLabel(max)
  if (s.length <= limit) return s
  var head = Math.ceil((limit - 1) / 2)
  var tail = Math.floor((limit - 1) / 2)
  return s.slice(0, head) + "…" + (tail > 0 ? s.slice(s.length - tail) : "")
}
