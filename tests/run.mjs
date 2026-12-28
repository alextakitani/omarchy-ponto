// Loads the .pragma library JS files by stripping the QML pragma, then exercises
// the pure layers. No Qt needed.
import { readFileSync } from "node:fs";
import vm from "node:vm";

function load(path) {
  const src = readFileSync(new URL(`../js/${path}`, import.meta.url), "utf8")
    .replace(/^\s*\.pragma\s+library\s*$/m, "");
  const ctx = { console };
  vm.createContext(ctx);
  vm.runInContext(src, ctx, { filename: path });
  return ctx;
}

let pass = 0, fail = 0;
const eq = (label, got, want) => {
  const g = JSON.stringify(got), w = JSON.stringify(want);
  if (g === w) pass++;
  else { fail++; console.log(`FAIL ${label}\n  got  ${g}\n  want ${w}`); }
};

const Cfg = load("config.js"), Api = load("api.js"), Fmt = load("format.js");

// ---------- config ----------
eq("clampInterval floor", Cfg.clampInterval(10), 5000);
eq("clampInterval default on junk", Cfg.clampInterval("x"), 30000);
eq("clampInterval ceiling", Cfg.clampInterval(99999999), 600000);
eq("reminder default", Cfg.clampReminderHours(undefined), 9);
eq("reminder zero disables", Cfg.clampReminderHours(0), 0);
eq("showDescription defaults on", Cfg.normalize({}).showDescription, true);
eq("showProject defaults off", Cfg.normalize({}).showProject, false);
// undefined (server default) and null (explicitly none) are DIFFERENT states.
eq("no default project key stays undefined", Cfg.normalize({}).defaultProjectId, undefined);
eq("explicit null survives", Cfg.normalize({defaultProjectId:null}).defaultProjectId, null);
eq("toEntry omits absent project", "defaultProjectId" in Cfg.toEntry("x", Cfg.normalize({})), false);
eq("toEntry keeps explicit null", Cfg.toEntry("x", Cfg.normalize({defaultProjectId:null})).defaultProjectId, null);
eq("elide middle keeps tail", Cfg.elide("Refactor billing importer part 2", 20), "Refactor b…er part 2");
eq("elide leaves short alone", Cfg.elide("Short", 20), "Short");

// ---------- api: argv ----------
eq("list argv", Api.timerList(), ["ponto","--json","timer","list"]);
eq("profile threads through", Api.timerList("dev"), ["ponto","--json","--profile","dev","timer","list"]);
eq("stop names the entry", Api.timerStop("", 7), ["ponto","--json","timer","stop","7"]);
// The three project states must produce three different command lines.
eq("start with project", Api.timerStart("", {project_id: 7}),
   ["ponto","--json","timer","start","--project","7"]);
eq("start explicitly with none", Api.timerStart("", {project_id: null}),
   ["ponto","--json","timer","start","--no-project"]);
eq("start lets server default", Api.timerStart("", {}),
   ["ponto","--json","timer","start"]);
eq("start carries description", Api.timerStart("", {description:"Fix bug", project_id:3}),
   ["ponto","--json","timer","start","--description","Fix bug","--project","3"]);
eq("entry list since", Api.entryList("", {since:"2026-08-24T00:00:00-03:00", perPage:100}),
   ["ponto","--json","entry","list","--since","2026-08-24T00:00:00-03:00","--per-page","100"]);
// billable:false must not be dropped as a falsy value.
eq("billable true", Api.entryUpdate("",5,{billable:true}).includes("--billable"), true);
eq("billable false uses --not-billable", Api.entryUpdate("",5,{billable:false}).includes("--not-billable"), true);
eq("billable absent sends neither",
   Api.entryUpdate("",5,{}).some(a=>a.startsWith("--billable")||a.startsWith("--not-billable")), false);
eq("tags repeat the flag", Api.entryUpdate("",5,{tag_ids:[1,2]}),
   ["ponto","--json","entry","update","5","--tag","1","--tag","2"]);
eq("new tags repeat too", Api.entryCreate("",{new_tags:["deep work"]}),
   ["ponto","--json","entry","create","--new-tag","deep work"]);
