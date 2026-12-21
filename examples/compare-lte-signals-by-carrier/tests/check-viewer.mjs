// Exercise the same file handlers, renderer and download buttons as the local page.
// The DOM below records the generated elements and Blobs. It does not test layout.
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import { access, readdir, readFile } from "node:fs/promises";
import { basename, join } from "node:path";
import vm from "node:vm";

const root = new URL("../", import.meta.url);
const html = await readFile(new URL("compare-lte-signals.html", root), "utf8");
const [markup, script] = html.split(/<script>|<\/script>/);
const favicon = markup.match(/<link rel="icon" [^>]*href="([^"]+)"/)?.[1];
assert.equal(favicon, "./favicon.svg");
const title = markup.match(/<h1>([\s\S]*?)<\/h1>/)[1].trim().replace(/>\s+</g, "><");
assert.equal(title, `<img src="${favicon}" alt=""><span>4G（LTE）の電波をキャリア別に比較する</span>`);
assert.match(markup, /img-src [^;]*\bfile:/);
assert.match(await readFile(new URL(favicon, root), "utf8"), /<svg\b/);
assert.doesNotMatch(markup, /id="count-points"/);
const ids = [...markup.matchAll(/\bid="([^"]+)"/g)].map(m => m[1]);
assert.equal(new Set(ids).size, ids.length);
for (const [, targets] of markup.matchAll(/aria-(?:controls|labelledby|describedby)="([^"]+)"/g)) {
  for (const target of targets.split(/\s+/)) assert.ok(ids.includes(target), target);
}
const order = ["drop-zone", "operator-hint", "no-records", "measurement-guide", "conditions", "mask-choice", "method", "comparison", "plots", "pair", "frequency-details", "time-details", "bands", "operators", "raw"];
for (const [index, id] of order.entries()) assert.ok(ids.indexOf(id) > (index ? ids.indexOf(order[index - 1]) : -1));
const heading = markup.match(/<table id="comparison"[\s\S]*?<thead[^>]*>([\s\S]*?)<\/thead>/)[1];
assert.deepEqual([...heading.matchAll(/<th\b[^>]*>([^<]+)/g)].map(m => m[1]),
  ["キャリア・PLMN", "観測回数", "強さの中央値", "弱いときの強さ（P10）", "最小値", "最大値", "品質の中央値"]);
assert.match(markup, /id="intro">[^<]*設置場所[^<]*強さ、品質、時間による変動/);
const method = markup.match(/<p class="note" id="method">([\s\S]*?)<\/p>/)[1];
assert.match(method, /観測回数.*測定に成功.*中央値.*P10.*最小値/);
assert.match(method, /強さと品質.*値が大きいほど良好.*−80\s*dBm.*−90\s*dBm.*より強い/);
assert.match(method, /P10.*弱い順.*10%/);
assert.match(method, /中央値順.*強さや品質だけでは、接続の可否や通信速度はわかりません/);
for (const [, href] of markup.matchAll(/href="(\.\.?\/[^"]+)"/g)) {
  await access(new URL(href, root));
}
const selectors = ["ファイルを選択…", "フォルダーを選択…"];
const picker = markup.match(/<div class="picker">([\s\S]*?)<\/div>/)[1];
assert.deepEqual([...picker.matchAll(/<button type="button" id="(pick-\w+)"[^>]*>([^<]+)<\/button>/g)]
  .map(([, id, label]) => [id, label]), [["pick-files", selectors[0]], ["pick-folder", selectors[1]]]);
for (const control of picker.matchAll(/<button type="button" id="pick-\w+"[^>]*>/g)) {
  assert.doesNotMatch(control[0], /hidden|tabindex="-1"|role="menuitem"/);
}
assert.match(markup, /<input id="json-files" type="file" multiple /);
assert.match(markup, /<input id="json-folder" type="file" webkitdirectory /);
// Keep the link for recording at the site separate from the import controls.
const start = markup.slice(markup.indexOf('id="drop-zone"'), markup.indexOf('id="conditions"'));
assert.doesNotMatch(start, /<(?:details|summary)\b/);
const drop = start.match(/^id="drop-zone"[^>]*>[\s\S]*?<\/div>\s*([\s\S]*?)<\/div>/)[0];
assert.match(drop, /role="group"/);
assert.match(drop, /aria-describedby="import-hint operator-hint"/);
assert.match(drop, /id="import-hint"[^>]*>JSON形式・複数選択できます/);
assert.match(drop, /id="operator-hint"[^>]*>SIMの事業者一覧も開くと、照会時に利用可能または登録中だったキャリアに絞れます。/);
assert.doesNotMatch(drop, /sample-data|measurement-guide|no-records/);
const help = start.match(/<section id="no-records" aria-labelledby="no-records-title">([\s\S]*?)<\/section>/)[1];
assert.match(help, /<h2 id="no-records-title">測定記録がない場合<\/h2>/);
assert.doesNotMatch(start, /sample-data|sample-help|モデムなしで試す/);
assert.doesNotMatch(help, /operator-hint|事業者一覧|<button|<h3/);
assert.equal(help.match(/<a\b/g).length, 1);
const allNetworks = markup.match(/<input\b[^>]*name="mode" value="all"[^>]*>([^<]+)/)[1];
assert.ok(!start.includes(allNetworks));
const [, guide, guideLabel] = help.match(/(<a\b[^>]*\bid="measurement-guide"[^>]*>)([^<]*)<span aria-hidden="true">↗<\/span><\/a>/);
assert.match(guide, /href="\.\/README-ja\.md"/);
assert.doesNotMatch(guide, /hidden|tabindex="-1"/);
assert.match(guide, /target="_blank"/);
assert.match(guide, /rel="[^"]*\bnoopener\b/);
assert.match(guide, /rel="[^"]*\bnoreferrer\b/);
assert.equal(guideLabel, "Onyxで測定する手順（新しいタブで開きます）");

