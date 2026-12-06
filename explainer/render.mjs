#!/usr/bin/env node
// Turns an explainer spec (JSON) into one self-contained HTML file.
// Usage: node render.mjs <spec.json> [out.html]
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));

const esc = (s) =>
  String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
// `code` spans are the only inline formatting a spec can use.
const inline = (s) => esc(s).replace(/`([^`]+)`/g, "<code>$1</code>");
const isText = (v) => typeof v === "string" && v.trim() !== "";

function checkDecision(spec) {
  const errors = [];
  const warnings = [];
  const long = (where, value, max) => {
    if (isText(value) && value.length > max) warnings.push(`${where}: ${value.length} characters, aim for ${max} or fewer`);
  };

  if (!isText(spec.question)) errors.push("question: required");
  if (!isText(spec.why)) errors.push("why: required, what is being decided and why it matters to the user");
  long("why", spec.why, 320);
  long("example", spec.example, 220);

  const options = Array.isArray(spec.options) ? spec.options : [];
  if (options.length < 2 || options.length > 4) errors.push(`options: need 2 to 4, got ${options.length}`);
  const ids = new Set();
  options.forEach((o, i) => {
    const at = `options[${i}]`;
    if (!isText(o?.id)) errors.push(`${at}.id: required`);
    else if (ids.has(o.id)) errors.push(`${at}.id: "${o.id}" is used twice`);
    else ids.add(o.id);
    if (!isText(o?.name)) errors.push(`${at}.name: required`);
    if (!isText(o?.summary)) errors.push(`${at}.summary: required, one line`);
    long(`${at}.name`, o?.name, 32);
    long(`${at}.summary`, o?.summary, 90);
    for (const key of ["gives", "costs"]) {
      const list = o?.[key];
      if (!Array.isArray(list) || list.length === 0 || !list.every(isText)) errors.push(`${at}.${key}: need at least one line`);
      else list.forEach((line, j) => long(`${at}.${key}[${j}]`, line, 120));
    }
  });

  if (!ids.has(spec.recommend?.id)) errors.push(`recommend.id: must be one of ${[...ids].join(", ") || "the option ids"}`);
  if (!isText(spec.recommend?.why)) errors.push("recommend.why: required, the reasoning is how the user learns");

  if (spec.compare !== undefined) {
    if (!Array.isArray(spec.compare)) errors.push("compare: must be a list of rows");
    else
      spec.compare.forEach((row, i) => {
        if (!isText(row?.label)) errors.push(`compare[${i}].label: required`);
        for (const key of Object.keys(row?.values ?? {}))
          if (!ids.has(key)) errors.push(`compare[${i}].values: "${key}" is not an option id`);
      });
  }
  return { errors, warnings };
}

function renderDecision(spec) {
  const rec = spec.recommend.id;
  const picked = spec.options.find((o) => o.id === rec);
  const list = (items) => `<ul>${items.map((t) => `<li>${inline(t)}</li>`).join("")}</ul>`;

  const cards = spec.options
    .map(
      (o, i) => `
    <button type="button" class="opt" data-i="${i}" aria-pressed="${o.id === rec}" aria-controls="panel-${i}">
      <span class="opt-head"><span class="letter">${esc(o.id)}</span>${o.id === rec ? '<span class="badge">My pick</span>' : ""}</span>
      <span class="opt-name">${inline(o.name)}</span>
      <span class="opt-sum">${inline(o.summary)}</span>
    </button>`,
    )
    .join("");

  const panels = spec.options
    .map(
      (o, i) => `
    <section class="panel box${o.id === rec ? " on" : ""}" id="panel-${i}" data-i="${i}">
      <h3>${esc(o.id)} · ${inline(o.name)}</h3>
      <div class="cols">
        <div class="gives"><div class="label">What you get</div>${list(o.gives)}</div>
        <div class="costs"><div class="label">What it costs you</div>${list(o.costs)}</div>
      </div>
      ${isText(o.detail) ? `<p class="detail muted">${inline(o.detail)}</p>` : ""}
    </section>`,
    )
    .join("");

  const compare = spec.compare?.length
    ? `
  <div class="box table-wrap">
    <table>
      <thead><tr><th></th>${spec.options.map((o) => `<th class="${o.id === rec ? "rec" : ""}">${esc(o.id)}<span class="th-name"> · ${inline(o.name)}</span></th>`).join("")}</tr></thead>
      <tbody>${spec.compare
        .map(
          (row) =>
            `<tr><th scope="row">${inline(row.label)}</th>${spec.options
              .map((o) => `<td class="${o.id === rec ? "rec" : ""}">${inline(row.values?.[o.id] ?? "—")}</td>`)
              .join("")}</tr>`,
        )
        .join("")}</tbody>
    </table>
  </div>`
    : "";

  const body = `
<div class="stack">
  <p>${inline(spec.why)}</p>
  ${isText(spec.example) ? `<p class="muted"><span class="label">Example</span>&nbsp; ${inline(spec.example)}</p>` : ""}
  <p class="muted small">Tap an option to see what it gives and costs.</p>
  <div class="options">${cards}</div>
  <div class="panels">${panels}</div>
  ${compare}
  <div class="box tint"><strong>➡️ My pick: ${esc(picked.id)} · ${inline(picked.name)}.</strong> ${inline(spec.recommend.why)}</div>
</div>
<script>
  const cards = document.querySelectorAll(".opt");
  for (const card of cards)
    card.addEventListener("click", () => {
      for (const c of cards) c.setAttribute("aria-pressed", String(c === card));
      for (const p of document.querySelectorAll(".panel")) p.classList.toggle("on", p.dataset.i === card.dataset.i);
    });
</script>`;
  return { title: spec.question, body };
}

const kinds = { decision: { check: checkDecision, render: renderDecision } };

const [specPath, outArg] = process.argv.slice(2);
if (!specPath) {
  console.error("usage: node render.mjs <spec.json> [out.html]");
  process.exit(2);
}
let spec;
try {
  spec = JSON.parse(readFileSync(specPath, "utf8"));
} catch (error) {
  console.error(`explainer: cannot read ${specPath}: ${error.message}`);
  process.exit(1);
}
const kind = kinds[spec.kind];
if (!kind) {
  console.error(`explainer: kind must be one of ${Object.keys(kinds).join(", ")}, got ${JSON.stringify(spec.kind)}`);
  process.exit(1);
}
const { errors, warnings } = kind.check(spec);
for (const w of warnings) console.error(`warning: ${w}`);
if (errors.length) {
  for (const e of errors) console.error(`error: ${e}`);
  process.exit(1);
}

const { title, body } = kind.render(spec);
const css = readFileSync(join(here, "templates", "base.css"), "utf8");
const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)}</title>
<style>
${css}
</style>
</head>
<body>${body}
</body>
</html>
`;
const outPath = resolve(outArg ?? specPath.replace(/\.json$/i, "") + ".html");
writeFileSync(outPath, html);
console.log(outPath);
