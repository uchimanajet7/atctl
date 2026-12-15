// Exercise the same file handlers, renderer and download buttons as the local page.
// The DOM below records the generated elements and Blobs. It does not test layout.
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import { access, readFile } from "node:fs/promises";
import { basename } from "node:path";
import vm from "node:vm";

const root = new URL("../", import.meta.url);
const html = await readFile(new URL("compare-lte-signals.html", root), "utf8");
const [markup, script] = html.split(/<script>|<\/script>/);
for (const [, href] of markup.matchAll(/href="(\.\.?\/[^"]+)"/g)) {
  await access(new URL(href, root));
}
// Read the guide independently of the result tables populated by the viewer.
const guide = markup.match(/<details\b[^>]*\bid="preparation"[^>]*>([\s\S]*?)<\/details>/)[1];
const commandTables = [...guide.matchAll(/<table\b[^>]*>([\s\S]*?)<\/table>/g)];
assert.equal(commandTables.length, 2);
const expectedGroups = [
  [["AT", "AT+CGMM"], ['AT+QOPSCFG="scancontrol"', 'AT+QCFG="nwscanmode"', 'AT+QENG="servingcell"'],
   ['AT+QOPSCFG="scancontrol",2'], ['AT+QOPSCFG="displayrssi",1'], ["AT+QOPS"],
   ["AT+CPIN?", "AT+QCCID"], ["AT+COPS=?"], ["AT+CFUN=1,1"]],
  [["AT+QIACT?", "AT+QIACT=1"], ["AT+QPING"], ["AT+QNTP"],
   ['AT+QICFG="dns/cache"', "AT+QIDNSGIP"], ["AT+QIOPEN", "AT+QISEND", "AT+QIRD", "AT+QICLOSE"]]
];
for (const [index, [, table]] of commandTables.entries()) {
  assert.match(table, /<caption>[^<]+<\/caption>/);
  assert.equal(table.match(/<th scope="col">/g)?.length, 3);
  const rows = [...table.matchAll(/<tr><th scope="row">([^<]+)<\/th><td>(.*?)<\/td>/gs)];
  assert.deepEqual(rows.map(([, , cell]) => [...cell.matchAll(/<code>([^<]+)<\/code>/g)].map(m => m[1])),
    expectedGroups[index]);
  if (index === 1) assert.deepEqual(rows.slice(1).map(m => m[1]), ["PING", "NTP", "DNS", "TCP"]);
}
for (const source of ["README.md", "README-ja.md", "compare-lte-signals.html"]) {
  const content = source.endsWith(".html") ? guide : await readFile(new URL(source, root), "utf8");
  for (const token of [...expectedGroups.flat(2), "--progress plain", "NO_COLOR=1", "--help",
                        "collection-events.log", "atctl/logs/"]) {
    const code = source.endsWith(".html") ? "<code>" + token + "</code>" : "`" + token + "`";
    assert.ok(content.includes(code), source + " missing " + code);
  }
}
console.log("PASS guide command tables, progress controls and both READMEs");
const samples = await Promise.all(
  ["lte-scan-01.json", "lte-scan-02.json", "operator-scan-01.json"].map(async name =>
    new File([await readFile(new URL("sample-data/" + name, root))], name))
);

class Element {
  children = [];
  dataset = {};
  events = {};
  attrs = {};
  value = "";
  text = "";
  className = "";
  classList = {
    contains: name => this.className.split(" ").includes(name),
    toggle: (name, enabled) => { this.className = enabled ? name : ""; }
  };
  constructor(tag, text = "") { this.tag = tag; this.text = String(text); }
  set textContent(value) { this.text = String(value); this.children = []; }
  get textContent() { return this.text + this.children.map(c => c.textContent).join(""); }
  get childNodes() { return this.children; }
  append(...nodes) {
    for (const node of nodes) {
      if (node.tag === "#fragment") this.append(...node.children);
      else this.children.push(node);
    }
  }
  replaceChildren(...nodes) { this.textContent = ""; this.append(...nodes); }
  setAttribute(k, v) { this.attrs[k] = String(v); if (k === "class") this.className = v; }
  removeAttribute(k) { delete this.attrs[k]; }
  addEventListener(k, fn) { this.events[k] = fn; }
  cloneNode() { return new Element(this.tag, this.textContent); }
  focus() {}
  remove() {}
  click() { this.onclick?.(); }
}

