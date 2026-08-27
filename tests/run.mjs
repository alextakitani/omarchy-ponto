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
eq("status argv", Api.timerStatus(), ["ponto","--json","timer","status"]);
eq("profile threads through", Api.timerStatus("dev"), ["ponto","--json","--profile","dev","timer","status"]);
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

// ---------- format ----------
eq("elapsedShort minutes", Fmt.elapsedShort(5*60000), "5m");
eq("elapsedShort hours pads", Fmt.elapsedShort(3600000 + 5*60000), "1h05");
eq("elapsedClock", Fmt.elapsedClock(3600000 + 2*60000 + 3000), "1:02:03");
eq("durationHM rounds up to hour", Fmt.durationHM(3600000 - 1000), "1h00");
eq("negative clamps", Fmt.elapsedShort(-5), "0m");

const sun = new Date(2026, 7, 23, 22, 0, 0);   // Sunday
eq("Sunday -> previous Monday", Fmt.startOfWeek(sun).getDate(), 17);
eq("Monday -> itself", Fmt.startOfWeek(new Date(2026,7,24,9,0,0)).getDate(), 24);
// The CLI rejects a bare date; the offset is mandatory.
eq("week ISO carries offset", /[+-]\d{2}:\d{2}$/.test(Fmt.startOfWeekISO(new Date(2026,7,24))), true);
eq("week ISO is midnight", Fmt.startOfWeekISO(new Date(2026,7,24)).includes("T00:00:00"), true);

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
], Date.parse("2026-08-27T12:00:00-03:00"));
eq("two day buckets", grouped.length, 2);
eq("newest day first", grouped[0].entries.map(e=>e.id), [3,2]);
eq("day total sums", grouped[0].totalMs, 2.5*3600000);

const rt = Fmt.parseLocalInput(Fmt.toLocalInput(new Date(2026,7,27,14,35,0)));
eq("round trip keeps hour", rt.getHours(), 14);
eq("round trip keeps minute", rt.getMinutes(), 35);
eq("rejects overflow date", Fmt.parseLocalInput("2026-02-31 10:00"), null);
eq("rejects junk", Fmt.parseLocalInput("tomorrow"), null);
eq("accepts T separator", Fmt.parseLocalInput("2026-08-27T09:05").getMinutes(), 5);

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