eq("delete argv", Api.entryDelete("", 9), ["ponto","--json","entry","delete","9"]);

// ---------- api: envelope ----------
// The CLI exits 0 even when the operation failed — exit code alone is never success.
const authFail = Api.parse(0, JSON.stringify({ok:false,error:"No API token configured",code:"auth_required",hint:"Run ponto auth login"}), "");
eq("failed op with exit 0 is not ok", authFail.ok, false);
eq("auth code surfaces", authFail.code, "auth_required");
eq("isAuthError", Api.isAuthError(authFail), true);
eq("hint kept", authFail.hint, "Run ponto auth login");
eq("ok envelope", Api.parse(0, '{"ok":true,"data":{"id":1}}', "").data, {id:1});
eq("pagination lifted", Api.parse(0, '{"ok":true,"data":[],"context":{"pagination":{"total":7}}}',"").pagination, {total:7});
eq("missing binary", Api.parse(127, "", "command not found").code, "cli_missing");
// Real exit codes from the CLI's published rubric: 3 = auth_required,
// 1 = usage, 6 = network, 127 = binary not found. Every code except 127 still
// carries a JSON envelope, so the envelope wins whenever it parses.
eq("exit 3 with envelope still reads the envelope",
   Api.parse(3, JSON.stringify({ok:false,error:"No API token configured",code:"auth_required"}), "").code,
   "auth_required");
eq("exit 1 usage error surfaces its code",
   Api.parse(1, JSON.stringify({ok:false,error:"unknown command",code:"usage"}), "").code, "usage");
eq("exit 6 network error surfaces its code",
   Api.parse(6, JSON.stringify({ok:false,error:"connection refused",code:"network"}), "").code, "network");
eq("exit 3 never reads as ok",
   Api.parse(3, JSON.stringify({ok:false,error:"x",code:"auth_required"}), "").ok, false);
// A success envelope stays a success even if the process exits non-zero.
eq("envelope ok wins over exit code",
   Api.parse(3, '{"ok":true,"data":{"id":1}}', "").ok, true);
eq("isMissingCli", Api.isMissingCli(Api.parse(127,"","")), true);
eq("garbage output", Api.parse(0, "not json", "").code, "cli_error");
eq("empty output", Api.parse(1, "", "boom").code, "cli_error");

// timer status shapes: entry, wrapped entry, and idle
eq("timer entry direct", Api.timerEntryOf(Api.parse(0,'{"ok":true,"data":{"id":3,"started_at":"x"}}',"")).id, 3);
eq("timer entry wrapped", Api.timerEntryOf(Api.parse(0,'{"ok":true,"data":{"time_entry":{"id":4,"started_at":"x"}}}',"")).id, 4);
eq("idle null data", Api.timerEntryOf(Api.parse(0,'{"ok":true,"data":null}',"")), null);
eq("idle empty object", Api.timerEntryOf(Api.parse(0,'{"ok":true,"data":{}}',"")), null);
eq("failed status is not running", Api.timerEntryOf(authFail), null);
eq("list bare array", Api.listOf(Api.parse(0,'{"ok":true,"data":[{"id":1}]}',""),"projects").length, 1);
eq("list under key", Api.listOf(Api.parse(0,'{"ok":true,"data":{"projects":[{"id":1}]}}',""),"projects").length, 1);
eq("list on failure is empty", Api.listOf(authFail,"projects"), []);

// ---------- several timers, one per client ----------
const two = [{ id: 2 }, { id: 1 }];
eq("newest shows by default", Fmt.pickTimer(two, null), { id: 2 });
eq("the picked one shows", Fmt.pickTimer(two, 1), { id: 1 });
eq("a stopped pick falls back", Fmt.pickTimer(two, 9), { id: 2 });
eq("nothing running", Fmt.pickTimer([], 1), null);