function openViewer() {
  const ids = new Map();
  const get = key => ids.get(key);
  const radios = new Map();
  let download;
  function createElement(tag) {
    const node = new Element(tag);
    if (tag === "a") node.onclick = () => { download = node; };
    if (tag === "table") {
      node.tHead = new Element("thead");
      node.tBodies = [new Element("tbody")];
    }
    return node;
  }
  for (const [tag, type, id] of markup.matchAll(/<([a-z0-9-]+)\b[^<>]*?\bid="([^"]+)"[^<>]*>/g)) {
    const node = createElement(type);
    node.hidden = /\bhidden\b/.test(tag);
    ids.set(id, node);
  }
  for (const [, value] of markup.matchAll(/type="radio" name="mode" value="(\w+)"/g)) {
    radios.set(value, { value });
  }
  const document = {
    getElementById: get, createElement, body: createElement("body"),
    createElementNS: (_, tag) => createElement(tag),
    createDocumentFragment: () => createElement("#fragment"),
    createTextNode: text => new Element("#text", text),
    querySelector: selector => radios.get(selector.match(/value="(\w+)"/)[1]),
    addEventListener() {}
  };
  const context = vm.createContext({
    document, Blob, TextEncoder, crypto: webcrypto, setTimeout() {},
    URL: { createObjectURL: blob => blob, revokeObjectURL() {} },
    Option: class extends Element {
      constructor(text, value) { super("option", text); this.value = value; }
    }
  });
  vm.runInContext(script, context, { filename: "compare-lte-signals.html" });
  const wait = () => vm.runInContext("pending", context);
  async function pick(files, folder = false) {
    get("open-picker").click();
    get(folder ? "pick-folder" : "pick-files").click();
    const input = get(folder ? "json-folder" : "json-files");
    input.files = files;
    input.onchange();
    await wait();
  }
  async function drop(entries) {
    const items = entries.map(entry => ({
      kind: "file", webkitGetAsEntry: () => entry, getAsFile: () => null
    }));
    const event = { preventDefault() {}, dataTransfer: { types: ["Files"], items } };
    get("drop-zone").events.dragenter(event);
    assert.match(get("drop-label").textContent, /ここで離す/);
    get("drop-zone").events.drop(event);
    await wait();
  }
  const mode = key => get("modes").onchange({ target: radios.get(key) });
  const rows = key => get(key).tBodies[0].children.length;
  // A path containing just a moveto (M) has no visible line segment.
  const count = (node, name) => {
    const own = node.className !== name ? 0 :
      name === "trace" ? (node.attrs.d.match(/L/g) || []).length : 1;
    return own + node.children.reduce((sum, child) => sum + count(child, name), 0);
  };
  const counts = () => [
    rows("comparison"), count(get("plots"), "sample"), count(get("plots"), "trace"),
    rows("raw"), rows("bands"), rows("operators")
  ];
  async function save(table, format) {
    const buttons = get(table + "-exports").children;
    const label = format.toUpperCase() + "で保存";
    const button = buttons.find(b => b.textContent === label);
    assert.ok(button?.attrs["aria-label"].includes(label));
    download = null;
    button.click();
    assert.equal(download.download, filenames[table] + "." + format);
    return download.href.text();
  }
  return { get, pick, drop, mode, counts, save };
}

const filenames = {
  comparison: "lte-operator-comparison", bands: "lte-band-comparison",
  cells: "lte-cell-measurements", operators: "operator-list-table"
};
const entry = f => ({ name: f.name, isDirectory: false, file: ok => ok(f) });
function directory(files) {
  return {
    name: "sample-data", isDirectory: true,
    createReader() {
      let i = 0;
      // A directory can arrive in multiple batches, ending with an empty one.
      return { readEntries: ok => ok(i < files.length ? [entry(files[i++])] : []) };
    }
  };
}

