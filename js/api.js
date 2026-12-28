// Command construction and envelope reading for the `ponto` CLI. Pure — no Qt,
// no I/O. The QML side owns the Process; this owns what to run and how to read
// the answer.
//
// Talking to the CLI rather than to the HTTP API is deliberate. The CLI already
// owns the token (mode 600 under ~/.config/ponto, or the keyring), named
// profiles, pagination and a stable JSON envelope. Re-implementing that here
// would mean a second copy of the credential handling to keep correct.
.pragma library

var BIN = "ponto"

// Every invocation is JSON. `--json` is a persistent flag, so it composes with
// every subcommand below.
function base(profile) {
  var argv = [BIN, "--json"]
  if (profile) argv.push("--profile", String(profile))
  return argv
}

function push(argv, flag, value) {
  if (value === undefined || value === null || value === "") return argv
  argv.push(flag, String(value))
  return argv
}

// --- timer ---------------------------------------------------------------

// Ponto runs one timer PER CLIENT, so several can be running at once. Stopping
// always names the entry: the server refuses to guess between two.
function timerList(profile)     { return base(profile).concat(["timer", "list"]) }
function timerStop(profile, id) { return base(profile).concat(["timer", "stop", String(id)]) }

// --project 0 / --no-project is how the CLI expresses "explicitly no project".
// Omitting the flag entirely lets the SERVER apply its default — which is not
// the same thing, and is the distinction the extension had to make explicit.
function timerStart(profile, attrs) {
  var a = attrs || {}
  var argv = base(profile).concat(["timer", "start"])
  push(argv, "--description", a.description)
  if (a.project_id === null) argv.push("--no-project")
  else push(argv, "--project", a.project_id)
  push(argv, "--task", a.task_id)
  return argv
}

// --- entries -------------------------------------------------------------

function entryList(profile, opts) {
  var o = opts || {}
  var argv = base(profile).concat(["entry", "list"])
  push(argv, "--since", o.since)
  push(argv, "--until", o.until)
  push(argv, "--per-page", o.perPage)
  push(argv, "--page", o.page)
  if (o.all) argv.push("--all")
  return argv
}

// Shared by create and update: the CLI takes the same flags for both.
// `billable` is a pair of opposing switches rather than a value, so false has
// to be sent as --not-billable instead of being dropped as an empty value.
function entryFlags(argv, attrs) {
  var a = attrs || {}
  push(argv, "--description", a.description)
  if (a.project_id === null) push(argv, "--project", 0)
  else push(argv, "--project", a.project_id)
  push(argv, "--task", a.task_id)
  push(argv, "--start", a.started_at)
  push(argv, "--end", a.ended_at)
  if (a.billable === true) argv.push("--billable")
  else if (a.billable === false) argv.push("--not-billable")
  // Repeatable flags: one --tag per id, one --new-tag per name.
  var tags = a.tag_ids || []
  for (var i = 0; i < tags.length; i++) push(argv, "--tag", tags[i])
  var fresh = a.new_tags || []
  for (var j = 0; j < fresh.length; j++) push(argv, "--new-tag", fresh[j])
  return argv
}

function entryCreate(profile, attrs) {
  return entryFlags(base(profile).concat(["entry", "create"]), attrs)
}
function entryUpdate(profile, id, attrs) {
  return entryFlags(base(profile).concat(["entry", "update", String(id)]), attrs)
}
function entryDelete(profile, id)    { return base(profile).concat(["entry", "delete", String(id)]) }
function entryDuplicate(profile, id) { return base(profile).concat(["entry", "duplicate", String(id)]) }
function entrySplit(profile, id, at) {
  return push(base(profile).concat(["entry", "split", String(id)]), "--at", at)
}

// --- catalog -------------------------------------------------------------

function projectList(profile) { return base(profile).concat(["project", "list", "--all"]) }
function taskList(profile, projectId) {
  return push(base(profile).concat(["task", "list", "--all"]), "--project", projectId)
}
function tagList(profile)     { return base(profile).concat(["tag", "list", "--all"]) }
function tagCreate(profile, name) {
  return push(base(profile).concat(["tag", "create"]), "--name", name)
}
function authStatus(profile)  { return base(profile).concat(["auth", "status"]) }

// The user's own settings — `time_zone` above all, which decides which day an
// entry belongs to. Without it a client groups by the machine's clock and its
// ledger drifts from the app's at either end of the day.
function preferences(profile) { return base(profile).concat(["preferences"]) }

// --- envelope ------------------------------------------------------------

// The exit code alone must never decide the outcome. The CLI maps each error
// `code` to its own status (1 usage, 2 not_found, 3 auth_required, 4 forbidden,
// 5 rate_limit, 6 network, 7 api_error, 8 ambiguous; an unknown code degrades
// to 7, never 0) and STILL prints a full JSON envelope on stdout for every one
// of them. Only 127 (binary not found) and a crash produce no JSON at all.
// So the envelope is authoritative whenever it parses, and the exit code is
// consulted only when it does not. Contract documented in the CLI's README.
//
// Returns {ok, data, error, code, hint, pagination}. `code` is the CLI's own
// stable token ("auth_required", ...), which is what the UI branches on —
// never the human sentence in `error`.
function parse(exitCode, stdout, stderr) {
  var raw = String(stdout === undefined || stdout === null ? "" : stdout)
  var trimmed = raw.replace(/^\s+|\s+$/g, "")

  if (!trimmed.length) {
    if (exitCode === 127) return { ok: false, error: "missing", code: "cli_missing" }
    return { ok: false, error: String(stderr || "no output"), code: "cli_error" }
  }

  var payload
  try { payload = JSON.parse(trimmed) }
  catch (e) {
    // A non-JSON body from a --json invocation means the binary is not the CLI
    // we expect, or it died mid-write.
    if (exitCode === 127) return { ok: false, error: "missing", code: "cli_missing" }
    return { ok: false, error: "badresponse", code: "cli_error" }
  }

  if (payload && payload.ok) {
    return {
      ok: true,
      data: payload.data === undefined ? null : payload.data,
      pagination: payload.context && payload.context.pagination ? payload.context.pagination : undefined
    }
  }

  return {
    ok: false,
    error: payload && payload.error ? String(payload.error) : "unknown",
    code: payload && payload.code ? String(payload.code) : "error",
    hint: payload && payload.hint ? String(payload.hint) : ""
  }
}

// Auth is the one failure the UI treats as a state rather than an error: it
// swaps the panel for a setup prompt instead of flashing a message.
function isAuthError(result) {
  return Boolean(result && !result.ok &&
    (result.code === "auth_required" || result.code === "auth_invalid" || result.code === "unauthorized"))
}
function isMissingCli(result) {
  return Boolean(result && !result.ok && result.code === "cli_missing")
}

// The entry a write command answers with, or null when there is none (a stop
// that discarded a zero-duration entry).
function timerEntryOf(result) {
  if (!result || !result.ok) return null
  var d = result.data
  if (!d) return null
  if (d.time_entry !== undefined) d = d.time_entry
  if (!d || !d.started_at) return null
  return d
}

// List commands answer with a bare array, or with the collection under a named
// key depending on the resource. Normalise both into an array.
function listOf(result, key) {
  if (!result || !result.ok) return []
  var d = result.data
  if (Array.isArray(d)) return d
  if (d && key && Array.isArray(d[key])) return d[key]
  if (d && Array.isArray(d.items)) return d.items
  return []
}
