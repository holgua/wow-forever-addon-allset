// AllSet mock-up kit: builders for the game's pieces (docs/mockup-kit/README.md). Each returns an HTML string; the
// details panel's categories are laid out as the game lays them out (WoW.column, WoW.LAYOUT), WoW.guides draws the
// game's boxes and baselines over them, WoW.place is SetPoint for a piece of your own; WoW.bind
// gives every element with a data-tip the game's tooltip, and WoW.setBar moves a bar to a new value (it glides, as in
// AllSet's panels). Load kit.css with it. No library.
(function () {
  "use strict";
  const esc = s => String(s == null ? "" : s).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

  // The game's class colours (RAID_CLASS_COLORS) and item quality colours (ITEM_QUALITY_COLORS)
  const CLASS = { WARRIOR: "#c69b6d", PALADIN: "#f48cba", HUNTER: "#aad372", ROGUE: "#fff468", PRIEST: "#ffffff",
                  SHAMAN: "#0070dd", MAGE: "#3fc7eb", WARLOCK: "#8788ee", DRUID: "#ff7c0a" };
  const QUALITY = { poor: "#9d9d9d", common: "#ffffff", uncommon: "#1eff00", rare: "#0070dd", epic: "#a335ee", legendary: "#ff8000" };
  const cls = (name, file) => `<span style="color:${CLASS[file] || "#fff"}">${esc(name)}</span>`;

  // A bar: fill 0 to 1, its text, its grade ("good", "warn", "bad", or none: gun metal)
  function bar(fill, text, grade) {
    const f = Math.max(0, Math.min(1, fill || 0));
    return `<div class="wow-bar ${grade || ""}${f === 0 ? " empty" : ""}"><i style="width:${(f * 100).toFixed(2)}%"></i><span>${esc(text)}</span></div>`;
  }
  // Move a bar (the .wow-bar element) to a new value: the fill glides, the text changes once
  function setBar(el, fill, text, grade) {
    const f = Math.max(0, Math.min(1, fill || 0));
    el.className = `wow-bar ${grade || ""}${f === 0 ? " empty" : ""}`;
    el.querySelector("i").style.width = (f * 100).toFixed(2) + "%";
    if (text != null) el.querySelector("span").textContent = text;
  }

  // ---- The game's layout (TreePanel.lua; measured on the 12 Dec 2026 self test, WoWScrnShot_121226_161120) ----
  // Every number in game units. A text row is the game's line height of a 10 font (11), a bar row PR.BAR_H (16), each
  // followed by 8; a category's plate is a 24 high frame (its art 18 high, 3 below its top, 4 to 6 in from its sides),
  // its rows 6 below it, the next plate 4 more below its last row's 8. The stripe behind every second row of a category
  // starts 4 above the row and is 7 taller. tests/visual.py checks these against the test client's details panel.
  const LAYOUT = { width: 276, plate: 24, plateArtTop: 3, plateArt: 18, plateArtLeft: 4, plateArtRight: 6, afterPlate: 6,
                   text: 11, bar: 16, gap: 8, afterCategory: 4, stripeAbove: 4, stripeMore: 7,
                   keyX: 10, keyW: 110, valueX: 132, valueW: 136, labelX: 22, labelW: 232 };
  // Where the game's letters stand, measured on the screenshot: each text's cap line from its row's (or plate's) centre,
  // and the cap height of a 10 and a 12 font; a text's baseline is its cap line plus its cap height
  const LETTERS = { key: -4.6, bar: -3.6, plate: -4.6, cap: { 10: 6.8, 12: 7.8 } };
  const U = n => `calc(var(--u) * ${+(+n).toFixed(3)})`;

  // A FontString as the game sizes it: { x, y, w, h } its box in units (from its parent's top left), size 10 or 12,
  // justify "LEFT", "RIGHT" or "CENTER", cap: its cap line from the box's top; cls: a colour class. The letters are
  // drawn at the game's cap height and stretched to its width (kit.css, --wow-cap-scale and --wow-stretch).
  function fs(text, o) {
    const size = o.size || 10, j = { RIGHT: " r", CENTER: " c" }[o.justify] || "";
    return `<span class="wow-fs s${size}${j}" style="left:${U(o.x)};top:${U(o.y)};width:${U(o.w)};height:${U(o.h)};` +
      `--base:${U(o.cap + LETTERS.cap[size])}"><b class="${o.cls || ""}">${esc(text)}</b></span>`;
  }

  // SetPoint in a mock-up: { point, relativePoint (default: point), x, y (the game's offsets: y up), w, h, parent: { w, h } }
  // gives the frame's box from its parent's top left, { left, top, w, h }, and its CSS (style)
  const H_OF = p => /LEFT/.test(p) ? 0 : /RIGHT/.test(p) ? 1 : 0.5, V_OF = p => /TOP/.test(p) ? 0 : /BOTTOM/.test(p) ? 1 : 0.5;
  function place(o) {
    const point = o.point || "TOPLEFT", rel = o.relativePoint || point, w = o.w || 0, h = o.h || 0, par = o.parent || { w: 0, h: 0 };
    const left = par.w * H_OF(rel) + (o.x || 0) - w * H_OF(point), top = par.h * V_OF(rel) - (o.y || 0) - h * V_OF(point);
    return { left, top, w, h, style: `left:${U(left)};top:${U(top)};width:${U(w)};height:${U(h)}` };
  }

  // A row: { key, value, grade (the value's colour), bar: [fill, text, grade], tip: tooltip lines, id, selected, lines
  // (a value on more than one line) }, at y in a column (WoW.column), or in the flow when y is left out. Its texts sit in
  // the game's boxes: the key and the value centred on the row, 11 high; a bar's number on the bar.
  function rowHeight(r) { return r.bar ? LAYOUT.bar : LAYOUT.text * (r.lines || 1); }
  function row(r, i, y, stripe) {
    const h = rowHeight(r), c = h / 2, L = LAYOUT, top = c - L.text / 2;
    const key = fs(r.key, { x: L.keyX, y: top, w: L.keyW, h: L.text, cap: LETTERS.key + L.text / 2, cls: "gold" });
    const right = r.bar
      ? `<div class="wow-rowbar" style="left:${U(L.valueX)};width:${U(L.valueW)}">${bar(r.bar[0], r.bar[1], r.bar[2])}</div>`
      : fs(r.value, { x: L.valueX, y: r.lines > 1 ? 0 : top, w: L.valueW, h: r.lines > 1 ? h : L.text, cap: LETTERS.key + L.text / 2,
                      justify: "RIGHT", cls: r.grade || "white" });
    const tip = r.tip ? ` data-tip='${esc(JSON.stringify(r.tip))}'` : "";
    const at = y == null ? "" : `top:${U(y)};`;
    const alt = stripe == null ? i % 2 === 1 : stripe;
    return `<div class="wow-row${alt ? " alt" : ""}${r.selected ? " selected" : ""}${y == null ? "" : " at"}"${r.id ? ` id="${esc(r.id)}"` : ""}` +
      ` style="${at}height:${U(h)}"${tip}>${key}${right}</div>`;
  }
  // A category's header plate: the 24 high frame with its art and its white label, centred
  function plate(name, y) {
    return `<div class="wow-plate${y == null ? "" : " at"}"${y == null ? "" : ` style="top:${U(y)}"`}><i></i>` +
      fs(name, { x: LAYOUT.labelX, y: 6, w: LAYOUT.labelW, h: 12, size: 12, justify: "CENTER", cap: LAYOUT.plate / 2 + LETTERS.plate - 6, cls: "white" }) + `</div>`;
  }
  // Categories laid out as the game's details panel does: groups [[name, rows]] give { html, layout, height }; layout
  // lists every piece with its place ({ plate, y, h } or { row, y, h, stripe }) for WoW.guides
  function column(groups) {
    const L = LAYOUT, layout = [];
    let y = 0;
    groups.forEach(([name, rows], gi) => {
      if (gi) y += L.afterCategory;
      layout.push({ plate: name, y, h: L.plate }); y += L.plate + L.afterPlate;
      rows.forEach((r, i) => { const h = rowHeight(r); layout.push({ row: r, y, h, stripe: i % 2 === 1 }); y += h + L.gap; });
    });
    const html = `<div class="wow-col" style="height:${U(y)}">` +
      layout.map(e => e.plate != null ? plate(e.plate, e.y) : row(e.row, 0, e.y, e.stripe)).join("") + `</div>`;
    return { html, layout, height: y };
  }
  // A category (one plate and its rows), laid out by the game's rules
  const category = (name, rows) => column([[name, rows]]).html;
  // The designer's guides over a column (put the result inside the column's parent, at the column's place): the game's
  // frame boxes (dashed), text boxes (dotted) and the baselines its letters stand on; shown while an ancestor has
  // the class wow-guides
  function guides(layout, x0, y0) {
    const L = LAYOUT, ox = x0 || 0, oy = y0 || 0, i = (cls, x, y, w, h) => `<i class="${cls}" style="left:${U(ox + x)};top:${U(oy + y)};width:${U(w)};height:${U(h)}"></i>`;
    return `<div class="wow-gd">` + layout.map(e => {
      if (e.plate != null) return i("fr", 0, e.y, L.width, L.plate) + i("tb", L.labelX, e.y + 6, L.labelW, 12) +
        i("bl", L.labelX, e.y + L.plate / 2 + LETTERS.plate + LETTERS.cap[12], L.labelW, 0);
      const c = e.y + e.h / 2, b = e.row.bar;
      return i("fr", 0, e.y, L.width, e.h) + i("tb", L.keyX, c - L.text / 2, L.keyW, L.text) +
        i("tb", L.valueX, b ? e.y : c - L.text / 2, L.valueW, b ? L.bar : L.text) +
        i("bl", L.keyX, c + LETTERS.key + LETTERS.cap[10], L.keyW, 0) +
        i("bl", L.valueX, c + (b ? LETTERS.bar : LETTERS.key) + LETTERS.cap[10], L.valueW, 0);
    }).join("") + `<i class="lab" style="left:${U(ox + L.keyX)};top:${U(oy - 9)}">KEY_W ${L.keyW}</i>` +
      `<i class="lab" style="left:${U(ox + L.valueX)};top:${U(oy - 9)}">VALUE_W ${L.valueW}</i></div>`;
  }

  // The details panel's header: { level, name, cls, classFile, phrase: [text, grade, tip], zone }
  function head(h) {
    const tip = h.phrase && h.phrase[2] ? ` data-tip='${esc(JSON.stringify(h.phrase[2]))}'` : "";
    return `<div class="wow-head"><div class="wow-portrait">${h.level ? `<b>${esc(h.level)}</b>` : ""}</div><div class="wow-small">` +
      (h.name ? `<div class="wow-normal">${esc(h.name)}</div>` : "") +
      `<div>Level ${esc(h.level)} ${cls(h.cls, h.classFile)}</div>` + (h.zone ? `<div class="grey">${esc(h.zone)}</div>` : "") +
      (h.phrase ? `<div><span class="${h.phrase[1] || ""}"${tip}>${esc(h.phrase[0])}</span></div>` : "") + `</div></div>`;
  }

  // A window: { title, width (units), head, groups: [[name, rows]], tabs: [{ on }], body (extra HTML), close }
  function panel(p) {
    const tabs = p.tabs ? `<div class="wow-tabs">${p.tabs.map((t, i) => `<button class="wow-tab${t.on ? " on" : ""}" data-tab="${i}" aria-label="${esc(t.label || "Player " + (i + 1))}"></button>`).join("")}</div>` : "";
    return `<div class="wow wow-window" style="width:calc(var(--u) * ${p.width || 300})">` +
      `<div class="wow-titlebar">${esc(p.title || "")}</div>${p.close === false ? "" : '<button class="wow-close" aria-label="Close"></button>'}` +
      (p.head ? head(p.head) : "") + (p.groups ? column(p.groups).html : "") + (p.body || "") + tabs + `</div>`;
  }

  // Tooltip lines: "text" (white), or { t: title, c: grade/colour class }, { l, r, lc, rc } (left and right), { gap: true },
  // { wrap: text } (a paragraph)
  function tooltipHTML(lines) {
    return lines.map(x => {
      if (typeof x === "string") return `<div>${esc(x)}</div>`;
      if (x.gap) return '<div class="gap"></div>';
      if (x.t != null) return `<div class="t ${x.c || ""}">${esc(x.t)}</div>`;
      if (x.wrap != null) return `<div class="wrap ${x.c || ""}">${esc(x.wrap)}</div>`;
      return `<div class="l"><span class="${x.lc || ""}">${esc(x.l)}</span>${x.r != null ? `<span class="${x.rc || ""}">${esc(x.r)}</span>` : ""}</div>`;
    }).join("");
  }

  // A party frame: { name, classFile, health 0..1, role "T" "H" "D", badge "has" or "none", offline }
  function unit(u) {
    const c = CLASS[u.classFile] || "#40c040";
    return `<div class="wow wow-unit${u.offline ? " offline" : ""}" style="--c:${c}"${u.tip ? ` data-tip='${esc(JSON.stringify(u.tip))}'` : ""}>` +
      `<i style="width:${((u.offline ? 1 : u.health == null ? 1 : u.health) * 100).toFixed(1)}%"></i><span>${esc(u.name)}</span>` +
      `<div class="wow-role">${esc(u.role || "D")}</div><div class="wow-badge ${u.badge || "none"}"></div></div>`;
  }
  // An equipment slot: { quality, empty, opens (the level an empty slot opens at) }
  const slot = s => s.empty ? `<div class="wow-slot empty">${s.opens ? `<small>${esc(s.opens)}</small>` : ""}</div>`
    : `<div class="wow-slot item" style="--q:${QUALITY[s.quality] || s.quality || QUALITY.common}"></div>`;

  // Hover: the game's tooltip right of what the pointer is on (ANCHOR_RIGHT), kept inside the window
  let tipEl;
  function bind(root) {
    if (!tipEl) { tipEl = document.createElement("div"); tipEl.className = "wow wow-tooltip"; tipEl.setAttribute("role", "tooltip"); document.body.appendChild(tipEl); }
    const show = el => {
      tipEl.innerHTML = tooltipHTML(JSON.parse(el.getAttribute("data-tip")));
      tipEl.classList.add("on");
      const r = el.getBoundingClientRect(), w = tipEl.offsetWidth, h = tipEl.offsetHeight;
      let x = r.right + 6, y = r.top;
      if (x + w > innerWidth - 4) x = Math.max(4, r.left - w - 6);
      if (y + h > innerHeight - 4) y = Math.max(4, innerHeight - h - 4);
      tipEl.style.left = x + "px"; tipEl.style.top = y + "px";
    };
    const hide = () => tipEl.classList.remove("on");
    (root || document).addEventListener("pointerover", e => { const el = e.target.closest && e.target.closest("[data-tip]"); if (el) show(el); });
    (root || document).addEventListener("pointerout", e => { const el = e.target.closest && e.target.closest("[data-tip]"); if (el && !el.contains(e.relatedTarget)) hide(); });
    (root || document).querySelectorAll("[data-tip]").forEach(el => { if (!el.hasAttribute("tabindex")) el.tabIndex = 0; });
    (root || document).addEventListener("focusin", e => { const el = e.target.closest && e.target.closest("[data-tip]"); if (el) show(el); });
    (root || document).addEventListener("focusout", hide);
  }

  window.WoW = { esc, CLASS, QUALITY, cls, bar, setBar, LAYOUT, LETTERS, fs, place, row, plate, category, column, guides, head, panel,
                 tooltipHTML, unit, slot, bind };
})();