// ---------- format ----------
eq("elapsedShort minutes", Fmt.elapsedShort(5*60000), "5m");
eq("elapsedShort hours pads", Fmt.elapsedShort(3600000 + 5*60000), "1h05");
eq("elapsedClock", Fmt.elapsedClock(3600000 + 2*60000 + 3000), "1:02:03");
eq("durationHM rounds up to hour", Fmt.durationHM(3600000 - 1000), "1h00");
eq("negative clamps", Fmt.elapsedShort(-5), "0m");

// ---------- timezone: the user's zone decides every boundary ----------
// The app groups by started_at.in_time_zone(user.time_zone) and never splits an
// entry at midnight (Q6). These lock the bar to the same calendar.
const SP = -180;   // America/Sao_Paulo, minutes east of UTC
const TOKYO = 540; // Asia/Tokyo

// 2026-08-27T02:00Z is the 26th in Sao Paulo and the 27th in Tokyo. The same
// instant must land in different day buckets for different users.
const lateNight = Date.parse("2026-08-27T02:00:00Z");
eq("day boundary in Sao Paulo", Fmt.toLocalInput(lateNight, SP), "2026-08-26 23:00");
eq("day boundary in Tokyo",     Fmt.toLocalInput(lateNight, TOKYO), "2026-08-27 11:00");
eq("start of day differs by zone",
   Fmt.startOfDayMs(lateNight, SP) === Fmt.startOfDayMs(lateNight, TOKYO), false);
eq("same instant, different calendar day",
   Fmt.sameDayMs(lateNight, Date.parse("2026-08-26T12:00:00Z"), SP), true);
eq("...and not the same day in Tokyo",
   Fmt.sameDayMs(lateNight, Date.parse("2026-08-26T12:00:00Z"), TOKYO), false);

// Week start, reckoned in the user's zone regardless of where the bar runs.
const sunSP = Date.parse("2026-08-24T01:00:00Z");   // Sun 23rd 22:00 in Sao Paulo
eq("Sunday -> previous Monday (SP)", Fmt.toLocalInput(Fmt.startOfWeekMs(sunSP, SP), SP), "2026-08-17 00:00");
const monSP = Date.parse("2026-08-24T12:00:00Z");   // Mon 24th 09:00 in Sao Paulo
eq("Monday -> itself (SP)", Fmt.toLocalInput(Fmt.startOfWeekMs(monSP, SP), SP), "2026-08-24 00:00");
// Sunday 22:00 in SP is already Monday in Tokyo, so its week starts later.
eq("same instant, later week in Tokyo",
   Fmt.toLocalInput(Fmt.startOfWeekMs(sunSP, TOKYO), TOKYO), "2026-08-24 00:00");

// The CLI rejects a bare date; the offset is mandatory and must be the USER'S.
eq("week ISO is midnight with the user's offset",
   Fmt.startOfWeekISO(monSP, SP), "2026-08-24T00:00:00-03:00");
eq("week ISO in Tokyo carries +09:00",
   Fmt.startOfWeekISO(monSP, TOKYO).endsWith("+09:00"), true);
eq("week ISO always has an offset",
   /[+-]\d{2}:\d{2}$/.test(Fmt.startOfWeekISO(monSP, SP)), true);

// Unknown zone falls back to this machine rather than guessing UTC.
eq("undefined offset falls back to local",
   Fmt.startOfWeekISO(monSP, undefined), Fmt.startOfWeekISO(monSP, -new Date(monSP).getTimezoneOffset()));

// clockOf reads the row's time in the user's zone.
eq("clockOf in SP", Fmt.clockOf("2026-08-27T02:00:00Z", SP), "23:00");
eq("clockOf in Tokyo", Fmt.clockOf("2026-08-27T02:00:00Z", TOKYO), "11:00");

// calendarDate hands a formatter the user's day in the LOCAL slots. Qt's
// formatters read local fields, so a wall-clock Date would print the machine's
// day — off by one at either end of the day.
const calSP = Fmt.calendarDate(lateNight, SP);
eq("calendarDate exposes the user's day locally", calSP.getDate(), 26);
eq("calendarDate month is the user's", calSP.getMonth(), 7);
const calTokyo = Fmt.calendarDate(lateNight, TOKYO);
eq("calendarDate in Tokyo is the next day", calTokyo.getDate(), 27);
eq("calendarDate is midnight", calSP.getHours(), 0);

