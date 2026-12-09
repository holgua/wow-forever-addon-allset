// AllSet mock-up kit: builders for the game's pieces (docs/mockup-kit/README.md). Each returns an HTML string; WoW.bind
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

  // A row: { key, value, grade (the value's colour), bar: [fill, text, grade], tip: tooltip lines, id, selected }
  function row(r, i) {
    const right = r.bar ? bar(r.bar[0], r.bar[1], r.bar[2]) : `<span class="v ${r.grade || ""}">${esc(r.value)}</span>`;
    const tip = r.tip ? ` data-tip='${esc(JSON.stringify(r.tip))}'` : "";
    return `<div class="wow-row${i % 2 ? " alt" : ""}${r.selected ? " selected" : ""}"${r.id ? ` id="${esc(r.id)}"` : ""}${tip}><span class="k">${esc(r.key)}</span>${right}</div>`;
  }
  // A category: its header plate and rows, every other row on a stripe
  const category = (name, rows) => `<div class="wow-plate">${esc(name)}</div>${rows.map(row).join("")}`;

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
      (p.head ? head(p.head) : "") + (p.groups || []).map(g => category(g[0], g[1])).join("") + (p.body || "") + tabs + `</div>`;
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

  window.WoW = { esc, CLASS, QUALITY, cls, bar, setBar, row, category, head, panel, tooltipHTML, unit, slot, bind };
})();