// Inspect the declared colors in the offline page. Check the rendered
// backgrounds, focus and responsive layout separately in a browser.
const css = markup.match(/<style>([\s\S]*?)<\/style>/)[1];
const palette = Object.fromEntries([...css.matchAll(/--([\w-]+):\s*#([\da-f]{6})\b/gi)]
  .map(([, name, hex]) => [name, hex.toLowerCase()]));
const {ink, celeste, accent, "accent-hover": hover, soft, tint, muted} = palette;
assert.deepEqual([ink, celeste, accent, hover, tint, soft],
  ["1e1d21", "34cdd7", "005f65", "023f43", "d7f8fa", "edfdfe"]);
assert.match(picker, /id="pick-folder" class="primary"/);
assert.equal(picker.match(/class="primary"/g).length, 1);
assert.match(css, /body\{[^}]*border-top:[^}]*var\(--celeste\)/);
assert.match(css, /button\.primary\{[^}]*background:var\(--celeste\);color:var\(--ink\)/);
assert.match(css, /button,select,[^{]+\{[^}]*border:[^;}]*var\(--accent\)/);
assert.match(css, /\.import-zone\{[^}]*background:var\(--soft\)/);
assert.match(css, /\.trace\{[^}]*stroke:var\(--series,var\(--accent\)\)/);
assert.match(css, /\.point\{[^}]*fill:var\(--series,var\(--accent\)\)/);
assert.match(css, /:focus-visible\{outline:[^;}]+var\(--accent-hover\)/);

// WCAG 2.2 sRGB relative luminance. Compare unrounded ratios.
function luminance(hex) {
  const [r, g, b] = hex.match(/../g).map(channel => {
    const c = Number.parseInt(channel, 16) / 255;
    return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
function contrast(foreground, background, minimum) {
  const a = luminance(foreground), b = luminance(background);
  const ratio = (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
  assert.ok(ratio >= minimum, `#${foreground} on #${background} has contrast ${ratio}, expected ${minimum} or higher`);
}
const white = "ffffff";
for (const surface of [white, soft, tint]) {
  for (const text of [ink, muted, accent]) contrast(text, surface, 4.5);
  contrast(hover, surface, 3);
}
contrast(ink, celeste, 4.5);
contrast(white, hover, 4.5);
contrast(accent, celeste, 3);
contrast(hover, celeste, 3);
for (const [,color] of script.match(/const seriesColors=\[([^\]]+)\]/)[1].matchAll(/#([a-f\d]{6})/gi)) {
  contrast(color, white, 3);
}
console.log("PASS declared Soracom palette and contrast for picker labels, borders, focus and chart marks");

function checkGuidance(get, loaded) {
  for (const id of ["intro", "drop-label", "import-hint", "operator-hint", "no-records"]) {
    assert.equal(get(id).hidden, loaded, id);
  }
  assert.equal(get("drop-zone").getAttribute("aria-describedby"), loaded ? null : "import-hint operator-hint");
  assert.equal(get("source-manager").hidden, !loaded);
  assert.equal(get("files").hidden, !loaded);
  assert.equal(get("drop-zone").classList.contains("compact"), loaded);
}

// Check the command groups in their respective README tables. The context
// check and conditional activation are shared by all four traffic methods.
const expectedGroups = [
  [["AT", "AT+CGMM"], ['AT+QOPSCFG="scancontrol"', 'AT+QCFG="nwscanmode"', 'AT+QENG="servingcell"'],
   ['AT+QOPSCFG="scancontrol",2'], ['AT+QOPSCFG="displayrssi",1'], ["AT+QOPS"],
   ["AT+CPIN?", "AT+QCCID"], ["AT+COPS=?"], ["AT+CFUN=1,1"]],
  [["AT+QPING"], ["AT+QNTP"], ['AT+QICFG="dns/cache"', "AT+QIDNSGIP"],
   ["AT+QIOPEN", "AT+QISEND", "AT+QIRD", "AT+QICLOSE"]]
];
for (const source of ["README.md", "README-ja.md"]) {
  const content = await readFile(new URL(source, root), "utf8");
  const intro = content.split(/^### 1\./m)[0];
  assert.match(intro, /\]\(compare-lte-signals\.html\)/, source);
  for (const label of ["測定記録がない場合", "Onyxで測定する手順"]) {
    assert.ok(intro.includes(label), source + " missing " + label);
  }
  for (const label of [allNetworks, "照会時に利用可能または登録中", "経過時間", "重ねて比較", "個別に表示",
                       "前の測定", "次の測定", "元データ", "比較に戻る", "この2つのネットワークを詳しく比較"]) {
    assert.ok(content.includes(label) && markup.includes(label), source + " missing chart operation " + label);
  }
  const chartGuide = content.slice(content.indexOf("重ねて比較"),content.indexOf("この2つのネットワークを詳しく比較"));
  assert.match(chartGuide, source === "README-ja.md" ? /引き出し線[\s\S]+画面が狭/ : /connectors[\s\S]+narrow/);
  assert.match(chartGuide, source === "README-ja.md" ? /重なる区間[\s\S]+チェックしたネットワーク/ : /segments[\s\S]+checked network/);
  for (const [, href] of content.matchAll(/\]\(([^)#\s]+)(?:#[^)]*)?\)/g)) {
    const target = new URL(href, root);
    if (target.protocol === "file:") await access(target);
  }
  // A series must be possible directly after the shared two-line setup.
  const steps = content.split(/^### (?=\d+\. )/m).slice(1);
  assert.deepEqual(steps.map(s => Number.parseInt(s, 10)), [1, 2, 3, 4, 5], source);
  const [prepare, setup, choose, operators, view] = steps;
  for (const label of ["記録日数", "キャリア別の比較", "P10", "RSRP", "RSRQ", "電波の推移", "詳細な比較"]) {
    assert.ok(view.includes(label), source + " missing " + label);
  }
  assert.doesNotMatch(prepare + setup, /cargo build/);
  assert.match(view, /\(cd \.\.\/\.\. && cargo build --locked\)/);
  if (source === "README-ja.md") assert.match(prepare, /^1\. Macとモデムを準備する\r?\n/);
  assert.match(prepare, /^atctl devices$/m, source);
  assert.match(setup, /^records="\$PWD\/\.\.\/measurements\/site-a"\r?\ncd examples\/compare-lte-signals-by-carrier\r?\n```/m, source);
  assert.doesNotMatch(prepare + setup, /^\.\/record-/m, source);
  const [methods, single, series] = choose.split(/^#### /m);
  assert.match(single, /^\.\/record-lte-signals --output-dir "\$records"$/m, source);
  assert.match(series.replace(/\\\r?\n/g, "").replace(/[ \t]+/g, " "),
    /^\.\/record-lte-signals --output-dir "\$records" --interval-seconds [1-9]\d* --duration-seconds [1-9]\d*$/m, source);
  assert.doesNotMatch(series, /^\.\/record-lte-signals --output-dir "\$records"$/m, source);
  const anchor = section => "(#" + section.split(/\r?\n/)[0].toLowerCase().replace(".", "").replaceAll(" ", "-") + ")";
  for (const method of [single, series]) {
    assert.ok(methods.includes(anchor(method)), source + " missing measurement choice");
    assert.ok(method.includes(anchor(setup)) && method.includes(anchor(view)), source + " missing setup or results link");
  }
  assert.match(operators, /^4\..*(?:任意|optional)/, source);
  assert.match(operators, /^\.\/record-operator-list --output-dir "\$records"$/m, source);
  assert.match(view, /^\.\/restart-modem --output-dir "\$records"$/m, source);
  assert.match(view, /再起動しますか？ \[y\/N\][\s\S]+USB番号\s+1:4 → 1:3[\s\S]+USB接続経路\s+2\.11\.3[\s\S]+再起動前と同じOnyxですか？ \[y\/N\][\s\S]+新しいUSB番号（1:3）を保存しました。/, source);
  assert.ok(prepare.includes("restart-modem") && view.includes("port-path"), source);
  assert.match(view, source === "README-ja.md" ? /\]\(#リポジトリのatctlを使う\)/ : /\]\(#use-atctl-from-this-checkout\)/);
  const opening = view.split(/^## /m)[0];
  for (const label of ["compare-lte-signals.html", "記録を管理", "すべて外す", "測定記録", "事業者一覧", selectors[1]]) {
    assert.ok(opening.includes(label), source + " missing import instruction " + label);
  }
  const commandTables = content.split(/\r?\n\r?\n/)
    .filter(block => /^\|[^|\n]+\|[^|\n]*AT(?:コマンド| commands)/.test(block));
  assert.equal(commandTables.length, expectedGroups.length, source);
  for (const [index, table] of commandTables.entries()) {
    const rows = table.split(/\r?\n/).slice(2)
      .map(line => line.split("|").slice(1, -1).map(cell => cell.trim()));
    assert.ok(rows.every(row => row.length === 3 && row.every(Boolean)), source);
    const commands = rows.map(row => [...row[1].matchAll(/`([^`]+)`/g)].map(m => m[1]));
    assert.deepEqual(commands, expectedGroups[index], source);
    if (index === 1) assert.deepEqual(rows.map(row => row[0]), ["PING", "NTP", "DNS", "TCP"]);
  }
  for (const label of selectors) assert.ok(content.includes(label), source + " missing " + label);
  for (const token of ["AT+QIACT?", "AT+QIACT=1", "--progress auto", "--progress plain", "NO_COLOR=1", "--help",
                       "--scan-after-send", "--ping-interval-seconds", "--ntp-interval-seconds",
                       "--dns-interval-seconds", "--tcp-interval-seconds", "collection-events.log", "atctl/logs/",
                       "records=", "atctl devices --all-usb", "y", "yes", "n", "no"]) {
    const code = "`" + token + "`";
    assert.ok(content.includes(code), source + " missing " + code);
  }
  const examples = [...content.matchAll(/^```zsh\r?\n([\s\S]*?)\r?\n```/gm)].map(m => m[1]);
  const timing = examples.find(example => example.startsWith("read 'interval?"));
  assert.ok(timing, source + " missing interactive timing example");
  const lines = timing.split(/\r?\n/);
  assert.match(lines[0], /^read 'interval\?.+'$/);
  assert.match(lines[1], /^read 'duration\?.+'$/);
  assert.equal(lines[2], './record-lte-signals --output-dir "$records" --interval-seconds "$interval" --duration-seconds "$duration"');
  for (const state of ["準備中", "情報", "実行中", "入力待ち", "待機中", "確認済み", "成功", "完了", "取消", "停止", "注意", "欠測", "未実行", "失敗", "結果不明"]) {
    assert.ok(content.includes("[" + state + "]"), source + " missing " + state);
  }
  for (const result of ["[実行中]    電波測定", "[成功]      電波測定", "[完了]      単発測定",
                        "通信結果", "再起動手順", "[y/N]"]) {
    assert.ok(content.includes(result), source + " missing " + result);
  }
  assert.match(content, /実行.{0,25}成功.{0,20}失敗.{0,20}結果不明/);
  assert.doesNotMatch(content, /電波測定成功|走査範囲を再確認します（|TCP確認応答を受信しました/);
}
console.log("PASS import hints, recording guide, comparison guidance and both README workflows");
const demo = await Promise.all(
  (await readdir(new URL("sample-data/", root))).filter(name => name.endsWith(".json")).sort().map(async name =>
    new File([await readFile(new URL("sample-data/" + name, root))], name))
);
const demoScans = demo.filter(f=>f.name.startsWith("lte-scan-"));
const list = demo.find(f=>f.name.startsWith("operator-scan-"));
assert.equal(demoScans.length, 5);
assert.equal(demo.length, 6);
for (const file of demo) {
  const {atctl, context} = JSON.parse(await file.text());
  assert.match(context.site_name, /架空データ/);
  assert.equal(atctl.response, atctl.lines.join("\r\n")+"\r\n");
}
// The collector mock and the focused two-scan cases below use the first two readings.
const samples = [demoScans[0], demoScans[1], list];

function descendants(node, className) {
  return node.children.flatMap(child => [
    ...(child.classList.contains(className) ? [child] : []), ...descendants(child, className)
  ]);
}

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
    toggle: (name, enabled) => {
      const classes = new Set(this.className.split(" ").filter(Boolean));
      if (enabled) classes.add(name);
      else classes.delete(name);
      this.className = [...classes].join(" ");
    }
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
  getAttribute(k) { return this.attrs[k] ?? null; }
  setAttribute(k, v) { this.attrs[k] = String(v); if (k === "class") this.className = v; }
  removeAttribute(k) { delete this.attrs[k]; }
  addEventListener(k, fn) { this.events[k] = fn; }
  cloneNode() { return new Element(this.tag, this.textContent); }
  focus() { this.focused = true; }
  scrollIntoView() {}
  remove() {}
  click() { this.onclick?.(); }
  // Fixed font metrics for geometry tests. Check the actual font in Chrome.
  getBBox() {
    assert.equal(this.tag,"text");
    return {x:0, y:-8, width:[...this.textContent].length * 9, height:16};
  }
  getBoundingClientRect() { return {left: 10, width: Number(this.attrs.viewBox.split(" ")[2])}; }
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
    node.hidden = /\shidden\b/.test(tag);
    node.className = tag.match(/class="([^"]*)"/)?.[1] ?? "";
    for (const [, name, value] of tag.matchAll(/\s(aria-[\w-]+)="([^"]*)"/g)) node.setAttribute(name, value);
    ids.set(id, node);
  }
  for (const [, value] of markup.matchAll(/type="radio" name="mode" value="(\w+)"/g)) {
    radios.set(value, { value });
  }
  const events = {};
  const document = {
    getElementById: get, createElement, body: createElement("body"),
    createElementNS: (_, tag) => createElement(tag),
    createDocumentFragment: () => createElement("#fragment"),
    createTextNode: text => new Element("#text", text),
    querySelector: selector => radios.get(selector.match(/value="(\w+)"/)[1]),
    addEventListener(name, fn) { events[name] = fn; }
  };
  let resize;
  get("plots").clientWidth = 1080;
  const context = vm.createContext({
    ResizeObserver: class {
      constructor(callback) { resize = callback; }
      observe(node) { assert.equal(node, get("plots")); }
    },
    document, Blob, TextEncoder, crypto: webcrypto, setTimeout() {},
    URL: { createObjectURL: blob => blob, revokeObjectURL() {} },
    Option: class extends Element {
      constructor(text, value) { super("option", text); this.value = value; }
    }
  });
  vm.runInContext(script, context, { filename: "compare-lte-signals.html" });
  const wait = () => vm.runInContext("pending", context);
  async function pick(files, folder = false) {
    const opened = [];
    for (const type of ["files", "folder"]) get("json-" + type).onclick = () => opened.push(type);
    get(folder ? "pick-folder" : "pick-files").click();
    assert.deepEqual(opened, [folder ? "folder" : "files"]);
    const input = get(folder ? "json-folder" : "json-files");
    input.files = files;
    input.value = "selected";
    input.onchange();
    assert.equal(input.value, "");
    await wait();
  }
  const drop = entries => dropItems(entries.map(entry => ({
    kind: "file", webkitGetAsEntry: () => entry, getAsFile: () => null
  })));
  async function dropItems(items, files = []) {
    const event = { target: get("plots"), preventDefault() {}, dataTransfer: { types: ["Files"], items, files } };
    events.dragenter(event);
    assert.equal(get("drop-overlay").hidden, false);
    events.dragover(event);
    assert.equal(event.dataTransfer.dropEffect, "copy");
    events.drop(event);
    assert.equal(get("drop-overlay").hidden, true);
    await wait();
    assert.equal(get("drop-zone").attrs["aria-busy"], undefined);
  }
  const mode = key => get("modes").onchange({ target: radios.get(key) });
  const rows = key => get(key).tBodies[0].children.length;
  // A path containing just a moveto (M) has no visible line segment.
  const count = (node, name) => {
    const own = node.className !== name ? 0 :
      name === "trace" ? (node.attrs.d.match(/L/g) || []).length : 1;
    return own + node.children.reduce((sum, child) => sum + count(child, name), 0);
  };
  const counts = () => {
    const plots = get("plots");
    const figures = plots.children.filter(child => child.tag === "figure");
    assert.doesNotMatch(get("announce").textContent, /\d+\s*点/);
    if (plots.classList.contains("overlay")) {
      const marks = descendants(plots,"sample");
      const selected = get("trend-values").tBodies[0].children;
      for (const row of selected) {
        const summary = get("comparison").tBodies[0].children.find(r => r.dataset.plmn === row.dataset.plmn);
        assert.equal(row.children[0].textContent, summary.children[0].textContent);
        const expected = summary.children[1].children[1].textContent.replaceAll(" ","");
        assert.equal(row.children[2].textContent, expected);
        assert.equal(marks.filter(m=>m.attrs["data-plmn"]===row.dataset.plmn).length, parseInt(expected,10));
      }
    }
    const comparison = get("comparison").tBodies[0].children;
    const checked = new Set(trendBoxes({get}).filter(box=>box.checked).map(box=>box.value));
    const visible = get("trend-networks").hidden ? comparison : comparison.filter(row=>checked.has(row.dataset.plmn));
    if (figures.length) assert.equal(figures.length, visible.length);
    for (const [i, figure] of figures.entries()) {
      const cells = visible[i].children;
      const [caption] = figure.children;
      assert.equal(cells.length, 7);
      const [observed, successful] = cells[1].children[1].textContent.split(" / ");
      assert.equal(caption.tag, "figcaption");
      assert.equal(caption.textContent, cells[0].textContent + "観測 " + observed + "/" + successful + "回");
      assert.equal(count(figure, "sample"), Number(observed));
    }
    return [
      rows("comparison"), count(plots, "sample"), count(plots, "trace"),
      rows("raw"), rows("bands"), rows("operators")
    ];
  };
  function saveCount(table) {
    const [counter] = get(table + "-exports").children;
    assert.equal(counter.id, get(table + "-exports").attrs["aria-describedby"]);
    assert.match(counter.textContent, /^保存対象 \d+行$/);
    return Number(counter.textContent.match(/\d+/)[0]);
  }
  async function save(table, format) {
    const buttons = get(table + "-exports").children;
    const label = format.toUpperCase() + "で保存";
    const button = buttons.find(b => b.textContent === format.toUpperCase());
    assert.ok(button?.attrs["aria-label"].includes(label));
    download = null;
    button.click();
    assert.equal(download.download, filenames[table] + "." + format);
    const text = await download.href.text();
    if (format === "json") assert.equal(JSON.parse(text)[table].length, saveCount(table));
    return text;
  }
  return { get, pick, drop, dropItems, mode, counts, save, saveCount, events,
    resize(width) { get("plots").clientWidth=width; resize(); } };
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

const fileHandle = file => ({ kind: "file", name: file.name, getFile: async () => file });
const folderHandle = (name, children) => ({
  kind: "directory", name, async *values() { yield* children; }
});
const encodingError = new DOMException(
  "A URI supplied to the API was malformed, or the resulting Data URL has exceeded the URL length limitations for Data URLs.",
  "EncodingError"
);
const brokenEntry = {
  name: "sample-data", isDirectory: true,
  createReader: () => ({ readEntries: (_, fail) => fail(encodingError) })
};
async function dropHandles(page, handles) {
  // Browser drop items are only accessible until the handler returns.
  let requested = 0;
  const pending = page.dropItems(handles.map(handle => ({
    kind: "file",
    getAsFileSystemHandle() { requested++; return Promise.resolve(handle); },
    webkitGetAsEntry: () => brokenEntry,
    getAsFile: () => null
  })));
  assert.equal(requested, handles.length);
  await pending;
}

const pickedFolder = (files, name) => files.map(file => ({
  name: file.name, text: () => file.text(), webkitRelativePath: name + "/" + file.name
}));
const imports = {
  files: p => p.pick(demo),
  folder: p => p.pick(pickedFolder(demo, "sample-data"), true),
  droppedFiles: p => p.drop(demo.map(entry)),
  droppedFolder: p => p.drop([directory(demo)]),
  mixed: p => p.drop([entry(list), directory(demoScans)]),
  handles: p => dropHandles(p, [folderHandle("sample-data", demo.map(fileHandle))]),
  nested: p => dropHandles(p, [
    fileHandle(list),
    folderHandle("記録 一式", [
      folderHandle("2026-01-15", demoScans.map(fileHandle)),
      { kind: "file", name: "collection-events.log", getFile: () => assert.fail("opened a log") }
    ])
  ]),
  failedHandle: p => p.dropItems([
    { kind: "file", getAsFileSystemHandle: () => Promise.reject(encodingError), webkitGetAsEntry: () => directory(demo) }
  ]),
  plainItems: p => p.dropItems(demo.map(file => ({
    kind: "file", getAsFileSystemHandle: async () => null,
    webkitGetAsEntry() { throw encodingError; }, getAsFile: () => file
  }))),
  filesOnly: p => p.dropItems([], demo)
};
const demoModes = {
  eligible: [1, 5, 4, 10, 2, 2],
  listed: [2, 10, 8, 15, 3, 2],
  all: [3, 15, 12, 20, 4, 2]
};
const modes = {
  // Networks, chart points, traces, cells, network/band pairs, operator rows.
  eligible: [1, 2, 1, 4, 2, 2],
  listed: [2, 4, 2, 6, 3, 2],
  all: [3, 6, 3, 8, 4, 2]
};

function expand(page, id) {
  const panel = page.get(id);
  assert.ok(!panel.hidden, id);
  panel.open = true;
  panel.ontoggle();
}
function choose(page, id, value) {
  const target = page.get(id);
  if (target.children.length) assert.ok(target.children.some(option => option.value === value), id);
  target.value = value;
  target.onchange({target});
}
function tableRows(page, id, index = 0) {
  const region = page.get(id).children.filter(c => c.className === "scroll")[index];
  assert.ok(region && region.tabIndex === 0 && region.attrs["aria-label"], id);
  const [caption, head, body] = region.children[0].children;
  assert.equal(caption.textContent, region.attrs["aria-label"]);
  assert.ok(head.children[0].children.every(h => h.scope === "col"));
  return body.children.map(row => {
    assert.equal(row.children[0].scope, "row");
    assert.equal(row.children.length, head.children[0].children.length);
    return row.children.map(c => c.textContent);
  });
}
const display = n => n == null ? "—" : String(n).replace("-", "−");
function percentile(values, fraction) {
  if (!values.length) return null;
  const sorted = [...values].sort((a, b) => a - b);
  const position = (sorted.length - 1) * fraction;
  const low = sorted[Math.floor(position)], high = sorted[Math.ceil(position)];
  return Number((low + (high - low) * (position % 1)).toFixed(6));
}

// Rebuild the comparisons from exported cells, without calling viewer analysis code.
function checkRecordedDetails(page, networks) {
  const get = page.get;
  const observed = [...networks.values()].flatMap(points => [...points.values()]);
  if (observed.length) assert.equal(get("time-details").hidden, false);
  if (!get("time-details").hidden) {
    expand(page, "time-details");
    for (const unit of ["hour", "day"]) {
      choose(page, "time-unit", unit);
      if (!get("time-results").children.length) {
        assert.ok([...networks.values()].every(points => [...points.values()].every(p => !p.time)));
        continue;
      }
      const rows = tableRows(page, "time-results");
      const observedTimes = new Set(observed.filter(p => p.time).map(p =>
        unit === "day" ? p.time.slice(0,10) : p.time.slice(11,13)+"時台"));
      for (const label of observedTimes) assert.equal(rows.filter(r=>r[0]===label).length, networks.size);
      for (const [label, station, ...cells] of rows) {
        const code = station.match(/(\d{5,6})）?$/)[1];
        const points = [...networks.get(code).values()].filter(p =>
          p.time && (unit === "day" ? p.time.slice(0,10) : p.time.slice(11,13)+"時台") === label);
        const powers = points.map(p => p.power);
        assert.equal(parseInt(cells.at(-4)), points.length);
        assert.deepEqual(cells.slice(-3), [percentile(powers,0.5), percentile(powers,0.1),
          percentile(points.map(p => p.quality),0.5)].map(display));
      }
    }
  }
  const targets = [...networks.keys()].filter(code =>
    [...networks.get(code).values()].some(p => p.frequencies.some(f => f != null)));
  assert.equal(get("frequency-details").hidden, targets.length === 0);
  if (targets.length) {
    expand(page, "frequency-details");
    assert.deepEqual(get("frequency-code").children.map(o => o.value), targets);
  }
  assert.equal(get("pair").hidden, networks.size < 2);
  if (networks.size < 2) return;
  expand(page, "pair");
  for (const [a, left] of networks) {
    choose(page, "first-code", a);
    if (targets.includes(a)) {
      choose(page, "frequency-code", a);
      const frequencies = new Set([...left.values()].flatMap(p => p.frequencies).filter(f => f != null));
      assert.deepEqual(get("frequency").children.map(o => +o.value), [...frequencies].sort((x,y) => x-y));
    }
    for (const [b, right] of networks) {
      if (a === b) continue;
      choose(page, "second-code", b);
      const pairs = [...left].filter(([cycle]) => right.has(cycle)).map(([cycle, point]) => [point, right.get(cycle)]);
      if (!pairs.length) {
        assert.equal(get("pair-tables").textContent + get("pair-joint").textContent, "");
        continue;
      }
      const summary = tableRows(page, "pair-tables"), joint = tableRows(page, "pair-joint");
      const outcomes = [1,0,-1];
      for (const [i, sign] of outcomes.entries()) {
        for (const [col, metric] of [[1,"power"], [3,"quality"]]) {
          const diffs = pairs.map(([l,r]) => l[metric]-r[metric]).filter(n => Math.sign(n) === sign);
          assert.equal(summary[i][col], diffs.length+"回");
          assert.equal(summary[i][col+1], sign && diffs.length ? Math.abs(percentile(diffs,0.5))+" dB" : "—");
        }
        for (const [j, q] of outcomes.entries()) {
          const both = pairs.filter(([l,r]) => Math.sign(l.power-r.power) === sign && Math.sign(l.quality-r.quality) === q);
          assert.equal(joint[i][j+1], both.length+"回");
        }
      }
      if (!targets.includes(a)) continue;
      choose(page, "frequency-peer", b);
      for (const option of get("frequency").children) {
        choose(page, "frequency", option.value);
        const rows = tableRows(page, "frequency-results");
        for (const col of [1,2]) {
          const group = pairs.filter(([p]) => col === 1 ? p.frequencies.includes(+option.value) :
            !p.frequencies.includes(+option.value) && !p.frequencies.includes(null));
          assert.deepEqual(rows.map(r => r[col]), [
            group.length+"回", ...[0,1].map(k => display(percentile(group.map(p => p[k].power),0.5))),
            ...outcomes.map(sign => group.filter(([l,r]) => Math.sign(l.power-r.power) === sign).length+"回")
          ]);
        }
      }
    }
  }
}

const trendRows = p => p.get("trend-values").tBodies[0].children;
const trendBoxes = p => p.get("trend-choices").children.map(label => label.children[0]);
const changeTrend = (p, id, value) => p.get(id).onchange({target: {value}});
function setSeries(page, codes) {
  for (const box of trendBoxes(page)) {
    if (box.checked === codes.includes(box.value)) continue;
    box.checked = !box.checked;
    box.onchange();
  }
  if (page.get("trend-overlay").checked) {
    assert.deepEqual(trendRows(page).map(r => r.dataset.plmn).sort(), [...codes].sort());
  } else {
    assert.deepEqual(descendants(page.get("plots"),"plot").map(f=>f.children[0].textContent.match(/(\d{5,6})観測/)[1]).sort(), [...codes].sort());
  }
}
function moveCursor(chart, key) {
  let handled = false;
  chart.events.keydown({key, preventDefault() { handled = true; }});
  assert.ok(handled);
}
const position = mark => mark.attrs.transform.match(/translate\(([^ ]+) ([^)]+)\)/).slice(1).map(Number);

function checkEndLabels(chart, codes) {
  const names = descendants(chart, "series-name").sort((a,b) => a.attrs.y - b.attrs.y);
  const leaders = descendants(chart, "series-leader");
  const [,,width,height] = chart.attrs.viewBox.split(" ").map(Number);
  const right = +descendants(chart,"gridline")[0].attrs.x2;
  assert.deepEqual(names.map(n=>n.attrs["data-plmn"]).sort(), [...codes].sort());
  assert.equal(leaders.length,codes.length);
  const marks = descendants(chart,"sample");
  for (const [i,label] of names.entries()) {
    const code = label.attrs["data-plmn"], y = +label.attrs.y;
    assert.ok(label.textContent.endsWith("（"+code+"）") || label.textContent===code);
    assert.ok(+label.attrs.x + label.getBBox().width <= width && y>=8 && y<=height-8);
    if (i) assert.ok(y - names[i-1].attrs.y >= 21, "label spacing "+(y - names[i-1].attrs.y)+"px");
    const line = leaders.find(n => n.attrs["data-plmn"]===code).attrs;
    const end = marks.findLast(n => n.attrs["data-plmn"]===code);
    assert.deepEqual([+line.x1,+line.y1],position(end));
    assert.equal(+line.x1,right);
    assert.equal(+line.y2,y);
    assert.ok(+line.x2 > right && +line.x2 < +label.attrs.x);
    assert.equal(line.style,end.attrs.style);
  }
}

// Check both the drawn coordinates and the pinned readout against the
// independent per-scan calculation. Do not print the input or its identifiers.
function checkRecordedTrends(page, networks, comparison, records) {
  const codes = [...networks.keys()].filter(code => networks.get(code).size);
  const get = page.get;
  if (codes.length < 2) return;
  assert.equal(get("trend-separate").checked, codes.length > 4);
  const count = codes.reduce((n, code) => n + networks.get(code).size, 0);
  const sampleNames = new Set();
  const starts = records.filter(r => r.atctl?.operation?.command === "AT+QOPS")
    .map(r => Date.parse(r.started_at)).sort((a,b) => a-b);
  const named = comparison.filter(r => {
    if (!r.operator_name || !r.observed_scans || sampleNames.has(r.operator_name)) return false;
    sampleNames.add(r.operator_name);
    return true;
  }).slice(0, 3).map(r => r.plmn);
  const complete = starts.length>1 && starts.at(-1)>starts[0] && !records.some(r=>r.gap) &&
    codes.every(c=>networks.get(c).size===starts.length && [...networks.get(c).values()].every(p=>p.time));
  function checkGroups(selected,metric) {
    const groups=[];
    for (const code of selected) {
      const equal = groups.find(group=>[...networks.get(code)].every(([i,p])=>
        networks.get(group[0]).get(i)?.[metric]===p[metric]));
      if (equal) equal.push(code);
      else groups.push([code]);
    }
    const lines = get("trend-overlap").textContent.split("\n").filter(line=>line.includes("は全"));
    const matches = groups.filter(group=>group.length>1);
    assert.equal(lines.length,matches.length);
    for (const group of matches) {
      assert.ok(lines.some(line=>group.every(c=>line.includes(c)) &&
        line.includes("全"+starts.length+"回の"+(metric==="quality"?"品質":"強さ"))));
    }
    return groups;
  }
  function checkValues(selected, metric) {
    const plots = get("plots");
    const charts = plots.children.flatMap(item => item.tag === "svg" ? [item] : item.children.filter(c => c.tag === "svg"));
    const seen = new Set();
    for (const chart of charts) {
      const ticks = chart.children.filter(c => c.tag === "text" && c.attrs["text-anchor"] === "end" &&
        /^−?\d+(\.\d+)?$/.test(c.textContent));
      const [a,b] = ticks.map(t => Number(t.textContent.replace("−","-")));
      const [base, next] = descendants(chart,"gridline").map(line => Number(line.attrs.y1));
      const marks = descendants(chart,"sample");
      for (const mark of marks) {
        const code = mark.attrs["data-plmn"], cycle = Number(mark.attrs["data-cycle"]);
        assert.ok(selected.includes(code));
        seen.add(code+"/"+cycle);
        const point = networks.get(code).get(cycle);
        const y = position(mark)[1];
        assert.ok(Math.abs(a + (y - base) * (b - a) / (next - base) - point[metric]) < 1e-6);
      }
      if (!plots.classList.contains("overlay")) continue;
      if (complete && get("trend-label-hint").hidden) checkEndLabels(chart,selected);
      moveCursor(chart,"Home");
      const cycles = new Set();
      const [axis] = descendants(chart,"gridline");
      const length = axis.attrs.x2 - axis.attrs.x1;
      for (let i=0; i<Number(chart.attrs["aria-valuemax"]); i++) {
        if (i) moveCursor(chart,"ArrowRight");
        const cycle = Number(get("trend-time").textContent.match(/測定(\d+)回目/)[1]);
        assert.ok(!cycles.has(cycle));
        cycles.add(cycle);
        if (get("axis-elapsed").checked && starts.at(-1) > starts[0]) {
          const [line] = descendants(chart,"scan-line");
          const fraction = (starts[i] - starts[0]) / (starts.at(-1) - starts[0]);
          assert.ok(Math.abs((line.attrs.x1-axis.attrs.x1)/length - fraction) < 1e-8);
          const seconds = Math.round((starts[i]-starts[0])/1000);
          const m = get("trend-time").textContent.match(/開始から(?:(\d+)分)?(?:(\d+)秒)?/);
          assert.equal(Number(m[1] || 0)*60 + Number(m[2] || 0), seconds);
        }
        assert.equal(trendRows(page).length, selected.length);
        const pinned = descendants(chart,"selected-point");
        assert.equal(pinned.length, selected.filter(code => networks.get(code).has(cycle)).length);
        for (const row of trendRows(page)) {
          const point = networks.get(row.dataset.plmn).get(cycle);
          assert.equal(row.children[1].textContent, display(point?.[metric]));
        }
      }
    }
    assert.equal(seen.size, selected.reduce((n,code) => n + networks.get(code).size,0));
  }
  for (const metric of ["quality", "power"]) {
    changeTrend(page, "metric", metric);
    changeTrend(page, "trend-layout", "separate");
    checkValues(codes, metric);
    changeTrend(page, "trend-layout", "overlay");
    setSeries(page, codes);
    assert.equal(descendants(get("plots"),"sample").length, count);
    checkValues(codes, metric);
    if (complete) {
      const groups=checkGroups(codes,metric);
      const distinct=groups.map(g=>g[0]);
      const shared=groups.find(g=>g.length>1);
      const selections=[distinct.slice(0,4)];
      if (shared) selections.push([...shared.slice(0,2), ...distinct.filter(c=>!shared.includes(c)).slice(0,2)]);
      for (const selection of selections) {
        setSeries(page,selection);
        checkValues(selection,metric);
        checkGroups(selection,metric);
        const pinned=get("trend-time").textContent;
        changeTrend(page,"trend-layout","separate");
        assert.equal(get("plots").children.length,selection.length);
        assert.equal(get("trend-overlap").textContent+get("trend-equal").textContent,"");
        checkValues(selection,metric);
        changeTrend(page,"trend-layout","overlay");
        assert.equal(get("trend-time").textContent,pinned);
        assert.equal(trendRows(page).length,selection.length);
        page.resize(288);
        assert.equal(get("trend-label-hint").hidden,false);
        assert.equal(descendants(get("plots"),"series-name").length,0);
        assert.equal(trendRows(page).length,selection.length);
        assert.equal(get("trend-time").textContent,pinned);
        page.resize(1080);
        checkGroups(selection,metric);
      }
      setSeries(page,codes);
      console.log("PASS",metric,codes.length,"networks,",groups.length,"distinct traces,",selections.length,"subset round trips");
    }
  }
  if (named.length === 3) {
    setSeries(page, named);
    if (!get("trend-axis").hidden) changeTrend(page, "trend-axis", "elapsed");
    checkValues(named, "power");
    const selected = get("trend-time").textContent;
    page.resize(288);
    assert.equal(descendants(get("plots"),"series-name").length, 0);
    assert.equal(get("trend-time").textContent, selected);
    page.resize(1080);
    if (complete && get("trend-label-hint").hidden) checkEndLabels(get("plots").children[0],named);
    console.log("PASS three named networks,", descendants(get("plots"),"sample").length, "RSRP points");
  }
  console.log("PASS individual and overlaid coordinates and pinned values,", count, "per metric");
}

const recorded = process.argv.slice(2);
// Compare a saved day locally without printing any records or identifiers.
if (recorded.length === 1) {
  const dir = recorded[0], name = basename(dir);
  const names = (await readdir(dir)).filter(n => n.toLowerCase().endsWith(".json")).sort();
  const files = await Promise.all(names.map(async n => new File([await readFile(join(dir, n))], n)));
  assert.ok(files.length, "No JSON files in the recording folder");
  const pages = [openViewer(), openViewer(), openViewer()];
  await pages[0].pick(files);
  await pages[1].pick(pickedFolder(files, name), true);
  await dropHandles(pages[2], [folderHandle(name, files.map(fileHandle))]);
  for (const p of pages) {
    checkGuidance(p.get, true);
    assert.ok(!p.get("message").textContent, "Import warning");
    assert.equal(p.get("source-select").children.length, files.length);
  }
  const records = await Promise.all(files.map(async file => JSON.parse(await file.text())));
  const hasOperators = records.some(record => (record.atctl ?? record).operation?.command === "AT+COPS=?");
  for (const p of pages) assert.equal(p.get("operator-details").hidden, !hasOperators);
  for (const mode of hasOperators ? Object.keys(modes) : ["all"]) {
    for (const p of pages) {
      p.mode(mode);
      const power = p.counts();
      p.get("metric").onchange({ target: { value: "quality" } });
      assert.deepEqual(p.counts(), power);
      p.get("metric").onchange({ target: { value: "power" } });
    }
    for (const p of pages.slice(1)) assert.deepEqual(p.counts(), pages[0].counts());
    const beforeGraph = [];
    for (const table of Object.keys(filenames)) {
      if (!hasOperators && table === "operators") continue;
      for (const format of ["json", "csv", "tsv"]) {
        const reports = await Promise.all(pages.map(p => p.save(table, format)));
        assert.ok(reports.every(r => r === reports[0]), mode + " " + table + " " + format + " differs by import path");
        beforeGraph.push([table, format, reports[0]]);
      }
    }
    const view = JSON.parse(await pages[0].save("comparison", "json"));
    const cells = JSON.parse(await pages[0].save("cells", "json")).cells;
    const isZero = r => r.rsrp_dbm === 0 && r.rsrq_db === 0 && r.rssi_dbm === 0;
    const zeros = cells.filter(r => r.status === "ok" && isZero(r));
    for (const p of pages) {
      assert.equal(p.get("exclusion-notice").hidden, zeros.length === 0);
      assert.equal(p.saveCount("cells"), cells.length);
      if (!zeros.length) continue;
      p.get("exclusion-count").click();
      assert.equal(p.get("show-excluded").hidden, true);
      assert.equal(p.saveCount("cells"), zeros.length);
      assert.ok(p.get("raw").tBodies[0].children.every(r => r.children.length === 18));
      const selected = JSON.parse(await p.save("cells", "json")).cells;
      assert.ok(JSON.stringify(selected) === JSON.stringify(zeros), "Incorrect affected rows");
      p.get("clear-raw").click();
      assert.equal(JSON.parse(await p.save("cells", "json")).cells.length, cells.length);
    }
    // Recompute the per-scan maxima independently of the comparison UI.
    const byNetwork = new Map();
    for (const {plmn} of view.comparison) {
      const groups = new Map();
      for (const r of cells) {
        if (r.plmn !== plmn || r.status !== "ok" || r.cba !== 0 || isZero(r)) continue;
        if (!groups.has(r.cycle)) groups.set(r.cycle, []);
        groups.get(r.cycle).push(r);
      }
      const peaks = new Map();
      for (const [cycle, group] of groups) {
        const power = Math.max(...group.map(r => r.rsrp_dbm));
        const quality = percentile(group.filter(r => r.rsrp_dbm === power).map(r => r.rsrq_db), 0.5);
        peaks.set(cycle, {power, quality, frequencies: group.map(r => r.downlink_mhz), time: group[0].finished_at});
      }
      byNetwork.set(plmn, peaks);
      const values = [...peaks.values()].map(point => point.power).sort((a,b) => a-b);
      const row = view.comparison.find(r => r.plmn === plmn);
      assert.deepEqual([row.observed_scans, row.rsrp_min_dbm, row.rsrp_median_dbm, row.rsrp_max_dbm, row.rsrq_median_db],
        [values.length, values[0] ?? null, percentile(values, 0.5), values.at(-1) ?? null,
          percentile([...peaks.values()].map(p => p.quality), 0.5)]);
    }
    for (const p of pages) {
      for (const [index, network] of view.comparison.entries()) {
        const row = p.get("comparison").tBodies[0].children[index];
        assert.ok(row.dataset.plmn === network.plmn);
        const p10 = percentile([...byNetwork.get(network.plmn).values()].map(p => p.power), 0.1);
        const values = [network.rsrp_median_dbm, p10, network.rsrp_min_dbm, network.rsrp_max_dbm, network.rsrq_median_db];
        for (const [i, value] of values.entries()) {
          if (i || value !== null) assert.equal(row.children[i + 2].children[1].textContent, display(value));
        }
      }
      checkRecordedDetails(p, byNetwork);
    }
    checkRecordedTrends(pages[0], byNetwork, view.comparison, records);
    for (const [table, format, expected] of beforeGraph) {
      assert.ok(await pages[0].save(table,format) === expected, table + " " + format + " changed with chart settings");
    }
    pages[0].get("reset-conditions").click();
    console.log("PASS", mode, files.length, "files,", view.coverage.normal_scans, "scans,",
      view.comparison.length, "networks,", cells.length, "cells,", zeros.length, "excluded rows,",
      [...new Set(view.comparison.map(row => row.observed_scans))].join("/"), "observations per network");
  }
  process.exit(0);
}
// Two regular scans, optionally one post-send scan, and an operator query.
if (recorded.length) {
  assert.ok(recorded.length === 3 || recorded.length === 4);
  const scanCount = recorded.length - 1;
  const page = openViewer();
  const files = await Promise.all(recorded.map(async path =>
    new File([await readFile(path)], basename(path))));
  await page.pick(files);
  checkGuidance(page.get, true);
  assert.equal(page.get("message").textContent, "");
  assert.equal(page.get("coverage").textContent, "測定成功 "+scanCount+"回　欠測 0回　失敗 0回　未実行 0回　結果不明 0回");
  const expected = scanCount === 3 ? {
    eligible: [1, 3, 2, 6, 2, 2], listed: [2, 6, 4, 9, 3, 2], all: [3, 9, 6, 12, 4, 2]
  } : modes;
  assert.deepEqual(page.counts(), expected.eligible);
  for (const [mode, counts] of Object.entries(expected)) {
    page.mode(mode);
    assert.deepEqual(page.counts(), counts, "collected records, " + mode);
  }
  const { comparison } = JSON.parse(await page.save("comparison", "json"));
  assert.deepEqual(comparison.map(row => [row.plmn, row.rsrp_median_dbm]),
    scanCount === 3 ? [["00102", -76], ["00101", -88], ["00103", -99]] :
      [["00102", -75], ["00101", -86], ["00103", -100]]);
  console.log("PASS collected scans and operator list in the viewer");
  process.exit(0);
}

// Synthetic tables have no field containing a separator, quote or newline.
async function checkDelimitedExports(page, table, rows) {
  const expected = [Object.keys(rows[0]), ...rows.map(Object.values)];
  for (const [format, sep] of [["csv", ","], ["tsv", "\t"]]) {
    assert.equal(await page.save(table, format), expected.map(row => row.join(sep)).join("\r\n") + "\r\n");
  }
}

const reference = new Map();
for (const [via, load] of Object.entries(imports)) {
  const p = openViewer();
  checkGuidance(p.get, false);
  await load(p);
  checkGuidance(p.get, true);
  assert.equal(p.get("site-note").hidden, false);
  assert.match(p.get("site-note").textContent, /架空データ/);
  assert.match(p.get("period-text").textContent, /^記録日数 1日　/);
  assert.equal(p.get("method").hidden, false);
  assert.equal(p.get("message").textContent, "");
  assert.deepEqual(p.counts(), demoModes.eligible, "initial filter via " + via);
  assert.equal(p.get("operators").tBodies[0].children[0].children[4].textContent, "LTE（7）");
  assert.match(p.get("operator-summary").textContent, /LTEのネットワーク2件/);
  assert.ok(p.get("raw").tBodies[0].children[0].children.some(cell => cell.textContent === "4G"));
  for (const [mode, counts] of Object.entries(demoModes)) {
    p.mode(mode);
    assert.equal(p.get("trend-layout").hidden, mode==="eligible");
    assert.equal(p.get("trend-readout").hidden, mode==="eligible");
    assert.deepEqual(p.counts(), counts, mode + " via " + via);
    assert.equal(p.get("exclusion-notice").hidden, true);
    for (const [table, length] of Object.entries({
      comparison: counts[0], cells: counts[3], bands: counts[4], operators: counts[5]
    })) {
      const json = JSON.parse(await p.save(table, "json"));
      const rows = json[table];
      assert.equal(rows.length, length);
      const key = mode + "/" + table;
      if (!reference.has(key)) reference.set(key, json);
      assert.deepEqual(json, reference.get(key), key + " via " + via);
      await checkDelimitedExports(p, table, rows);
    }
  }
  console.log("PASS", via, "3 filters, 4 tables, CSV / TSV / JSON");
}
assert.deepEqual(reference.get("all/comparison").comparison.map(
  r => [r.plmn, r.rsrp_median_dbm, r.rsrq_median_db]),
  [["00102", -75, -14], ["00101", -86, -11], ["00103", -99, -16]]);
assert.deepEqual(reference.get("eligible/bands").bands.map(
  r => [r.band, r.strongest_scans]), [["B1", 5], ["B3", 0]]);
assert.deepEqual(reference.get("eligible/operators").operators.map(
  r => r.operator_status), [1, 3]);
assert.ok(reference.get("eligible/cells").cells.every(row => row.rat === "4G"));
assert.deepEqual(reference.get("eligible/cells").cells.map(
  r => r.rssi_dbm), [-59, -66, -61, -66, -55, -65, -62, -68, -60, -66]);

const recovery = openViewer();
const malformed = new File(["{"], "broken.json");
await recovery.pick([malformed]);
checkGuidance(recovery.get, false);
assert.match(recovery.get("message").textContent, /broken\.json.*JSONの内容.*ファイルを選択…/);
await recovery.drop([brokenEntry]);
checkGuidance(recovery.get, false);
assert.match(recovery.get("message").textContent, /sample-data.*フォルダーを選択…/);
assert.doesNotMatch(recovery.get("message").textContent, /URI|Data URL/);
assert.equal(recovery.get("source-manager").hidden, true);
await dropHandles(recovery, [
  folderHandle("folder", [
    fileHandle(samples[0]),
    { kind: "file", name: "bad.JSON", getFile() { throw encodingError; } }
  ])
]);
assert.match(recovery.get("message").textContent, /folder\/bad\.JSON.*ファイルを追加…/);
assert.equal(recovery.get("source-select").children.length, 1);
checkGuidance(recovery.get, true);
await recovery.pick(samples, true);
assert.equal(recovery.get("message").hidden, true);
assert.deepEqual(recovery.counts(), modes.eligible);
await recovery.pick([], true);
checkGuidance(recovery.get, true);
assert.deepEqual(recovery.counts(), modes.eligible);
await dropHandles(recovery, [
  { kind: "directory", name: "unreadable", values() { throw encodingError; } },
  fileHandle(samples[0])
]);
assert.match(recovery.get("message").textContent, /unreadable.*フォルダーを追加…/);
assert.deepEqual(recovery.counts(), modes.eligible);
checkGuidance(recovery.get, true);
recovery.get("clear-sources").click();
assert.ok(recovery.get("pick-folder").focused);
checkGuidance(recovery.get, false);
await recovery.pick(samples, true);
assert.deepEqual(recovery.counts(), modes.eligible);
recovery.mode("listed");
recovery.get("raw-code").value = "00101";
recovery.get("raw-code").onchange();
const beforeFailure = await recovery.save("comparison", "json");
const selectedCells = await recovery.save("cells", "json");
assert.equal(recovery.saveCount("cells"), 4);
await recovery.pick([malformed]);
checkGuidance(recovery.get, true);
assert.match(recovery.get("message").textContent, /broken\.json.*JSONの内容.*ファイルを追加…/);
assert.equal(recovery.get("raw-code").value, "00101");
assert.equal(await recovery.save("comparison", "json"), beforeFailure);
assert.equal(await recovery.save("cells", "json"), selectedCells);
recovery.get("clear-raw").click();
assert.deepEqual(recovery.counts(), modes.listed);
recovery.get("clear-sources").click();
assert.ok(recovery.get("pick-files").focused);
checkGuidance(recovery.get, false);
assert.equal(recovery.get("message").hidden, true);
console.log("PASS initial and additional import errors, retained comparison, reselect, cancel, partial import and clear");

const original = JSON.parse(await samples[0].text());
const asFile = record => new File([JSON.stringify(record)], "test.json");

const overlay = openViewer();
await overlay.pick(demo);
overlay.mode("all");
const graph = overlay.get;
const chart = () => graph("plots").children[0];
const valuesAtCursor = () => Object.fromEntries(trendRows(overlay).map(r => [r.dataset.plmn, r.children[1].textContent]));
const styles = () => trendBoxes(overlay).map((box,i) => {
  const symbol = graph("trend-choices").children[i].children[1].children[0].attrs;
  const mark = descendants(chart(),"sample").find(m => m.attrs["data-plmn"] === box.value);
  assert.equal(mark.attrs.style, symbol.style);
  assert.equal(descendants(mark,"point")[0].attrs.d, symbol.d);
  return [box.value, symbol.style, symbol.d];
});
const allExports = () => Promise.all(Object.keys(filenames).flatMap(table =>
  ["csv", "tsv", "json"].map(format => overlay.save(table, format))));
const initialExports = await allExports();
const initialStyles = styles();
assert.equal(new Set(initialStyles.map(s=>s[1])).size,3);
assert.equal(new Set(initialStyles.map(s=>s[2])).size,3);
assert.ok(graph("trend-overlay").checked && graph("axis-finish").checked);
assert.equal(graph("trend-count").textContent,"3件中3件を選択");
assert.equal(chart().attrs.role,"slider");
assert.equal(chart().attrs["aria-valuemax"],"5");
checkEndLabels(chart(),["00101","00102","00103"]);
assert.ok(graph("trend-label-hint").hidden);
assert.equal(graph("trend-overlap").textContent+graph("trend-equal").textContent,"");
assert.ok(graph("trend-prev").disabled && graph("trend-pair").hidden);
const middle = descendants(chart(),"sample").find(m => m.attrs["data-cycle"]==="3");
const x = position(middle)[0];
chart().events.click({clientX:10+x+1});
assert.equal(+descendants(chart(),"scan-line")[0].attrs.x1,x);
assert.equal(descendants(chart(),"selected-point").length,3);
assert.match(graph("trend-time").textContent,/09:10:25.*測定3回目/);
assert.deepEqual(valuesAtCursor(),{"00101":"−78","00102":"−96","00103":"−86"});
changeTrend(overlay,"trend-axis","elapsed");
assert.equal(graph("trend-time").textContent,"開始から10分　測定3回目");
overlay.resize(288);
assert.equal(descendants(chart(),"series-name").length,0);
assert.equal(descendants(chart(),"series-leader").length,0);
assert.equal(graph("trend-label-hint").hidden,false);
assert.equal(trendRows(overlay).length,3);
assert.equal(chart().attrs.viewBox,"0 0 288 226");
assert.equal(graph("trend-time").textContent,"開始から10分　測定3回目");
changeTrend(overlay,"metric","quality");
assert.deepEqual(valuesAtCursor(),{"00101":"−9","00102":"−17","00103":"−11"});
assert.match(chart().attrs["aria-valuetext"],/10分.*Alpha.*−9 dB/);
assert.deepEqual(styles(), initialStyles);
overlay.resize(1080);
assert.ok(graph("trend-label-hint").hidden);
checkEndLabels(chart(),["00101","00102","00103"]);
moveCursor(chart(),"End");
assert.ok(graph("trend-next").disabled);
assert.equal(graph("trend-overlap").textContent+graph("trend-equal").textContent,"");
moveCursor(chart(),"ArrowLeft");
assert.match(graph("trend-time").textContent,/15分/);
assert.match(graph("trend-equal").textContent,/Beta（00102）とAlpha（00101）の品質が同じ/);
assert.equal(graph("trend-overlap").textContent,"");
graph("trend-prev").click();
assert.equal(graph("trend-equal").textContent,"");
const pairBefore = [graph("first-code").value, graph("second-code").value];
setSeries(overlay, ["00101","00103"]);
assert.equal(graph("trend-pair").hidden,false);
assert.deepEqual([graph("first-code").value, graph("second-code").value], pairBefore);
changeTrend(overlay,"trend-layout","separate");
assert.equal(graph("plots").children.length,2);
assert.equal(graph("trend-networks").hidden,false);
assert.equal(graph("trend-count").textContent,"3件中2件を選択");
assert.deepEqual(overlay.counts().slice(0,3),[3,10,8]);
setSeries(overlay,["00102","00103"]);
setSeries(overlay,["00101","00103"]);
changeTrend(overlay,"trend-layout","overlay");
assert.equal(graph("trend-time").textContent,"開始から10分　測定3回目");
checkEndLabels(chart(),["00101","00103"]);
assert.deepEqual(valuesAtCursor(),{"00101":"−9","00103":"−11"});
assert.ok((await allExports()).every((v,i) => v === initialExports[i]));
graph("trend-pair").click();
assert.ok(graph("pair").open && graph("first-code").focused);
assert.deepEqual([graph("first-code").value, graph("second-code").value], ["00101","00103"]);
const jump = trendRows(overlay)[0].children[3].children[0];
jump.click();
assert.equal(graph("raw-code").value,"00101");
assert.deepEqual(JSON.parse(await overlay.save("cells","json")).cells.map(r=>r.cycle),[3,3]);
overlay.resize(288);
assert.equal(trendRows(overlay)[0].children[3].children[0], jump);
graph("back-comparison").click();
assert.ok(jump.focused);
assert.deepEqual(valuesAtCursor(),{"00101":"−9","00103":"−11"});
setSeries(overlay, []);
assert.ok(graph("trend-readout").hidden);
assert.match(graph("plots").textContent,/選んでください/);
setSeries(overlay, ["00102"]);
assert.ok(graph("trend-pair").hidden);
graph("time-from").value="09:05";
graph("time-from").events.change();
moveCursor(chart(),"Home");
assert.equal(graph("trend-time").textContent,"開始から5分　測定2回目");
graph("reset-conditions").click();
assert.ok(graph("trend-layout").hidden);

// Same carrier name and readings, different PLMNs. Four is not a hard cap.
for (const size of [4,5]) {
  const page = openViewer(), record = structuredClone(original);
  for (let i=4; i<=size; i++) {
    record.atctl.lines.splice(-1,0,original.atctl.lines[1].replace("00101","0010"+i),original.atctl.lines[2]);
  }
  record.atctl.response = record.atctl.lines.join("\r\n")+"\r\n";
  await page.pick([asFile(record)]);
  assert.equal(page.get("trend-overlay").checked,size===4);
  if (size===5) {
    changeTrend(page,"trend-layout","overlay");
    assert.ok(!trendBoxes(page).some(b=>b.checked));
    setSeries(page,trendBoxes(page).map(b=>b.value));
  }
  assert.ok(page.get("trend-axis").hidden && page.get("trend-prev").hidden);
  assert.equal(descendants(page.get("plots"),"series-name").length,0);
  assert.equal(page.get("trend-overlap").textContent,"");
  assert.match(page.get("trend-equal").textContent,/Alpha（00101）.*Alpha（00104）/);
  assert.equal(descendants(page.get("plots"),"sample").length,size);
  assert.equal(new Set(trendRows(page).map(r=>r.children[0].textContent)).size,size);
}
// Stack eight labels at precisely the same endpoint. Every PLMN still
// needs a distinct label even when one polyline covers the others.
const dense = openViewer();
const stacked = await Promise.all(demoScans.slice(0,2).map(async file=>{
  const record=JSON.parse(await file.text()), lines=record.atctl.lines;
  for (let i=4;i<=10;i++) lines.splice(-1,0,lines[1].replace("00101",String(100+i).padStart(5,"0")),lines[2]);
  record.atctl.response=lines.join("\r\n")+"\r\n";
  return asFile(record);
}));
await dense.pick(stacked);
assert.equal(dense.get("plots").children.length,10);
changeTrend(dense,"trend-layout","overlay");
const denseCodes = trendBoxes(dense).map(b=>b.value);
for (const codes of [denseCodes.slice(0,4),denseCodes]) {
  setSeries(dense,codes);
  assert.equal(dense.get("trend-label-hint").hidden,true);
  checkEndLabels(dense.get("plots").children[0],codes);
  assert.equal(dense.get("trend-overlap").textContent.split("\n").length,1);
  assert.match(dense.get("trend-overlap").textContent,/全2回の強さ/);
}
const mixedRuns = openViewer();
await mixedRuns.pick([samples[1],asFile({...original,context:{...original.context,run_id:"another-run"}})]);
assert.ok(mixedRuns.get("trend-axis").hidden);
const irregular = openViewer();
await irregular.pick([samples[0],asFile({...JSON.parse(await samples[1].text()),
  started_at:"2026-01-15T09:05:10.000+09:00"}),demoScans[2]]);
const fractionAtSecondScan = () => {
  const [a,b,c] = descendants(irregular.get("plots"),"sample").slice(0,3).map(m=>position(m)[0]);
  return (b-a)/(c-a);
};
assert.equal(fractionAtSecondScan(), 0.5);
changeTrend(irregular,"trend-axis","elapsed");
assert.ok(Math.abs(fractionAtSecondScan() - 309/600) < 1e-8);
irregular.get("trend-next").click();
assert.match(irregular.get("trend-time").textContent,/開始から5分9秒/);
console.log("PASS overlay, distinct PLMNs, time origin, cursor, narrow charts, pair, source rows and unchanged exports");

// An unsuccessful addition must not hide a warning about records still open.
const conflict = openViewer();
await conflict.pick([samples[0], asFile({...original, finished_at:"2026-01-15T09:00:26.000+09:00"})]);
const conflictMessage = conflict.get("message").textContent;
assert.match(conflictMessage, /同じ開始時刻/);
await conflict.pick([malformed]);
checkGuidance(conflict.get, true);
assert.ok(conflict.get("message").textContent.includes(conflictMessage));
assert.match(conflict.get("message").textContent, /broken\.json.*ファイルを追加…/);
conflict.get("clear-sources").click();
assert.equal(conflict.get("message").hidden, true);

const task = openViewer();
const ui = task.get;
const plain = { dataTransfer: {types: ["text/plain"]}, preventDefault() { assert.fail("intercepted text"); } };
task.events.dragenter(plain);
task.events.dragover(plain);
task.events.drop(plain);
assert.equal(ui("drop-overlay").hidden, true);
const fileDrag = { dataTransfer: {types: ["Files"]}, preventDefault() {} };
task.events.dragenter(fileDrag);
task.events.dragenter(fileDrag);
task.events.dragleave(fileDrag);
assert.equal(ui("drop-overlay").hidden, false);
task.events.dragend();
assert.equal(ui("drop-overlay").hidden, true);
await task.pick([samples[2]]);
checkGuidance(ui, true);
assert.match(ui("files").textContent, /測定記録を追加してください/);
assert.equal(ui("pick-files").textContent, "ファイルを追加…");
assert.equal(ui("pick-folder").textContent, "フォルダーを追加…");
assert.equal(ui("viewer").hidden, true);
assert.equal(ui("raw-section").hidden, true);
assert.equal(ui("operator-details").open, true);
assert.equal(task.saveCount("operators"), 2);
assert.equal(JSON.parse(await task.save("operators", "json")).operators.length, 2);
await task.drop([directory(samples.slice(0, 2))]);
checkGuidance(ui, true);
assert.deepEqual(task.counts(), modes.eligible);
const alphaBands = JSON.parse(await task.save("bands","json")).bands;
assert.deepEqual(alphaBands.map(r=>[r.band,r.strongest_scans]), [["B1",2],["B3",0]]);
assert.equal(ui("decision").hidden, true);
assert.equal(ui("pair").hidden, true);
assert.match(ui("snapshot").textContent, /09:09:00/);
assert.equal(ui("exclusion-count").hidden, true);
assert.equal(ui("raw").tHead.children[0].children.length, 18);
ui("open-operators").click();
assert.ok(ui("operator-summary").focused);
ui("back-conditions").click();
assert.ok(ui("open-operators").focused);
task.mode("listed");
assert.equal(ui("pair").hidden, false);
ui("pair").open = true;
ui("pair").ontoggle();
assert.match(ui("pair-tables").textContent, /Beta（00102）.*Alpha（00101）/);
assert.deepEqual(tableRows(task, "pair-tables").map(r => r.slice(1)), [
  ["2回", "11 dB", "0回", "—"], ["0回", "—", "0回", "—"], ["0回", "—", "2回", "3.5 dB"]
]);
assert.match(ui("pair-times").textContent, /09:00:25−74−84Beta（00102）　10 dB/);
assert.match(ui("pair-times").textContent, /品質（RSRQ）/);
ui("second-code").value = "00102";
ui("second-code").onchange({target: ui("second-code")});
assert.match(ui("pair-result").textContent, /異なる2つ/);
assert.equal(ui("pair-times").textContent, "");
ui("second-code").value = "00101";
ui("second-code").onchange({target: ui("second-code")});
ui("band-code").value = "00101";
ui("band-code").onchange();
assert.equal(task.saveCount("bands"), 2);
assert.deepEqual(JSON.parse(await task.save("bands", "json")).bands, alphaBands);
await checkDelimitedExports(task, "bands", alphaBands);
assert.equal(task.saveCount("comparison"), 2);
assert.equal(task.saveCount("cells"), 6);
ui("trend-layout").onchange({target:{value:"separate"}});
const mark = ui("plots").children[0].children[1].children.find(c => c.className === "sample");
assert.equal(mark.attrs.tabindex, "0");
for (const key of ["Enter", " "]) {
  let handled = false;
  mark.events.keydown({key, preventDefault() { handled = true; }});
  assert.ok(handled && ui("raw-title").focused);
  assert.equal(ui("raw-code").value, "00102");
  assert.equal(task.saveCount("cells"), 1);
  ui("back-comparison").click();
  assert.ok(mark.focused);
}
ui("network-stats").tBodies[0].children[1].children[1].children[0].click();
assert.equal(ui("raw-code").value, "00101");
assert.equal(task.saveCount("cells"), 2);
ui("date-from").value = "2027-01-01";
ui("date-from").events.change();
checkGuidance(ui, true);
assert.match(ui("period-text").textContent, /^記録日数 0日　/);
assert.equal(ui("method").hidden, true);
assert.equal(task.saveCount("cells"), 0);
assert.match(ui("decision").textContent, /期間・時間帯/);
ui("date-to").value = "2026-01-01";
ui("date-to").events.change();
assert.ok(ui("comparison-exports").disabled && ui("bands-exports").disabled && ui("cells-exports").disabled);
assert.equal(ui("operators-exports").disabled, false);
ui("reset-conditions").click();
assert.deepEqual(task.counts(), modes.eligible);
assert.equal(ui("method").hidden, false);
assert.equal(ui("band-code").value, "");
assert.equal(ui("date-from").value, "");
assert.equal(ui("raw-code").value, "");
ui("source-manager").click();
assert.equal(ui("source-manager").attrs["aria-expanded"], "true");
assert.equal(ui("source-tools").hidden, false);
ui("clear-sources").click();
checkGuidance(ui, false);
assert.ok(ui("source-tools").hidden && ui("records").hidden && ui("conditions").hidden);
assert.equal(ui("pick-files").textContent, selectors[0]);
await task.pick([samples[0]]);
checkGuidance(ui, true);
assert.match(ui("files").textContent, /測定記録 1件.*事業者一覧 0件/);
assert.match(ui("snapshot").textContent, /事業者一覧のJSONを追加/);
ui("source-manager").click();
ui("remove-source").click();
checkGuidance(ui, false);
console.log("PASS full-page drop, import controls, comparison details, return focus, filters and save ranges");

const multi = openViewer();
const secondList = JSON.parse(await samples[2].text());
secondList.checked_at = "2026-01-15T09:16:00.000+09:00";
await multi.pick([...samples, asFile(secondList)]);
assert.deepEqual(multi.counts().slice(0, 4), modes.all.slice(0, 4));
assert.ok(multi.get("modes").hidden);
const source = multi.get("snapshot-select");
source.value = source.children[1].value;
source.onchange({target: source});
assert.deepEqual(multi.counts(), modes.eligible);
const inspect = multi.get("operator-select");
assert.equal(inspect.value, source.value);
inspect.value = source.children[2].value;
inspect.onchange();
assert.notEqual(inspect.value, source.value);
assert.match(multi.get("operator-source").textContent, /表示のみ/);
const selectedList = JSON.parse(await multi.save("comparison", "json")).conditions.operator_list;
assert.equal(selectedList.id, source.value);
assert.notEqual(JSON.parse(await multi.save("operators", "json")).operators[0].checked_at, selectedList.checked_at);
const inspectedList = inspect.value;
await multi.drop([brokenEntry]);
assert.equal(inspect.value, inspectedList);
assert.equal(source.value, selectedList.id);
multi.get("open-operators").click();
assert.equal(inspect.value, source.value);
multi.get("reset-conditions").click();
assert.equal(source.value, "");
assert.equal(multi.get("modes").hidden, true);
assert.equal(JSON.parse(await multi.save("comparison", "json")).conditions.operator_list, null);
const another = structuredClone(original);
another.context.site_id = "another-site";
another.context.site_name = "Sample B";
await multi.pick([asFile(another)]);
checkGuidance(multi.get, true);
assert.equal(multi.get("viewer").hidden, true);
assert.equal(multi.get("site-choice").hidden, false);
assert.ok(multi.get("site-select").children.some(option => option.textContent.includes("架空データ")));
multi.get("site-select").value = "site:another-site";
multi.get("site-select").onchange();
multi.get("reset-conditions").click();
assert.equal(multi.get("site-select").value, "site:another-site");
assert.match(multi.get("snapshot").textContent, /事業者一覧のJSONを追加/);
assert.deepEqual(multi.counts(), [3, 3, 0, 4, 4, 0]);
console.log("PASS independent operator inspection, site isolation and reset");
// Alpha has two cells per scan. Beta is absent and Gamma barred in the first scan.
const partial = structuredClone(original);
partial.atctl.lines.splice(4, 2);
partial.atctl.lines[5] = partial.atctl.lines[5].replace(/,0$/, ",1");
partial.atctl.response = partial.atctl.lines.join("\r\n") + "\r\n";
const uneven = openViewer();
await uneven.pick([asFile(partial), samples[1], samples[2]]);
uneven.mode("all");
for (const metric of ["power", "quality"]) {
  uneven.get("metric").onchange({ target: { value: metric } });
  assert.deepEqual(uneven.counts().slice(0, 3), [3, 4, 1]);
  uneven.get("trend-layout").onchange({target:{value:"separate"}});
  const captions = uneven.get("plots").children.map(f => f.children[0].textContent);
  assert.deepEqual(captions, ["Beta00102観測 1/2回", "Alpha00101観測 2/2回", "Gamma00103観測 1/2回"]);
}
uneven.mode("listed");
uneven.get("time-to").value = "09:05";
uneven.get("time-to").events.change();
assert.deepEqual(uneven.counts().slice(0, 3), [2, 1, 0]);
assert.match(uneven.get("plots").textContent, /Beta00102観測 0\/1回/);
expand(uneven,"pair");
assert.match(uneven.get("pair-result").textContent,/同じ測定で比較できる値がありません/);
assert.equal(uneven.get("pair-tables").textContent+uneven.get("pair-joint").textContent,"");
expand(uneven,"frequency-details");
assert.equal(uneven.get("peer-choice").hidden,true);
assert.equal(tableRows(uneven,"frequency-results")[0][1],"1回");
uneven.get("time-to").value = "08:00";
uneven.get("time-to").events.change();
assert.equal(uneven.get("plots").textContent, "表示できる測定点がありません。");
console.log("PASS network captions, partial observations, metric switches and time filters");

const measurement = openViewer();
const previousName = new File([samples[0]], "lte-scan-20260115-090025-after-ntp-4-abc.json");
// Old and new names identify the same measurement by content and timestamps.
await measurement.pick([previousName, samples[1]]);
assert.deepEqual(measurement.counts(), [3, 6, 3, 8, 4, 0]);
await measurement.pick([samples[0]]);
assert.equal(measurement.get("coverage").textContent, "測定成功 2回　欠測 0回　失敗 0回　未実行 0回　結果不明 0回");
assert.doesNotMatch(measurement.get("raw-scan").textContent, /回目|after-/);
assert.match(measurement.get("raw-scan").textContent, /2026-01-15 09:00:25/);
assert.doesNotMatch(measurement.get("raw").tHead.textContent, /測定回/);
assert.equal(measurement.get("problems").hidden, true);
assert.equal(measurement.get("gaps").hidden, true);
const exported = JSON.parse(await measurement.save("cells", "json")).cells;
assert.deepEqual(exported.map(row=>row.cycle), [1,1,1,1,2,2,2,2]);
assert.deepEqual(measurement.counts(), [3, 6, 3, 8, 4, 0]);
measurement.get("time-to").value = "09:05";
measurement.get("time-to").events.change();
assert.match(measurement.get("coverage").textContent, /^測定成功 1回/);
assert.deepEqual(measurement.counts(), [3, 3, 0, 4, 4, 0]);

// Ninety minutes at two-minute intervals, with a scan after each of five
// exchanges. All records share a location and contain synthetic sample cells.
const series = openViewer();
const scanAt = seconds => {
  const record = structuredClone(original);
  for (const field of ["scheduled_at", "started_at", "finished_at"]) {
    record[field] = new Date(Date.parse(original[field]) + seconds * 1000).toISOString();
  }
  return new File([JSON.stringify(record)], "lte-scan-" + seconds + ".json");
};
const scheduled = Array.from({ length: 46 }, (_, i) => scanAt(i * 120));
const after = Array.from({ length: 5 }, (_, i) => scanAt((i + 1) * 900 + 30));
await series.pick([...after, ...scheduled]);
assert.equal(series.get("coverage").textContent, "測定成功 51回　欠測 0回　失敗 0回　未実行 0回　結果不明 0回");
assert.equal(series.get("raw-scan").children.length, 52); // All plus 51 timestamps.
assert.deepEqual(series.counts(), [3, 153, 150, 100, 4, 0]); // First 100 rows on screen.
const report = JSON.parse(await series.save("comparison", "json"));
assert.equal(report.coverage.normal_scans, 51);
assert.deepEqual(report.comparison.map(row => row.observed_scans), [51, 51, 51]);
assert.equal(JSON.parse(await series.save("cells", "json")).cells.length, 204);
assert.equal(series.saveCount("cells"), 204);
series.get("pages").children.at(-1).click();
assert.match(series.get("count-raw").textContent, /101〜200/);
assert.equal(series.saveCount("cells"), 204);
series.get("pages").children.at(-1).click();
assert.match(series.get("count-raw").textContent, /201〜204/);
assert.equal(series.get("raw").tBodies[0].children.length, 4);
assert.equal(JSON.parse(await series.save("cells", "json")).cells.length, 204);
series.get("pair").open = true;
series.get("pair").ontoggle();
assert.match(series.get("pair-times").textContent, /時間帯別比較/);
console.log("PASS 46 scheduled and 5 post-send measurements in one comparison");

// Network A may have multiple, barred, unmapped or all-zero cells. B is optional.
function recordedAt(time, alpha, beta, mask = original.lte_mask) {
  const record = structuredClone(original);
  record.scheduled_at = record.started_at = record.finished_at = time+":00+09:00";
  record.lte_mask = mask;
  record.context.run_id = "test-"+mask;
  const lines = record.atctl.lines;
  const cells = alpha.map(([channel, power, quality, barred = 0], i) =>
    [i+1, '"4G"', channel, 1, "0001", "0000001", power, quality, power || quality ? -55 : 0, barred].join(","));
  const other = beta ? [lines[4], '1,"4G",100,2,0002,0000002,'+beta.join(",")+",-50,0"] : [];
  record.atctl.lines = [lines[0], lines[1], ...cells, ...other, "OK"];
  record.atctl.response = record.atctl.lines.join("\r\n")+"\r\n";
  return asFile(record);
}

const outcomes = openViewer();
const combinations = [];
for (const power of [-78, -80, -87]) for (const quality of [-9, -12, -14]) {
  combinations.push(recordedAt("2026-01-15T09:0"+combinations.length, [[100,power,quality]], [-80,-12]));
}
await outcomes.pick(combinations);
expand(outcomes,"pair");
choose(outcomes,"first-code","00101");
choose(outcomes,"second-code","00102");
assert.deepEqual(tableRows(outcomes,"pair-tables").map(r=>r.slice(1)), [
  ["3回","2 dB","3回","3 dB"], ["3回","—","3回","—"], ["3回","7 dB","3回","2 dB"]
]);
assert.deepEqual(tableRows(outcomes,"pair-joint").map(r=>r.slice(1)),
  Array.from({length:3},()=>["1回","1回","1回"]));
choose(outcomes,"first-code","00102");
assert.equal(outcomes.get("pair-joint").textContent,"");
choose(outcomes,"second-code","00101");
assert.deepEqual(tableRows(outcomes,"pair-tables")[0].slice(1),["3回","7 dB","3回","2 dB"]);

const periods = openViewer();
await periods.pick([
  recordedAt("2026-01-15T09:10", [[100,-80,-10],[5925,-90,-15],[8775,-92,-17]], [-82,-10]),
  recordedAt("2026-01-16T09:10", [[100,-95,-15],[5925,-65,-5,1],[8775,0,0]], [-80,-10]),
  recordedAt("2026-01-16T23:01", [[8775,-84,-8],[100,-84,-12]], [-84,-11]),
  recordedAt("2026-01-16T23:55", [[99999,-90,-16]], [-90,-16]),
  recordedAt("2026-01-17T00:00", [[99999,-86,-13],[8775,-89,-14]])
]);
expand(periods,"frequency-details");
choose(periods,"frequency-code","00101");
choose(periods,"frequency-peer","00102");
choose(periods,"frequency","867.5");
const choices = periods.get("frequency").children.filter(o=>o.value==="867.5");
assert.equal(choices.length,1);
assert.match(choices[0].textContent,/B18・5925.*B26・8775/);
assert.deepEqual(tableRows(periods,"frequency-results").map(r=>r.slice(1)), [
  ["2回","1回"],["−82","−95"],["−83","−80"],["1回","0回"],["1回","0回"],["0回","1回"]
]);
assert.match(periods.get("frequency-note").textContent,/判定できない 1回/);
assert.deepEqual(tableRows(periods,"frequency-results",1), [
  ["2026-01-15","0 / 1","0回","0回","0回"],["2026-01-16","1 / 2","0回","0回","1回"]
]);
choose(periods,"frequency-peer","solo");
assert.deepEqual(tableRows(periods,"frequency-results").map(r=>r.slice(1)), [["3回","1回"],["−84","−95"]]);
assert.equal(JSON.parse(await periods.save("cells","json")).cells.length,15);
expand(periods,"time-details");
const timeRows = () => tableRows(periods,"time-results").filter(r=>r[1].includes("00101"));
assert.deepEqual(timeRows().map(r=>[r[0], ...r.slice(2)]), [
  ["00時台","1日","1 / 1","−86","−86","−13"],
  ["09時台","2日","2 / 2","−87.5","−93.5","−12.5"],
  ["23時台","1日","2 / 2","−87","−89.4","−13"]
]);
assert.deepEqual(tableRows(periods,"time-results").find(r=>r[0]==="00時台" && r[1].includes("00102")).slice(3),
  ["0 / 1","—","—","—"]);
choose(periods,"time-unit","day");
assert.deepEqual(timeRows().map(r=>r[0]),["2026-01-15","2026-01-16","2026-01-17"]);
assert.match(periods.get("period-text").textContent, /^記録日数 3日　/);
periods.get("time-from").value = "23:00";
periods.get("time-to").value = "01:00";
periods.get("time-to").events.change();
assert.deepEqual(timeRows().map(r=>r[0]),["2026-01-16","2026-01-17"]);
assert.match(periods.get("period-text").textContent, /^記録日数 2日　/);
assert.deepEqual(tableRows(periods,"frequency-results")[0].slice(1),["2回","0回"]);
periods.get("reset-conditions").click();
assert.equal(timeRows().length,3);
console.log("PASS directional differences, all nine joint outcomes, same MHz across bands, local hours and dates");

const settings = openViewer();
await settings.pick([
  recordedAt("2026-01-15T09:10", [[100,-81,-10]], [-83,-15], "0x0A"),
  recordedAt("2026-01-15T09:15", [[100,-78,-10]], [-85,-15], "0Xa")
]);
assert.equal(settings.get("mask-choice").hidden,true);
assert.deepEqual(settings.counts(),[2,4,2,4,2,0]);
await settings.pick([
  recordedAt("2026-01-15T09:20", [[5925,-99,-15]], [-84,-10], "0x1000000000000001"),
  recordedAt("2026-01-15T09:25", [[5925,-98,-15]], [-84,-10], null),
  asFile({context:{...original.context, run_id:"test-0x0A"},scheduled_at:"2026-01-15T09:12:00+09:00",gap:"overlap"})
]);
assert.equal(settings.get("mask-choice").hidden,false);
assert.deepEqual(settings.get("mask-select").children.map(o=>o.value),["","0xa","0x1000000000000001","unknown"]);
for (const id of ["pair","frequency-details","time-details"]) expand(settings,id);
choose(settings,"mask-select","0xa");
// The skipped slot between the two scans breaks both traces.
assert.deepEqual(settings.counts(),[2,4,0,4,2,0]);
assert.match(settings.get("coverage").textContent,/未実行 1回/);
assert.match(settings.get("pair-result").textContent,/2回/);
assert.equal(tableRows(settings,"time-results")[0][3],"2 / 2");
assert.equal(tableRows(settings,"frequency-results")[0][1],"2回");
assert.equal(JSON.parse(await settings.save("cells","json")).cells.length,4);
choose(settings,"mask-select","0x1000000000000001");
assert.match(settings.get("coverage").textContent,/未実行 0回/);
assert.equal(JSON.parse(await settings.save("comparison","json")).coverage.normal_scans,1);
choose(settings,"mask-select","unknown");
assert.equal(settings.saveCount("cells"),2);
settings.get("reset-conditions").click();
assert.equal(settings.get("mask-select").value,"");
assert.equal(settings.saveCount("cells"),8);
await settings.pick([asFile(another)]);
choose(settings,"site-select","site:another-site");
assert.equal(settings.get("mask-choice").hidden,true);
assert.equal(settings.get("mask-select").value,"");
assert.deepEqual(settings.counts(),[3,3,0,4,4,0]);
const undated = openViewer();
await undated.pick([asFile(original.atctl)]);
assert.match(undated.get("period-text").textContent, /^記録日数 不明　/);
expand(undated,"time-details");
assert.match(undated.get("time-note").textContent,/測定時刻が不明な 1回/);
assert.equal(undated.get("time-results").textContent,"");
console.log("PASS equivalent, different and missing LTE masks, scan scopes, gaps, details and reset");

function withReadings(changes) {
  const record = structuredClone(original);
  for (const [index, readings] of Object.entries(changes)) {
    const cell = record.atctl.lines[index].split(",").slice(0, 6);
    record.atctl.lines[index] = [...cell, ...readings].join(",");
  }
  record.atctl.response = record.atctl.lines.join("\r\n") + "\r\n";
  return asFile(record);
}

// Alpha still has a B3 candidate. Beta has no usable cell in the first scan.
const zero = [0, 0, 0, 0];
const filtered = openViewer();
await filtered.pick([withReadings({2: zero, 5: zero}), samples[1], samples[2]]);
assert.equal(filtered.get("exclusion-notice").hidden, false);
assert.match(filtered.get("exclusion-count").textContent, /1行/);
assert.match(filtered.get("announce").textContent, /比較から除外.*1行/);
assert.deepEqual(filtered.counts(), modes.eligible);
const expectedCells = structuredClone(reference.get("eligible/cells"));
expectedCells.cells = expectedCells.cells.filter(row=>row.cycle<=2);
assert.deepEqual(Object.keys(expectedCells.cells[0]), [
  "cycle", "started_at", "finished_at", "status", "operator_long", "operator_short", "plmn", "cell_index", "rat",
  "channel", "pci", "tac", "cell_id", "rsrp_dbm", "rsrq_db", "cba", "band", "downlink_mhz", "rssi_dbm"
]);
Object.assign(expectedCells.cells[0], {rsrp_dbm: 0, rsrq_db: 0, rssi_dbm: 0});
for (const table of ["comparison", "bands", "cells", "operators"]) {
  const output = JSON.parse(await filtered.save(table, "json"));
  if (table === "cells") assert.deepEqual(output, expectedCells);
  if (table === "operators") assert.deepEqual(output, reference.get("eligible/operators"));
  if (table === "comparison") {
    const [r] = output.comparison;
    assert.deepEqual([r.rsrp_median_dbm, r.rsrp_min_dbm, r.rsrp_max_dbm, r.rsrq_median_db,
      r.rsrq_min_db, r.rsrq_max_db, r.observed_scans, r.barred_only_scans], [-91, -94, -88, -13.5, -15, -12, 2, 0]);
  }
  if (table === "bands") assert.deepEqual(output.bands.map(
    r => [r.band, r.observed_scans, r.rsrp_max_dbm, r.strongest_scans]), [["B1", 1, -88, 1], ["B3", 2, -92, 1]]);
  await checkDelimitedExports(filtered, table, output[table]);
}
assert.equal(filtered.get("decision").hidden, true);
assert.match(filtered.get("comparison").tBodies[0].children[0].children[2].textContent, /−91$/);
const mixed = filtered.get("raw").tBodies[0].children;
assert.equal(mixed.length, 4);
assert.equal(mixed[0].children[0].textContent, "※");
assert.equal(mixed[0].attrs["aria-describedby"], "exclusion-reason");
assert.match(filtered.get("exclusion-reason").textContent, /^※ .*すべて0.*1行/);
assert.equal(mixed[0].children[1].textContent, original.finished_at);
assert.equal(mixed[1].children[0].textContent, "");
assert.doesNotMatch(filtered.get("raw").tBodies[0].textContent, /比較から除外|すべて0/);
const marks = () => filtered.get("plots").children[0].children[1].children.filter(n => n.className === "sample");
assert.match(marks()[0].attrs["aria-label"], /−94 dBm/);
filtered.get("metric").onchange({target: {value: "quality"}});
assert.match(marks()[0].attrs["aria-label"], /−15 dB/);
filtered.get("show-excluded").click();
assert.ok(filtered.get("raw-title").focused);
assert.match(filtered.get("count-raw").textContent, /比較から除外した行のみ.*4行中 1行/);
assert.equal(filtered.get("show-excluded").hidden, true);
assert.doesNotMatch(filtered.get("exclusion-reason").textContent, /※/);
const [excludedRow] = filtered.get("raw").tBodies[0].children;
assert.equal(excludedRow.children.length, 18);
assert.equal(excludedRow.children[0].textContent, original.finished_at);
assert.equal(excludedRow.attrs["aria-describedby"], "exclusion-reason");
assert.deepEqual(excludedRow.children.slice(3, 6).map(c => c.textContent), ["0", "0", "0"]);
assert.deepEqual(filtered.counts().slice(0, 4), [1, 2, 1, 1]);
marks()[0].events.click();
assert.equal(filtered.get("raw").tBodies[0].children.length, 2);
filtered.get("clear-raw").click();
assert.equal(filtered.get("announce").textContent, "4行");
assert.deepEqual(JSON.parse(await filtered.save("cells", "json")), expectedCells);
filtered.mode("listed");
filtered.get("pair").open = true;
filtered.get("pair").ontoggle();
assert.match(filtered.get("exclusion-count").textContent, /2行/);
assert.match(filtered.get("pair-result").textContent, /1回/);
assert.deepEqual(filtered.counts(), [2, 3, 1, 6, 3, 2]);
filtered.get("show-excluded").click();
filtered.get("raw-code").value = "00102";
filtered.get("raw-code").onchange();
assert.deepEqual(JSON.parse(await filtered.save("cells", "json")).cells.map(r => r.plmn), ["00102"]);
filtered.get("time-from").value = "09:05";
filtered.get("time-from").events.change();
assert.equal(filtered.get("exclusion-notice").hidden, true);
assert.equal(filtered.get("clear-raw").hidden, true);
assert.doesNotMatch(filtered.get("announce").textContent, /比較から除外/);
assert.deepEqual(filtered.counts(), [2, 2, 0, 3, 3, 2]);
console.log("PASS zero readings, alternate cells, comparisons, source navigation, time filters and exports");

// No unbarred candidate remains between two valid observations. Do not join the line.
const noCandidate = withReadings({2: zero, 3: [-94, -15, -66, 1]});
const interrupted = openViewer();
await interrupted.pick([scanAt(-120), noCandidate, samples[1], samples[2]]);
for (const metric of ["power", "quality"]) {
  interrupted.get("metric").onchange({target: {value: metric}});
  assert.deepEqual(interrupted.counts(), [1, 2, 0, 6, 2, 2]);
}
const [summary] = JSON.parse(await interrupted.save("comparison", "json")).comparison;
assert.deepEqual([summary.normal_scans, summary.observed_scans, summary.barred_only_scans], [3, 2, 0]);
const noValues = openViewer();
await noValues.pick([withReadings({2: zero, 3: zero}), samples[2]]);
assert.deepEqual(noValues.counts(), [1, 0, 0, 2, 0, 2]);
assert.match(noValues.get("coverage").textContent, /測定成功 1回　欠測 0回/);
assert.match(noValues.get("decision").textContent, /比較に使える測定値がありません/);
assert.match(noValues.get("comparison").tBodies[0].textContent, /比較できる値なし/);
assert.equal(noValues.get("comparison").tBodies[0].children[0].children[3].children[1].textContent,"—");
assert.equal(noValues.get("frequency-details").hidden,true);
assert.equal(JSON.parse(await noValues.save("comparison", "json")).comparison[0].rsrp_max_dbm, null);
assert.ok(noValues.get("show-excluded").hidden);
assert.equal(noValues.get("raw").tHead.children[0].children.length, 18);
noValues.mode("all");
assert.equal(noValues.get("show-excluded").hidden, false);
assert.equal(noValues.get("trend-unavailable").hidden,false);
assert.match(noValues.get("trend-unavailable").textContent,/Alpha（00101）.*0\/1回.*比較できる値なし/);
noValues.get("trend-layout").onchange({target:{value:"separate"}});
assert.match(noValues.get("plots").textContent, /比較できる値なし/);

// Quectel's RSRQ=0 example omits RSSI. A tied cell has a recorded RSSI of zero.
const partialZeros = openViewer();
await partialZeros.pick([withReadings({2: [-74, 0, 0], 3: [-74, -10, 0, 0], 5: [0, 0, 0], 7: [0, 0, -64, 0]})]);
assert.equal(partialZeros.get("exclusion-notice").hidden, true);
const unfiltered = JSON.parse(await partialZeros.save("comparison", "json")).comparison;
assert.deepEqual(unfiltered.map(r => [r.plmn, r.rsrp_max_dbm, r.rsrq_median_db]),
  [["00102", 0, 0], ["00103", 0, 0], ["00101", -74, -5]]);
assert.deepEqual([unfiltered[2].rsrq_min_db,unfiltered[2].rsrq_max_db],[-10,0]);
const manyZeros = openViewer();
const zeroScans = await Promise.all(Array.from({length: 51}, async (_, i) => {
  const sample = JSON.parse(await scanAt(i * 120).text());
  sample.atctl = JSON.parse(await withReadings({2: zero, 3: zero}).text()).atctl;
  return asFile(sample);
}));
await manyZeros.pick(zeroScans);
assert.equal(manyZeros.saveCount("cells"), 204);
assert.match(manyZeros.get("exclusion-reason").textContent, /102行/);
assert.equal(manyZeros.get("raw").tBodies[0].children.filter(tr => tr.children[0].textContent === "※").length, 50);
manyZeros.get("show-excluded").click();
assert.equal(manyZeros.saveCount("cells"), 102);
assert.equal(manyZeros.get("raw").tHead.children[0].children.length, 18);
manyZeros.get("pages").children.at(-1).click();
assert.equal(manyZeros.get("raw").tBodies[0].children.length, 2);
const onlyZeros = JSON.parse(await manyZeros.save("cells", "json")).cells;
assert.ok(onlyZeros.every(r => r.plmn === "00101" && r.rsrp_dbm === 0));
await checkDelimitedExports(manyZeros, "cells", onlyZeros);
manyZeros.get("clear-raw").click();
assert.equal(manyZeros.saveCount("cells"), 204);
console.log("PASS mixed and all-excluded pages, per-row accessible reference and unmodified filtered exports");
console.log("PASS missing representatives, chart breaks, CBA, partial zeros and absent RSSI");

const missing = structuredClone(original);
missing.result = "no_cells";
missing.atctl.lines = ["AT+QOPS", "OK"];
missing.atctl.response = "AT+QOPS\r\nOK\r\n";
const gap = openViewer();
await gap.pick([asFile(missing), samples[1]]);
assert.deepEqual(gap.counts(), [3, 3, 0, 4, 4, 0]);
assert.equal(gap.get("coverage").textContent, "測定成功 1回　欠測 1回　失敗 0回　未実行 0回　結果不明 0回");
assert.equal(gap.get("problems").hidden, true);
moveCursor(gap.get("plots").children[0],"Home");
assert.equal(descendants(gap.get("plots"),"selected-point").length,0);
assert.ok(trendRows(gap).every(row => row.children[1].textContent === "—" && !row.children[3].children.length));
gap.get("trend-next").click();
assert.equal(descendants(gap.get("plots"),"selected-point").length,3);

// Only the valid sample contributes cells. Skipped/uncertain slots have no
// modem response, whereas errors and timeouts have their own scan records.
const slot = (gap, minute, context=original.context) => asFile({
  context, scheduled_at: "2026-01-15T09:0" + minute + ":00.000+09:00", gap
});
// Full traces, one shared section, separate sections, an endpoint-only
// tie and a crossing. All comparisons use synthetic PLMNs and files in memory.
const tieScan = (minute,a,b,aq=-9,bq=-12,barred=0) =>
  recordedAt("2026-01-15T09:0"+minute, [[100,a,aq,barred]], [b,bq]);
const tied = openViewer();
await tied.pick([tieScan(0,-75,-75), tieScan(1,-80,-80), tieScan(2,-81,-81,-10,-10)]);
const ties = tied.get, tiedChart = () => ties("plots").children[0];
checkEndLabels(tiedChart(),["00101","00102"]);
assert.match(ties("trend-overlap").textContent,/Alpha（00101）とBeta（00102）は全3回の強さが同じ/);
assert.equal(ties("trend-equal").textContent,"");
const ends = descendants(tiedChart(),"series-leader").map(l=>l.attrs);
assert.equal(ends[0].y1,ends[1].y1);
assert.notEqual(ends[0].y2,ends[1].y2);
moveCursor(tiedChart(),"End");
changeTrend(tied,"metric","quality");
checkEndLabels(tiedChart(),["00101","00102"]);
assert.equal(ties("trend-overlap").textContent,"");
assert.match(ties("trend-equal").textContent,/品質が同じ/);
assert.equal(descendants(tiedChart(),"selected-point").length,2);
setSeries(tied,["00101"]);
assert.equal(ties("trend-overlap").textContent+ties("trend-equal").textContent,"");

const sections=openViewer(), section=sections.get;
await sections.pick([tieScan(0,-80,-75),tieScan(1,-78,-85),tieScan(2,-80,-80),
  tieScan(3,-81,-81),tieScan(4,-84,-84),tieScan(5,-78,-90)]);
assert.match(section("trend-overlap").textContent,/^3〜5回目は.*の線が重なっています。$/);
assert.equal(section("trend-equal").textContent,"");
section("time-from").value="09:02";
section("time-to").value="09:05";
section("time-from").events.change();
assert.match(section("trend-overlap").textContent,/全3回の強さ/);
changeTrend(sections,"metric","quality");
assert.equal(section("trend-overlap").textContent+section("trend-equal").textContent,"");

const broken=openViewer();
await broken.pick([tieScan(0,-80,-80), tieScan(1,-81,-81),tieScan(2,-70,-85),
  tieScan(3,-90,-90),tieScan(4,-89,-89),tieScan(5,0,-75,0,-8)]);
const br=broken.get;
assert.equal(br("trend-overlap").textContent,"");
assert.match(br("trend-equal").textContent,/^1〜2回目は.*の線が重なって/);
br("trend-next").click();
br("trend-next").click();
assert.equal(br("trend-equal").textContent,"");
br("trend-next").click();
assert.match(br("trend-equal").textContent,/^4〜5回目は.*の線が重なって/);
moveCursor(br("plots").children[0],"End");
checkEndLabels(br("plots").children[0],["00102"]);
assert.equal(br("trend-equal").textContent,"");
assert.equal(trendRows(broken).find(r=>r.dataset.plmn==="00101").children[1].textContent,"—");
const tieGap=openViewer(), firstTie=tieScan(0,-83,-83);
await tieGap.pick([firstTie,slot("conditions",1,JSON.parse(await firstTie.text()).context),tieScan(2,-84,-84),
  tieScan(3,-85,-85,-10,-10,1),tieScan(4,-92,-92)]);
assert.equal(tieGap.get("trend-overlap").textContent,"");
assert.match(tieGap.get("trend-equal").textContent,/この測定では.*強さが同じ/);
assert.doesNotMatch(tieGap.get("trend-equal").textContent,/重なって/);
console.log("PASS shared endpoints, complete traces, crossings, shared intervals, filters, excluded values and gaps");

for (const [status, label] of [["error", "エラー"], ["timeout", "タイムアウト"]]) {
  const failed = structuredClone(original);
  failed.result = failed.atctl.status = status;
  failed.atctl.lines = status === "error" ? ["AT+QOPS", "ERROR"] : ["AT+QOPS"];
  failed.atctl.response = failed.atctl.lines.join("\r\n") + "\r\n";
  const page = openViewer();
  await page.pick([asFile(failed), slot("conditions", 1), slot("unverified", 2), samples[1]]);
  assert.equal(page.get("coverage").textContent, "測定成功 1回　欠測 0回　失敗 1回　未実行 1回　結果不明 1回");
  assert.equal(page.get("problems").textContent, "失敗の内訳　" + label + " 1回");
  assert.equal(page.get("gaps").hidden, false);
  assert.match(page.get("gap-list").textContent, /走査条件を確認できず.*結果不明/);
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