const imports = {
  files: p => p.pick(samples),
  folder: p => p.pick(samples.map(f => ({
    name: f.name, text: () => f.text(), webkitRelativePath: "sample-data/" + f.name
  })), true),
  droppedFiles: p => p.drop(samples.map(entry)),
  droppedFolder: p => p.drop([directory(samples)]),
  mixed: p => p.drop([entry(samples[2]), directory(samples.slice(0, 2))])
};
const modes = {
  // Networks, chart points, traces, cells, network/band pairs, operator rows.
  eligible: [1, 2, 1, 4, 2, 2],
  listed: [2, 4, 2, 6, 3, 2],
  all: [3, 6, 3, 8, 4, 2]
};

// The collector suite supplies two freshly recorded scans and an operator
// query from the same site. Keep the generated times, IDs and replies intact.
const recorded = process.argv.slice(2);
if (recorded.length) {
  assert.equal(recorded.length, 3);
  const page = openViewer();
  const files = await Promise.all(recorded.map(async path =>
    new File([await readFile(path)], basename(path))));
  await page.pick(files);
  assert.equal(page.get("message").textContent, "");
  assert.deepEqual(page.counts(), modes.eligible);
  for (const [mode, counts] of Object.entries(modes)) {
    page.mode(mode);
    assert.deepEqual(page.counts(), counts, "collected records, " + mode);
  }
  const { comparison } = JSON.parse(await page.save("comparison", "json"));
  assert.deepEqual(comparison.map(row => [row.plmn, row.rsrp_median_dbm]),
    [["00102", -75], ["00101", -86], ["00103", -100]]);
  console.log("PASS collected scans and operator list in the viewer");
  process.exit(0);
}

const reference = new Map();
for (const [via, load] of Object.entries(imports)) {
  const p = openViewer();
  await load(p);
  assert.equal(p.get("message").textContent, "");
  assert.deepEqual(p.counts(), modes.eligible, "initial filter via " + via);
  for (const [mode, counts] of Object.entries(modes)) {
    p.mode(mode);
    assert.deepEqual(p.counts(), counts, mode + " via " + via);
    for (const [table, length] of Object.entries({
      comparison: counts[0], cells: counts[3], bands: counts[4], operators: counts[5]
    })) {
      const json = JSON.parse(await p.save(table, "json"));
      const rows = json[table];
      assert.equal(rows.length, length);
      const key = mode + "/" + table;
      if (!reference.has(key)) reference.set(key, json);
      assert.deepEqual(json, reference.get(key), key + " via " + via);
      // The three synthetic files contain no separator or newline in any field.
      for (const [format, sep] of [["csv", ","], ["tsv", "\t"]]) {
        const text = await p.save(table, format);
        const expected = [Object.keys(rows[0]), ...rows.map(Object.values)];
        assert.equal(text, expected.map(row => row.join(sep)).join("\r\n") + "\r\n");
      }
    }
  }
  console.log("PASS", via, "3 filters, 4 tables, CSV / TSV / JSON");
}
assert.deepEqual(reference.get("all/comparison").comparison.map(
  r => [r.plmn, r.rsrp_median_dbm, r.rsrq_median_db]),
  [["00102", -75, -14.5], ["00101", -86, -11], ["00103", -100, -16]]);
assert.deepEqual(reference.get("eligible/bands").bands.map(
  r => [r.band, r.strongest_scans]), [["B1", 2], ["B3", 0]]);
assert.deepEqual(reference.get("eligible/operators").operators.map(
  r => r.operator_status), [1, 3]);
assert.deepEqual(reference.get("eligible/cells").cells.map(
  r => r.rssi_dbm), [-59, -66, -61, -66]);