const now = Date.parse("2026-08-27T12:00:00Z");
eq("running duration uses now", Fmt.entryDurationMs({started_at:"2026-08-27T11:00:00Z"}, now), 3600000);
eq("stopped uses ended_at", Fmt.entryDurationMs({started_at:"2026-08-27T11:00:00Z",ended_at:"2026-08-27T11:30:00Z"}, now), 1800000);
eq("garbage date is zero", Fmt.entryDurationMs({started_at:"nope"}, now), 0);
eq("isRunning", Fmt.isRunning({started_at:"x"}), true);
eq("isRunning false when ended", Fmt.isRunning({started_at:"x",ended_at:"y"}), false);

const grouped = Fmt.groupByDay([
  {id:1, started_at:"2026-08-25T09:00:00-03:00", ended_at:"2026-08-25T10:00:00-03:00"},
  {id:2, started_at:"2026-08-26T09:00:00-03:00", ended_at:"2026-08-26T11:00:00-03:00"},
  {id:3, started_at:"2026-08-26T14:00:00-03:00", ended_at:"2026-08-26T14:30:00-03:00"},
], Date.parse("2026-08-27T12:00:00-03:00"), SP);
eq("two day buckets", grouped.length, 2);
eq("newest day first", grouped[0].entries.map(e=>e.id), [3,2]);
eq("day total sums", grouped[0].totalMs, 2.5*3600000);
// The bucket's `date` carries the user's calendar fields in its UTC slots.
eq("bucket date is the user's day", grouped[0].date.getUTCDate(), 26);

// The Q6 rule: an entry that crosses midnight belongs entirely to the day it
// STARTED in, never split.
const crossing = Fmt.groupByDay([
  {id:9, started_at:"2026-08-26T23:30:00-03:00", ended_at:"2026-08-27T01:30:00-03:00"},
], Date.parse("2026-08-27T12:00:00-03:00"), SP);
eq("midnight-crossing entry is one bucket", crossing.length, 1);
eq("...filed under the day it started", crossing[0].date.getUTCDate(), 26);
eq("...with its whole duration", crossing[0].totalMs, 2*3600000);

// The same ledger seen from a different zone regroups, as the app would.
const fromTokyo = Fmt.groupByDay([
  {id:1, started_at:"2026-08-26T23:00:00-03:00", ended_at:"2026-08-26T23:30:00-03:00"},
], Date.parse("2026-08-27T12:00:00-03:00"), TOKYO);
eq("late SP evening is next day in Tokyo", fromTokyo[0].date.getUTCDate(), 27);

// Round trip through the user's zone must not shift the clock.
eq("round trip in SP", Fmt.toLocalInput(Fmt.parseLocalInput("2026-08-27 14:35", SP), SP), "2026-08-27 14:35");
eq("round trip in Tokyo", Fmt.toLocalInput(Fmt.parseLocalInput("2026-08-27 14:35", TOKYO), TOKYO), "2026-08-27 14:35");
// The same wall clock is a different instant in each zone — 12h apart here.
eq("same wall clock, different instant",
   Fmt.parseLocalInput("2026-08-27 14:35", TOKYO) - Fmt.parseLocalInput("2026-08-27 14:35", SP),
   -12 * 3600000);
eq("parsed value is a real instant sent with the user's offset",
   Fmt.isoWithOffset(Fmt.parseLocalInput("2026-08-27 09:00", SP), SP), "2026-08-27T09:00:00-03:00");
eq("rejects overflow date", Fmt.parseLocalInput("2026-02-31 10:00", SP), null);
eq("rejects junk", Fmt.parseLocalInput("tomorrow", SP), null);
eq("rejects impossible hour", Fmt.parseLocalInput("2026-08-27 25:00", SP), null);
eq("accepts T separator", Fmt.toLocalInput(Fmt.parseLocalInput("2026-08-27T09:05", SP), SP), "2026-08-27 09:05");

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
