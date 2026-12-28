// The crate on the start page: the app's own packing (CratePacking.swift) with made-up apps. Click to take one out.
(() => {
  // [name, megabytes, ripeness, sticker color]
  const APPS = [
    ["Tonstudio", 4620, "ripening", "#c2375f"], ["Filmschnitt", 3900, "windfall", "#3b4a8f"], ["Pixelmeister", 1840, "fresh", "#8a2fc4"],
    ["Schachgroßmeister", 1500, "windfall", "#2b2b33"], ["Vokabeltrainer", 1120, "windfall", "#4a35c9"], ["Tabellenkönig", 980, "fresh", "#1d7a45"],
    ["Keks & Co.", 760, "ripening", "#9c5a1e"], ["Kartenhaus", 402, "windfall", "#2d8f43"], ["Kaffeeklatsch", 312, "fresh", "#a8641f"],
    ["Notizblock", 214, "fresh", "#8f7a14"], ["Wetterfrosch", 96, "fresh", "#2f6fb5"], ["Dackelplaner", 58, "ripening", "#b0561f"],
  ];
  const RIPENESS = { fresh: "frisch", ripening: "reift nach", windfall: "Fallobst" };
  const MIN_RADIUS = 22; // 44 px targets
  const GAP = 2;

  const crate = document.getElementById("crate");
  const inside = document.getElementById("inside");
  const facts = document.getElementById("facts");
  const refill = document.getElementById("refill");
  const taken = new Set();

  const size = (mb) => mb >= 1000
    ? `${(mb / 1000).toLocaleString("de-AT", { maximumFractionDigits: 1 })} GB` : `${mb} MB`;

  // Same order every time, mixed so that it looks poured in.
  const order = [3, 0, 7, 2, 5, 1, 9, 4, 6, 10, 8, 11];

  function pile(scale, width, height) {
    const spots = [];
    for (const index of order) {
      if (taken.has(index)) continue;
      const r = Math.max(MIN_RADIUS, scale * Math.sqrt(APPS[index][1]));
      let best = { x: r, y: -Infinity };
      for (let x = r; x <= Math.max(r, width - r); x += 2) {
        let y = height - r;
        for (const s of spots) {
          const reach = s.r + r + GAP, dx = Math.abs(s.x - x);
          if (dx < reach) y = Math.min(y, s.y - Math.sqrt(reach * reach - dx * dx));
        }
        if (y > best.y + 0.01) best = { x, y };
      }
      spots.push({ index, r, ...best });
    }
    return spots;
  }

  const fits = (spots) => spots.every((s) => s.y - s.r >= 14);

  // The scale is set by the full crate, so apples keep their size while others are taken out.
  function scaleFor(width, height) {
    const kept = [...taken];
    taken.clear();
    let low = 0, high = (height * 0.4) / Math.sqrt(APPS[0][1]);
    if (!fits(pile(high, width, height))) {
      for (let i = 0; i < 9; i++) {
        const middle = (low + high) / 2;
        if (fits(pile(middle, width, height))) low = middle; else high = middle;
      }
      high = low;
    }
    kept.forEach((index) => taken.add(index));
    return high;
  }

  const buttons = APPS.map(([name, mb, ripeness, color], index) => {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "fruit";
    button.title = `${name}, ${size(mb)}`;
    button.setAttribute("aria-label", `${name}, ${size(mb)}, ${RIPENESS[ripeness]}: herausnehmen`);
    const fallen = ripeness === "windfall";
    const tilt = ((index * 37) % 21) - 10 + (fallen ? 90 : 0);
    // Shapes from FreshnessApple.swift, on a 100 unit square.
    button.innerHTML = `<svg viewBox="0 0 100 100" aria-hidden="true">
      <g transform="rotate(${tilt} 50 50) translate(-4 -8) scale(1.08)">
        <path d="M50 34Q50 14 42 6" fill="none" stroke="var(--wood-dark)" stroke-width="5.5" stroke-linecap="round"/>
        ${fallen ? "" : '<path d="M52 24Q60 0 86 2Q82 24 52 24Z" fill="var(--leaf)"/>'}
        <path class="body" d="M50 32C66 20 98 26 96 56C94 86 70 100 50 100C30 100 6 86 4 56C2 26 34 20 50 32Z" fill="var(--${ripeness})"/>
      </g>
      <g transform="rotate(${((index * 53) % 25) - 12} 50 ${fallen ? 50 : 59})">
        <rect x="26" y="${fallen ? 26 : 35}" width="48" height="48" rx="11" fill="${color}"/>
        <text x="50" y="${fallen ? 62 : 71}" text-anchor="middle" fill="#fff" font-size="34" class="sign">${name[0]}</text>
      </g></svg>`;
    button.addEventListener("click", () => {
      taken.add(index);
      layout();
      // Keep the keyboard focus inside the crate.
      const next = buttons.find((other, i) => !taken.has(i) && i > index) || buttons.find((_, i) => !taken.has(i)) || refill;
      if (document.activeElement === button) next.focus({ preventScroll: true });
    });
    inside.append(button);
    return button;
  });

  function layout() {
    const width = inside.clientWidth, height = inside.clientHeight;
    const spots = pile(scaleFor(width, height), width, height);
    const shift = (width - Math.max(0, ...spots.map((s) => s.x + s.r))) / 2;
    for (const s of spots) {
      const button = buttons[s.index];
      button.classList.remove("out");
      button.disabled = false;
      button.style.width = button.style.height = `${s.r * 2}px`;
      button.style.transform = `translate(${s.x - s.r + shift}px, ${s.y - s.r}px)`;
    }
    let freed = 0;
    for (const index of taken) {
      freed += APPS[index][1];
      const button = buttons[index];
      if (button.classList.contains("out")) continue;
      button.classList.add("out");
      button.style.transform += " translateY(-60px) scale(0.8)";
    }
    const left = APPS.length - taken.size;
    const total = APPS.reduce((sum, app) => sum + app[1], 0);
    facts.textContent = taken.size ? `${size(freed)} werden frei` : `${left} Apps · ${size(total)}`;
    refill.hidden = taken.size === 0;
    buttons.forEach((button, index) => { button.tabIndex = taken.has(index) ? -1 : 0; button.ariaHidden = taken.has(index) ? "true" : null; });
  }

  refill.addEventListener("click", () => {
    taken.clear();
    layout();
    buttons[0].focus({ preventScroll: true });
  });

  crate.hidden = false;
  layout();
  // Apples only roll when one is taken out, not while the window changes size.
  let width = inside.clientWidth;
  new ResizeObserver(() => {
    if (inside.clientWidth === width) return;
    width = inside.clientWidth;
    inside.classList.add("still");
    layout();
    inside.offsetWidth; // apply the new places before animations are back on
    inside.classList.remove("still");
  }).observe(inside);
})();