const original = JSON.parse(await samples[0].text());
const asFile = record => new File([JSON.stringify(record)], "test.json");
const measurement = openViewer();
await measurement.pick([samples[0], samples[1], samples[0]]);
assert.deepEqual(measurement.counts(), [3, 6, 3, 8, 4, 0]);
measurement.get("time-to").value = "09:05";
measurement.get("time-to").events.change();
assert.deepEqual(measurement.counts(), [3, 3, 0, 4, 4, 0]);

const missing = structuredClone(original);
missing.result = "no_cells";
missing.atctl.lines = ["AT+QOPS", "OK"];
missing.atctl.response = "AT+QOPS\r\nOK\r\n";
const gap = openViewer();
await gap.pick([asFile(missing), samples[1]]);
assert.deepEqual(gap.counts(), [3, 3, 0, 4, 4, 0]);
assert.match(gap.get("problems").textContent, /セル応答なし 1回/);

// Only the valid sample contributes cells. Skipped/uncertain slots have no
// modem response, whereas errors and timeouts have their own scan records.
const slot = (gap, minute) => asFile({
  context: original.context, scheduled_at: "2026-01-15T09:0" + minute + ":00.000+09:00", gap
});
for (const [status, label] of [["error", "エラー"], ["timeout", "タイムアウト"]]) {
  const failed = structuredClone(original);
  failed.result = failed.atctl.status = status;
  failed.atctl.lines = status === "error" ? ["AT+QOPS", "ERROR"] : ["AT+QOPS"];
  failed.atctl.response = failed.atctl.lines.join("\r\n") + "\r\n";
  const page = openViewer();
  await page.pick([asFile(failed), slot("conditions", 1), slot("unverified", 2), samples[1]]);
  assert.equal(page.get("problems").textContent, label + " 1回");
  assert.match(page.get("gap-count").textContent, /未実行 1回・結果不明 1回/);
  assert.deepEqual(page.counts(), [3, 3, 0, 4, 4, 0]);
}
console.log("PASS failed, timed-out, skipped and unverified scans");

const legacy = structuredClone(original);
legacy.atctl.lines[2] = legacy.atctl.lines[2].replace(",-59,0", ",0");
legacy.atctl.lines.splice(1, 0, '+QIURC: "pdpdeact",1');
legacy.atctl.response = legacy.atctl.lines.join("\r\n");
const mixedRows = openViewer();
await mixedRows.pick([asFile(legacy)]);
const raw = JSON.parse(await mixedRows.save("cells", "json")).cells;
assert.deepEqual(raw.map(r => r.rssi_dbm), [null, -66, -48, -73]);
assert.equal(raw[0].rsrp_dbm, -84);

for (const msg of ["+QPING: 0,4,4,0,1,2,1", '+QNTP: 0,"2026/01/15,09:00:00+36"',
                   '+QIURC: "dnsgip",0,1,120', "AT+QIACT?", '+QICFG: "dns/cache",1',
                   'AT+QIOPEN=1,0,"TCP","unified.soracom.io",23080,0,0', "+QIOPEN: 0,0",
                   "AT+QISEND=0,19", ">", '{"atctl_lte_seq":1}', "SEND OK", "SEND FAIL",
                   "AT+QISEND=0,0", "+QISEND: 19,19,0", '+QIURC: "recv",0',
                   "AT+QIRD=0,1500", "+QIRD: 42", "<masked qird data>",
                   "AT+QICLOSE=0", '+QIURC: "closed",0']) {
  for (const field of ["lines", "response"]) {
    const bad = structuredClone(original);
    if (field === "lines") bad.atctl.lines.splice(1, 0, msg);
    else bad.atctl.response += msg + "\r\n";
    const page = openViewer();
    await page.pick([asFile(bad), samples[1]]);
    assert.match(page.get("message").textContent, /混在/);
    assert.deepEqual(page.counts(), [3, 3, 0, 4, 4, 0]);
    assert.equal(JSON.parse(await page.save("cells", "json")).cells.length, 4);
  }
}
console.log("PASS measurements alone, duplicates, time range, missing cells, RSSI, modem notifications and isolated responses");
