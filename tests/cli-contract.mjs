// Checks the argv this plugin builds against the REAL `ponto` binary: every
// subcommand exists and every flag it emits is accepted. Skips cleanly when the
// CLI is not installed, so it never blocks someone reading the repo.
import { readFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
import vm from "node:vm";

function load(path) {
  const src = readFileSync(new URL(`../js/${path}`, import.meta.url), "utf8")
    .replace(/^\s*\.pragma\s+library\s*$/m, "");
  const ctx = { console };
  vm.createContext(ctx);
  vm.runInContext(src, ctx, { filename: path });
  return ctx;
}
const Api = load("api.js");

function help(argv) {
  return execFileSync("ponto", [...argv, "--help"], { encoding: "utf8", stdio: ["ignore","pipe","pipe"] });
}

try { execFileSync("ponto", ["--version"], { stdio: "ignore" }); }
catch { console.log("SKIP: ponto CLI not on PATH"); process.exit(0); }

// Every command the plugin can issue, with representative arguments.
const CASES = [
  ["timer list",       Api.timerList("")],
  ["timer start",      Api.timerStart("", {description:"x", project_id:1, task_id:2})],
  ["timer start none", Api.timerStart("", {project_id:null})],
  ["timer stop",       Api.timerStop("", 5)],
  ["entry list",       Api.entryList("", {since:"2026-08-24T00:00:00-03:00", perPage:100, all:true})],
  ["entry create",     Api.entryCreate("", {description:"x", project_id:1, task_id:2,
                         started_at:"2026-08-27T09:00:00-03:00", ended_at:"2026-08-27T10:00:00-03:00",
                         billable:true, tag_ids:[1], new_tags:["deep"]})],
  ["entry create nb",  Api.entryCreate("", {billable:false, project_id:null})],
  ["entry update",     Api.entryUpdate("", 5, {description:"x", billable:false, tag_ids:[1,2]})],
  ["entry delete",     Api.entryDelete("", 5)],
  ["entry duplicate",  Api.entryDuplicate("", 5)],
  ["project list",     Api.projectList("")],
  ["task list",        Api.taskList("", 1)],
  ["tag list",         Api.tagList("")],
  ["tag create",       Api.tagCreate("", "deep work")],
  ["auth status",      Api.authStatus("")],
];

let fail = 0;
for (const [label, argv] of CASES) {
  // argv[0] is the binary; the rest is what we pass through.
  const rest = argv.slice(1);
  // Subcommand words are the leading non-flag tokens after global flags.
  const sub = [];
  for (let i = 0; i < rest.length; i++) {
    const a = rest[i];
    if (a.startsWith("--")) { if (a === "--profile" || a === "--json") { if (a === "--profile") i++; continue; } break; }
    sub.push(a);
  }
  let text;
  try { text = help(sub.filter(s => !/^\d+$/.test(s))); }
  catch (e) { console.log(`FAIL ${label}: subcommand '${sub.join(" ")}' not accepted`); fail++; continue; }

  const flags = new Set([...text.matchAll(/(--[a-z][a-z-]*)/g)].map(m => m[1]));
  for (const a of rest) {
    if (!a.startsWith("--")) continue;
    if (!flags.has(a)) { console.log(`FAIL ${label}: flag ${a} not accepted by 'ponto ${sub.join(" ")}'`); fail++; }
  }
}

console.log(fail ? `\n${fail} contract mismatches` : "\nCLI contract OK: every command and flag accepted");
process.exit(fail ? 1 : 0);
