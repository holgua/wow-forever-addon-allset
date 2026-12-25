// AllSet mock-up kit: builders for the game's pieces (docs/mockup-kit/README.md). Each returns an HTML string; the
// Details tab's categories are laid out as the game lays them out (WoW.column, WoW.LAYOUT), WoW.guides draws the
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

  // ---- The game's layout: a player's column on the Details tab, alone (PartyPanel.lua, Header.lua) ----
  // Every number in game units, x from the window's body (12 in from its edge), y from the column's top. The header is 70
  // high; a category is a 24 high row (its arrow at x 10, its name at x 23, a gold rule on its foot), 8 above it (4 above
  // the first) and 4 below; every value row is 24 high, its bar 16 high 4 down, two bars in a row 8 apart, three or more 5;
  // a key is a line of the 12 font (12), a value of the 10 font (10). tests/visual.py checks these against the test
  // client's Details tab (solo-party-panel).
  const LAYOUT = { width: 417, head: 70, name: 7, level: 20, zone: 32, phrase: 44, xp: 60,
                   aboveFirst: 4, above: 8, category: 24, below: 4, arrowX: 10, catText: 7, ruleX: 10, ruleW: 397,
                   row: 24, bar: 16, barTop: 4, gap2: 8, gap3: 5, keyX: 23, keyW: 110, keyTop: 7, valueX: 138, valueW: 269, textTop: 7,
                   size12: 12, size10: 10 };
  // Where the game's letters stand: a text's cap line from the middle of its box, by its font's size (measured on the 12
  // Dec 2026 self test, WoWScrnShot_121226_161120: the labels' 12 font and the bars' numbers, the same fonts as here), and
  // the cap height of a 10 and a 12 font; a text's baseline is its cap line plus its cap height
  const LETTERS = { 12: -4.6, 10: -3.6, cap: { 10: 6.8, 12: 7.8 } };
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

  // A line of text at x, y in the game's box for its font's size
  const line = (text, x, y, w, size, justify, cls) => fs(text, { x, y, w, h: size, size, justify, cap: size / 2 + LETTERS[size], cls });
  // A row of a player's column, 24 high, at y in a column (WoW.column), or in the flow when y is left out: { key, value,
  // grade (the value's colour), bar: [fill, text, grade] or bars: several beside each other, tip: tooltip lines (or tips:
  // one for each bar), id, selected }
  function row(r, i, y) {
    const L = LAYOUT, bars = r.bars || (r.bar ? [r.bar] : []), gap = bars.length > 2 ? L.gap3 : L.gap2;
    const w = Math.floor((L.valueW + gap) / bars.length - gap), tipOf = t => t ? ` data-tip='${esc(JSON.stringify(t))}'` : "";
    const right = bars.length ? bars.map((b, k) =>
      `<div class="wow-rowbar" style="left:${U(L.valueX + k * (w + gap))};top:${U(L.barTop)};width:${U(w)}"${tipOf(r.tips && r.tips[k])}>${bar(b[0], b[1], b[2])}</div>`).join("")
      : line(r.value, L.valueX, L.textTop, L.valueW, 10, "LEFT", r.grade || "white");
    return `<div class="wow-row${r.selected ? " selected" : ""}${y == null ? "" : " at"}"${r.id ? ` id="${esc(r.id)}"` : ""}` +
      ` style="${y == null ? "" : `top:${U(y)};`}height:${U(L.row)}"${tipOf(r.tip)}>` +
      line(r.key, L.keyX, L.keyTop, L.keyW, 12, "LEFT", "gold") + right + `</div>`;
  }
  // A category's row: its arrow, its white name, the gold rule on its foot
  function categoryHead(name, y) {
    const L = LAYOUT;
    return `<div class="wow-cathead${y == null ? "" : " at"}"${y == null ? "" : ` style="top:${U(y)}"`}>` +
      `<svg class="wow-cat-arrow" style="left:${U(L.arrowX)}" viewBox="0 0 9 9" aria-hidden="true"><path d="M0 2h9L4.5 7z" fill="currentColor"/></svg>` +
      line(name, L.keyX, L.catText, L.keyW, 12, "LEFT", "white") + `</div>`;
  }
  // The header plate of a list in the game's statistics look (the changelog window): a 24 high frame, its white label centred
  function plate(name) {
    return `<div class="wow-plate"><i></i>` + line(name, 22, 6, 232, 12, "CENTER", "white") + `</div>`;
  }
  // Categories laid out as the Details tab does: groups [[name, rows]] give { html, layout, height }; layout lists every
  // piece with its place ({ category, y, h } or { row, y, h }) for WoW.guides. y is where the column starts below the
  // header (0 for a column with none)
  function column(groups) {
    const L = LAYOUT, layout = [];
    let y = 0;
    groups.forEach(([name, rows], gi) => {
      y += gi ? L.above : L.aboveFirst;
      layout.push({ category: name, y, h: L.category }); y += L.category + L.below;
      rows.forEach(r => { layout.push({ row: r, y, h: L.row }); y += L.row; });
    });
    const html = `<div class="wow-col" style="height:${U(y)}">` +
      layout.map(e => e.row ? row(e.row, 0, e.y) : categoryHead(e.category, e.y)).join("") + `</div>`;
    return { html, layout, height: y };
  }
  // A category (its name and its rows), laid out by the game's rules
  const category = (name, rows) => column([[name, rows]]).html;
  // The designer's guides over a column (put the result inside the column's parent, at the column's place): the game's
  // frame boxes (dashed), text boxes (dotted) and the baselines its letters stand on; shown while an ancestor has
  // the class wow-guides
  function guides(layout, x0, y0) {
    const L = LAYOUT, ox = x0 || 0, oy = y0 || 0, i = (cls, x, y, w, h) => `<i class="${cls}" style="left:${U(ox + x)};top:${U(oy + y)};width:${U(w)};height:${U(h)}"></i>`;
    const text = (x, y, w, size) => i("tb", x, y, w, size) + i("bl", x, y + size / 2 + LETTERS[size] + LETTERS.cap[size], w, 0);
    return `<div class="wow-gd">` + layout.map(e => !e.row
      ? i("fr", 0, e.y, L.width, e.h) + text(L.keyX, e.y + L.catText, L.keyW, 12)
      : i("fr", 0, e.y, L.width, e.h) + text(L.keyX, e.y + L.keyTop, L.keyW, 12) +
        (e.row.bar || e.row.bars ? i("tb", L.valueX, e.y + L.barTop, L.valueW, L.bar) +
          i("bl", L.valueX, e.y + L.barTop + L.bar / 2 + LETTERS[10] + LETTERS.cap[10], L.valueW, 0) : text(L.valueX, e.y + L.textTop, L.valueW, 10))
    ).join("") + `<i class="lab" style="left:${U(ox + L.keyX)};top:${U(oy - 9)}">Labels ${L.keyW}</i>` +
      `<i class="lab" style="left:${U(ox + L.valueX)};top:${U(oy - 9)}">Column ${L.valueW}</i></div>`;
  }

  // A column's header (Header.lua), every line centred on the column: { name, level, cls, classFile, zone, phrase: [text,
  // grade], xp: [fill, rested stretch], tip: the one hover's lines }
  function head(h) {
    const L = LAYOUT, at = (text, y, size, c) => `<div class="wow-headline s${size}" style="top:${U(y)}"><span class="${c || ""}">${text}</span></div>`;
    const xp = h.xp || [0, 0];
    return `<div class="wow-head"${h.tip ? ` data-tip='${esc(JSON.stringify(h.tip))}'` : ""}>` + at(esc(h.name), L.name, 12, "gold") +
      at(`<span class="gold">Level ${esc(h.level)}</span> ${cls(h.cls, h.classFile)}`, L.level, 10) + at(esc(h.zone), L.zone, 10) +
      (h.phrase ? at(esc(h.phrase[0]), L.phrase, 10, h.phrase[1]) : "") +
      `<div class="wow-xp${xp[1] ? " rested" : ""}" style="top:${U(L.xp + 1)}"><i class="stretch" style="width:${xp[1] * 100}%"></i><i class="fill" style="width:${xp[0] * 100}%"></i></div></div>`;
  }

  // A window: { title, width (units; one player's column alone when left out), head, groups: [[name, rows]], tabs: [{ on }], body (extra HTML), close }
  function panel(p) {
    const tabs = p.tabs ? `<div class="wow-tabs">${p.tabs.map((t, i) => `<button class="wow-tab${t.on ? " on" : ""}" data-tab="${i}" aria-label="${esc(t.label || "Player " + (i + 1))}"></button>`).join("")}</div>` : "";
    return `<div class="wow wow-window" style="width:calc(var(--u) * ${p.width || LAYOUT.width + 24})">` +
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
