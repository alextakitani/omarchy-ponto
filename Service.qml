import QtQuick
import Quickshell
import Quickshell.Io
import "js/config.js" as Cfg
import "js/api.js" as Api
import "js/format.js" as Fmt

// The whole conversation with Ponto, and the timer state that comes out of it.
// The bar widget and every panel tab read this; none of them spawn a process.
//
// Every call shells out to the `ponto` CLI with --json. The CLI owns the token
// (mode 600 or the system keyring), the named profiles and pagination, so this
// plugin never holds a credential — there is nothing here for `ps aux` to leak
// and nothing to keep out of shell.json.
Item {
  id: root

  // Assigned by the shell for a `service` kind; part of the contract.
  property string omarchyPath: ""
  property var shell: null
  property var manifest: null
  property var pluginRegistry: null

  property var settings: ({})
  readonly property var cfg: Cfg.normalize(settings)

  // --- state ---------------------------------------------------------------

  property var timers: []                  // every running entry, newest first
  property var selectedId: null            // the one the user picked, if any
  // The running entry on show in the bar and the panel, or null.
  readonly property var timerEntry: Fmt.pickTimer(timers, selectedId)
  property var projects: []
  property var tags: []
  property var tasks: []                   // for the currently selected project
  property var entries: []                 // this week's ledger

  // "" | auth | missing | <server sentence>. Auth and a missing binary are
  // STATES the panel renders as guidance, not errors it flashes.
  property string lastError: ""
  property string lastHint: ""
  property bool authOk: false
  property bool cliMissing: false
  property bool everLoaded: false
  property bool busy: false

  readonly property bool running: Fmt.isRunning(timerEntry)
  readonly property bool ready: authOk && !cliMissing

  // Local clock between polls: the CLI is asked every intervalMs, and in
  // between `nowMs` ticks so the elapsed reading advances smoothly instead of
  // jumping once per poll.
  property double nowMs: 0
  readonly property double elapsedMs: running ? Fmt.entryDurationMs(timerEntry, nowMs) : 0
  readonly property double weekTotalMs: Fmt.totalMs(entries, nowMs)
  readonly property var days: Fmt.groupByDay(entries, nowMs, tzOffsetMinutes)

  readonly property double todayTotalMs: {
    var list = days
    var stamp = nowMs || Date.now()
    var total = list.length && Fmt.sameDayMs(list[0].key, stamp, tzOffsetMinutes) ? list[0].totalMs : 0
    // The ledger only refreshes on local actions or while the panel is open, so
    // a timer started elsewhere may not be in it yet — count it anyway.
    timers.forEach(function (t) {
      if (!entries.some(function (e) { return e.id === t.id })
          && Fmt.sameDayMs(Date.parse(t.started_at), stamp, tzOffsetMinutes))
        total += Fmt.entryDurationMs(t, stamp)
    })
    return total
  }

  // --- the user's timezone -------------------------------------------------
  // The app files every entry under the day its started_at falls on IN THE
  // USER'S ZONE (Q6), so the bar has to reckon days the same way or its ledger
  // disagrees with the app's for the same entries — visibly so at either end of
  // the day, and for anyone running the bar away from home.
  //
  // `undefined` means not resolved yet; format.js then falls back to this
  // machine, which is right often enough to be a sane default and is replaced
  // as soon as the zone is known.
  property var tzOffsetMinutes: undefined
  property string timeZone: ""

  // The zone is an IANA name and QML has no Intl to convert one, so the offset
  // is resolved by the system: `date` knows the tz database, including the DST
  // rule in force at that instant. Resolved for NOW, which is what a bar
  // showing this week needs; a ledger spanning a DST change is off by an hour
  // at the boundary, and correcting that needs a per-entry lookup this does not
  // do yet.
  Process {
    id: tzResolver
    stdout: StdioCollector { id: tzOut }
    onExited: function (code) {
      if (code !== 0) return
      var minutes = parseInt(String(tzOut.text || "").replace(/^\s+|\s+$/g, ""), 10)
      if (isFinite(minutes)) root.tzOffsetMinutes = minutes
    }
  }

  function resolveTimeZone(name) {
    var zone = String(name || "").replace(/^\s+|\s+$/g, "")
    if (!zone.length) return
    root.timeZone = zone
    // %z is like "-0300"; convert to minutes east of UTC. Passing the zone as
    // an argument rather than interpolating it keeps a hostile value out of the
    // shell's parsing.
    tzResolver.command = ["sh", "-c",
      "TZ=\"$1\" date +%z | awk '{s=substr($0,1,1); h=substr($0,2,2)+0; m=substr($0,4,2)+0; " +
      "v=h*60+m; if (s==\"-\") v=-v; print v}'",
      "sh", zone]
    tzResolver.running = true
  }

  signal actionFailed(string what, string error)
  signal actionSucceeded(string what)

  // Desktop notification via notify-send: the shell exposes no send API, and
  // its own notification service explicitly recognises notify-send as a
  // first-class sender. -a names us so the entry is attributable, and a
  // replace-id keeps a repeat nudge from stacking.
  Process { id: notifier }
  function notify(title, message) {
    notifier.command = ["notify-send", "-a", "Ponto", "-i", "clock",
                        String(title), String(message)]
    notifier.running = true
  }

  // --- running commands ----------------------------------------------------
  // One process instance PER KIND, each with its own callback slot. Sharing a
  // single process would drop whichever request arrived second, and keying the
  // reply by anything other than the instance itself lets a slow reply be
  // attributed to the wrong caller.
  property var runners: ({})

  function run(kind, argv, callback) {
    var runner = runners[kind]
    if (!runner) {
      runner = runnerComponent.createObject(root, { kind: kind })
      var next = {}
      for (var k in runners) next[k] = runners[k]
      next[kind] = runner
      runners = next
    }
    runner.start(argv, callback)
  }

  Component {
    id: runnerComponent

    Item {
      id: runner
      required property string kind
      property var callback: null

      function start(argv, cb) {
        if (proc.running) return          // one in flight per kind
        runner.callback = cb || null
        proc.command = argv
        proc.running = true
      }

      Process {
        id: proc
        stdout: StdioCollector { id: outCollector }
        stderr: StdioCollector { id: errCollector }
        onExited: function (code) {
          var result = Api.parse(code, String(outCollector.text || ""),
                                       String(errCollector.text || ""))
          root.absorb(result)
          var cb = runner.callback
          runner.callback = null
          if (cb) cb(result)
        }
      }
    }
  }

  // Auth and a missing binary are sticky conditions, not per-call errors: they
  // stay on screen until a later call proves otherwise.
  function absorb(result) {
    if (Api.isMissingCli(result)) { cliMissing = true; lastError = "missing"; return }
    cliMissing = false
    if (Api.isAuthError(result)) {
      authOk = false
      lastError = "auth"
      lastHint = result.hint || ""
      return
    }
    if (result.ok) { authOk = true; lastError = ""; lastHint = "" }
  }

  // --- timer ---------------------------------------------------------------

  function applyTimers(list) {
    root.timers = list
    everLoaded = true
    // A timer stopped elsewhere (app, phone, CLI) must clear the reminder
    // window too, or the next long session inherits a stale snooze.
    if (!list.length) { snoozeUntil = 0; remindedId = null }
  }

  function dropTimer(id) {
    applyTimers(timers.filter(function (t) { return t.id !== id }))
  }

  // A running entry the server just answered with: replace it in place, or put
  // a new one first, as the CLI does.
  function putTimer(entry) {
    var known = timers.some(function (t) { return t.id === entry.id })
    applyTimers(known ? timers.map(function (t) { return t.id === entry.id ? entry : t })
                      : [entry].concat(timers))
  }

  function selectTimer(id) { selectedId = id }

  function projectName(entry) {
    var found = projects.filter(function (p) { return entry && p.id === entry.project_id })
    return found.length ? found[0].name : ""
  }

  function refreshTimer(callback) {
    run("timer", Api.timerList(cfg.profile), function (res) {
      if (res.ok) applyTimers(Api.listOf(res, "time_entries"))
      if (callback) callback(res)
    })
  }

  function startTimer(attrs, callback) {
    var a = attrs || {}
    busy = true
    run("timerWrite", Api.timerStart(cfg.profile, a), function (res) {
      busy = false
      if (!res.ok) {
        // That client already has one running: resync, and say so, because
        // other timers on screen make a silent refusal look like a dead button.
        if (res.code === "conflict") refreshTimer()
        actionFailed("start", res.error)
        if (callback) callback(res)
        return
      }

      var entry = Api.timerEntryOf(res)
      if (entry) { putTimer(entry); selectTimer(entry.id) }

      // `timer start` takes neither tags nor billable — a follow-up update
      // carries them. A failed update does NOT undo the start: the timer is
      // running, and discarding it would lose real time. Surface a warning
      // instead, exactly as the extension does.
      var extras = {}
      if (a.tag_ids && a.tag_ids.length) extras.tag_ids = a.tag_ids
      if (a.new_tags && a.new_tags.length) extras.new_tags = a.new_tags
      if (a.billable !== undefined && entry && a.billable !== entry.billable) extras.billable = a.billable

      if (!Object.keys(extras).length || !entry) { loadWeek(); if (callback) callback(res); return }

      run("entryWrite", Api.entryUpdate(cfg.profile, entry.id, extras), function (patch) {
        if (patch.ok) putTimer(Api.timerEntryOf(patch) || entry)
        else actionFailed("extras", patch.error)
        loadWeek()
        if (callback) callback(res)
      })
    })
  }

  // Stops the timer on show.
  function stopTimer(callback) {
    if (!running) return
    var id = timerEntry.id
    busy = true
    run("timerWrite", Api.timerStop(cfg.profile, id), function (res) {
      busy = false
      // Already stopped elsewhere is the same end state, not a failure.
      if (res.ok || res.code === "not_found") { dropTimer(id); loadWeek() }
      else actionFailed("stop", res.error)
      if (callback) callback(res)
    })
  }

  function updateEntry(id, attrs, callback) {
    run("entryWrite", Api.entryUpdate(cfg.profile, id, attrs), function (res) {
      if (res.ok) {
        var entry = Api.timerEntryOf(res)
        if (entry && !entry.ended_at) putTimer(entry)
        else refreshTimer()
        loadWeek()
      } else actionFailed("update", res.error)
      if (callback) callback(res)
    })
  }

  function createEntry(attrs, callback) {
    run("entryWrite", Api.entryCreate(cfg.profile, attrs), function (res) {
      if (res.ok) { actionSucceeded("create"); loadWeek() }
      else actionFailed("create", res.error)
      if (callback) callback(res)
    })
  }

  function deleteEntry(id, callback) {
    run("entryWrite", Api.entryDelete(cfg.profile, id), function (res) {
      if (res.ok) {
        dropTimer(id)
        loadWeek()
      } else actionFailed("delete", res.error)
      if (callback) callback(res)
    })
  }

  function duplicateEntry(id, callback) {
    run("entryWrite", Api.entryDuplicate(cfg.profile, id), function (res) {
      if (res.ok) {
        var entry = Api.timerEntryOf(res)
        if (entry) { putTimer(entry); selectTimer(entry.id) }
        loadWeek()
      } else {
        if (res.code === "conflict") refreshTimer()
        actionFailed("duplicate", res.error)
      }
      if (callback) callback(res)
    })
  }

  // Toggle used by the bar click and by the global keybinding. Honours the
  // configured default: undefined lets the server pick, null means none.
  function toggle() {
    if (running) stopTimer()
    else startTimer({ description: "", project_id: cfg.defaultProjectId })
  }

  // --- catalog and ledger --------------------------------------------------

  function loadCatalog() {
    run("projects", Api.projectList(cfg.profile), function (res) {
      if (res.ok) root.projects = Api.listOf(res, "projects").filter(function (p) { return !p.archived_at })
    })
    run("tags", Api.tagList(cfg.profile), function (res) {
      if (res.ok) root.tags = Api.listOf(res, "tags").filter(function (t) { return !t.archived_at })
    })
  }

  function loadTasks(projectId) {
    if (!projectId) { root.tasks = []; return }
    run("tasks", Api.taskList(cfg.profile, projectId), function (res) {
      if (res.ok) root.tasks = Api.listOf(res, "tasks").filter(function (t) { return !t.archived_at })
    })
  }

  function createTag(name, callback) {
    run("tagWrite", Api.tagCreate(cfg.profile, name), function (res) {
      if (res.ok && res.data) {
        var next = root.tags.slice()
        next.push(res.data)
        root.tags = next
      } else if (!res.ok) actionFailed("tag", res.error)
      if (callback) callback(res)
    })
  }

  // The week is filtered SERVER-side by --since = Monday 00:00 local (a full
  // ISO stamp with offset; the server rejects a bare date), so the total is
  // exact regardless of pagination and only the week travels.
  function loadWeek() {
    run("ledger", Api.entryList(cfg.profile,
        { since: Fmt.startOfWeekISO(Date.now(), tzOffsetMinutes), perPage: 100, all: true }),
        function (res) { if (res.ok) root.entries = Api.listOf(res, "time_entries") })
  }

  function checkAuth(callback) {
    run("auth", Api.authStatus(cfg.profile), function (res) {
      if (res.ok) {
        var d = res.data || {}
        root.authOk = d.authenticated !== false
        if (!root.authOk) root.lastError = "auth"
      }
      if (callback) callback(res)
    })
  }

  // The zone is asked for once per session and cached: it changes when the user
  // edits their profile, not while a bar is up.
  function loadPreferences() {
    run("prefs", Api.preferences(cfg.profile), function (res) {
      if (!res.ok || !res.data) return
      if (res.data.time_zone) root.resolveTimeZone(res.data.time_zone)
    })
  }

  function refreshAll() {
    refreshTimer(function (res) {
      if (!res.ok) return                  // auth/missing already absorbed
      // The zone first: the week window is computed from it, so asking for the
      // ledger before it resolves would use the machine's clock and then have
      // to be re-fetched.
      if (root.tzOffsetMinutes === undefined) loadPreferences()
      loadWeek()
      loadCatalog()
    })
  }

  // A late-arriving zone re-cuts the week; refetch so the window matches.
  onTzOffsetMinutesChanged: if (everLoaded) loadWeek()

  // --- forgotten-timer reminder -------------------------------------------
  // Mirrors the extension: warn once per window, and silence the window AT
  // CREATION. Without that, the 1-second tick recreates the notification on
  // every tick once past the threshold, and dismissing it does nothing.
  property double snoozeUntil: 0
  property var remindedId: null

  function checkReminder() {
    if (!running || !cfg.reminderHours) return
    if (nowMs < snoozeUntil) return
    // The longest-running one, whichever is on show: that is the forgotten one.
    var oldest = timers.reduce(function (a, b) {
      return Date.parse(b.started_at) < Date.parse(a.started_at) ? b : a
    })
    if (Fmt.entryDurationMs(oldest, nowMs) < cfg.reminderHours * 3600000) return

    snoozeUntil = nowMs + cfg.reminderHours * 3600000
    remindedId = oldest.id
    notify(qsTr("Timer still running"),
           (oldest.description || qsTr("No description"))
           + " — " + Fmt.elapsedShort(Fmt.entryDurationMs(oldest, nowMs)))
  }

  function snooze() { snoozeUntil = nowMs + (cfg.reminderHours || 1) * 3600000 }

  // --- clocks --------------------------------------------------------------

  // 1s local tick: advances the displayed clock and drives the reminder check.
  // Pure arithmetic on a timestamp — no process, no I/O.
  Timer {
    interval: 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: { root.nowMs = Date.now(); root.checkReminder() }
  }

  // CLI poll. Faster while running (the entry can be edited elsewhere), slower
  // when idle — but never off, so a timer started from the app or the phone
  // reaches the bar without a click. The ledger is polled too: today's total
  // in the tooltip must see entries stopped or logged elsewhere, and a new day.
  // Each poll is a subprocess, hence the deliberately unaggressive idle floor.
  Timer {
    interval: root.running ? root.cfg.intervalMs : Math.max(root.cfg.intervalMs, 60000)
    running: !root.cliMissing
    repeat: true
    onTriggered: { root.refreshTimer(); root.loadWeek() }
  }

  Component.onCompleted: refreshAll()
  onCfgChanged: refreshAll()
}
