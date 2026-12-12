// Runs the server over stdio against a made-up manual and checks what agents get back.
//   cd mcp && npm test         (node --test; set OPS_MANUAL_SERVER to test another build)
import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StdioClientTransport } from "@modelcontextprotocol/sdk/client/stdio.js";

const SERVER = process.env.OPS_MANUAL_SERVER || new URL("../server.mjs", import.meta.url).pathname;
let dir;
let client;

function page(file, front, body = "Body.") {
  fs.writeFileSync(path.join(dir, file), `---\n${front}\n---\n\n${body}\n`);
}

async function call(name, args = {}) {
  const res = await client.callTool({ name, arguments: args });
  return JSON.parse(res.content[0].text);
}

before(async () => {
  dir = fs.mkdtempSync(path.join(os.tmpdir(), "opsm-mcp-"));
  page("atlas.md", "title: Atlas\ncategory: Machines\nid: atlas\nchecks:\n  - app \"Safari\" 26.2\n  - port 2283 node: web\nowner: me");
  page("harbor.md", "title: Harbor\ncategory: Machines\nid: harbor\nchecks: cli gh 2.80.0");
  page("overview.md", "title: Machines overview\ncategory: Machines\nid: machines-overview");
  page("old.md", "title: Old box\ncategory: Machines\nid: old-box\nstatus: parked");
  page("bad.md", "title: Bad\ncategory: Machines\nid: ../escape");
  client = new Client({ name: "test", version: "1.0.0" });
  await client.connect(new StdioClientTransport({ command: process.execPath, args: [SERVER], env: { ...process.env, OPS_MANUAL_DIR: dir } }));
});

after(async () => {
  await client?.close();
  fs.rmSync(dir, { recursive: true, force: true });
});

// A13: checks come back as a list; an item with ":" stays an item.
test("get_document reads checks as a list", async () => {
  const doc = await call("get_document", { id: "atlas" });
  const checks = doc.properties.find((p) => p.key === "checks");
  assert.deepEqual(checks.value, ["app \"Safari\" 26.2", "port 2283 node: web"]);
  assert.equal(doc.properties.find((p) => p.key === "owner").value, "me");
  assert.ok(!doc.properties.some((p) => p.key.startsWith("- ")));
  const one = await call("get_document", { id: "harbor" });
  assert.deepEqual(one.properties.find((p) => p.key === "checks").value, ["cli gh 2.80.0"]);
});

// A17: counts like the app, status in summaries, ids checked.
test("parked and overview pages are not counted; ids are checked", async () => {
  const cats = await call("list_categories");
  assert.equal(cats.categories.find((c) => c.name === "Machines").count, 2);
  const list = await call("list_documents", { category: "Machines" });
  assert.equal(list.documents.find((d) => d.id === "old-box").status, "parked");
  assert.equal(list.documents.find((d) => d.id === "atlas").status, "active");
  assert.ok(!list.documents.some((d) => d.id === "../escape"));
  const stale = await call("get_stale");
  assert.ok(!stale.pages.some((p) => p.id === "old-box"));
  assert.equal((await call("get_document", { id: "../escape" })).error, "Not a document id");
});

// A14: a report starts on its own line when the file has no final newline.
test("report_change starts a fresh line", async () => {
  fs.mkdirSync(path.join(dir, "_inbox"), { recursive: true });
  const inbox = path.join(dir, "_inbox", "reports.md");
  fs.writeFileSync(inbox, "# Reports for the operator\n\n- [ ] 2026-12-01 10:00 UTC · goose · page: Atlas · page says \"a\"; now b");
  const res = await call("report_change", { agent: "test", page: "Harbor", what: "page says \"x\"; now y" });
  assert.equal(res.ok, true);
  const lines = fs.readFileSync(inbox, "utf8").trim().split("\n");
  assert.ok(lines.at(-2).endsWith("now b"));
  assert.ok(lines.at(-1).startsWith("- [ ] ") && lines.at(-1).includes("· test · page: Harbor"));
  assert.equal(res.open, 2);
});

// A19 and B5: the server's version is the app's; its texts name no person.
test("version and wording", async () => {
  const pkg = JSON.parse(fs.readFileSync(new URL("../package.json", import.meta.url), "utf8"));
  assert.equal(client.getServerVersion().version, pkg.version);
  const tools = await client.listTools();
  assert.ok(!JSON.stringify(tools).includes("Kika"));
  assert.ok(!(client.getInstructions() || "").includes("Kika"));
});

// Second review 4 and 6: the server says the app's version (project.yml), and so does the
// bundle that ships inside the app, so a release cannot carry an old one.
test("the server and the shipped bundle report project.yml's version", async () => {
  const yml = fs.readFileSync(new URL("../../project.yml", import.meta.url), "utf8");
  const want = yml.match(/^\s*MARKETING_VERSION:\s*"([^"]+)"/m)[1];
  assert.equal(client.getServerVersion().version, want);
  const bundle = new URL("../dist/ops-manual-mcp.mjs", import.meta.url).pathname;
  const other = new Client({ name: "test", version: "1.0.0" });
  await other.connect(new StdioClientTransport({ command: process.execPath, args: [bundle], env: { ...process.env, OPS_MANUAL_DIR: dir } }));
  try { assert.equal(other.getServerVersion().version, want, "mcp/dist is out of date: run scripts/bundle-mcp.sh"); }
  finally { await other.close(); }
});
