'use strict';
// Spindle's scene, drawn with HTML and CSS. The Windows app shows it behind the desktop icons
// and forwards clicks to it; in a plain browser, demo.js fills it with sample data.

const SERIF = '"New York","Iowan Old Style",Georgia,Cambria,"Times New Roman",serif';
const SANS = '"Segoe UI Variable Text","Segoe UI",-apple-system,system-ui,sans-serif';
const MONO = '"Cascadia Mono",Consolas,"SF Mono",Menlo,monospace';
const host = window.chrome && window.chrome.webview ? window.chrome.webview : null;

// ---------- State ----------

const S = {
  settings: Object.assign({}, DEFAULT_SETTINGS),
  track: null,          // { title, artist, album, duration, position, playing, art, canSeek }
  volume: 50,
  lyrics: null,         // [{ t, text }]
  history: [],          // [{ id, title, artist, art }] newest first
  wall: [],             // [{ id, kind, ref, title, artist, image, label, x, y, tilt }]
};
let positionAt = Date.now();         // when track.position was measured

const spin = { base: 0, since: null };
const scrub = { active: false, offset: 0, preview: 0 };
let armShown = 0;                     // tonearm angle on screen, eased toward its target
let refs = {};
let W = 0, H = 0;
let gesture = null;
let renderQueued = false;
let lastHits = '';

function post(msg) {
  if (host) host.postMessage(msg);
  else if (window.demoPost) window.demoPost(msg);
}

function applyState(next) {
  const before = S.track && S.track.title + '|' + S.track.artist;
  if ('settings' in next) S.settings = Object.assign({}, DEFAULT_SETTINGS, S.settings, next.settings);
  if ('track' in next) { S.track = next.track; positionAt = Date.now(); }
  if ('volume' in next && !(gesture && gesture.kind === 'volume')) S.volume = next.volume;
  if ('lyrics' in next) S.lyrics = next.lyrics;
  if ('history' in next) S.history = next.history;
  if ('wall' in next && !(gesture && gesture.kind === 'wall')) S.wall = next.wall;
  const after = S.track && S.track.title + '|' + S.track.artist;
  if (before !== after) scrub.offset = 0;
  setSpinning(!!(S.track && S.track.playing) && !scrub.active);
  queueRender();
}

function setSpinning(on) {
  const now = performance.now();
  if (on && spin.since === null) spin.since = now;
  else if (!on && spin.since !== null) {
    spin.base = (spin.base + (now - spin.since) / 1000 * 200) % 360;
    spin.since = null;
  }
}
const spinAngle = (now) => spin.since === null ? spin.base : spin.base + (now - spin.since) / 1000 * 200;

function currentPosition() {
  const t = S.track;
  if (!t) return 0;
  if (scrub.active) return scrub.preview;
  let p = t.position + (t.playing ? (Date.now() - positionAt) / 1000 : 0);
  return Math.min(Math.max(p, 0), t.duration || p);
}

// ---------- Small helpers ----------

const px = (v) => `${v}px`;
const clamp = (v, a, b) => Math.min(Math.max(v, a), b);

function el(tag, style, kids, attrs) {
  const e = document.createElement(tag);
  e.className = 'abs';
  if (style) for (const k in style) e.style[k] = typeof style[k] === 'number' && !NO_PX.has(k) ? px(style[k]) : style[k];
  if (attrs) for (const k in attrs) e.setAttribute(k, attrs[k]);
  if (kids) for (const k of kids) if (k) e.appendChild(k);
  return e;
}
const NO_PX = new Set(['opacity', 'zIndex', 'fontWeight', 'lineHeight', 'flexGrow']);

/// A box of size w×h centred on (x, y).
function at(x, y, w, h, style, kids, attrs) {
  return el('div', Object.assign({ left: x - w / 2, top: y - h / 2, width: w, height: h }, style), kids, attrs);
}

function svg(w, h, inner, style) {
  const e = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  e.setAttribute('width', w); e.setAttribute('height', h);
  e.setAttribute('viewBox', `0 0 ${w} ${h}`);
  e.setAttribute('class', 'abs');
  e.style.overflow = 'visible';
  if (style) for (const k in style) e.style[k] = typeof style[k] === 'number' && !NO_PX.has(k) ? px(style[k]) : style[k];
  e.innerHTML = inner;
  return e;
}
let gradSeq = 0;
const gid = (p) => `${p}${++gradSeq}`;

function text(str, style) {
  const e = el('div', Object.assign({ position: 'relative', whiteSpace: 'nowrap' }, style));
  e.textContent = str;
  return e;
}

function img(url, style) {
  const e = document.createElement('img');
  e.className = 'abs';
  e.src = url;
  e.draggable = false;
  Object.assign(e.style, { width: '100%', height: '100%', objectFit: 'cover', left: 0, top: 0 }, style || {});
  return e;
}

// Seeded random numbers, so textures look the same every time.
function rng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6D2B79F5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function hash(str, salt = 0) {
  let h = 2166136261 ^ salt;
  for (let i = 0; i < str.length; i++) { h ^= str.charCodeAt(i); h = Math.imul(h, 16777619); }
  // mix the bits so ids that differ in one letter still land far apart
  h ^= h >>> 16; h = Math.imul(h, 0x85ebca6b); h ^= h >>> 13; h = Math.imul(h, 0xc2b2ae35); h ^= h >>> 16;
  return (h >>> 0) / 4294967295;
}
const jitter = (id, range, salt = 0) => (hash(id, salt) * 2 - 1) * range;

// Textures drawn once into a canvas and reused as an image.
const textureCache = new Map();
function texture(key, w, h, draw) {
  const k = `${key}|${Math.round(w)}x${Math.round(h)}`;
  if (textureCache.has(k)) return textureCache.get(k);
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  const c = document.createElement('canvas');
  c.width = Math.max(1, Math.round(w * dpr)); c.height = Math.max(1, Math.round(h * dpr));
  const ctx = c.getContext('2d');
  ctx.scale(dpr, dpr);
  draw(ctx, w, h);
  const url = c.toDataURL();
  if (textureCache.size > 80) textureCache.clear();
  textureCache.set(k, url);
  return url;
}

const measureCtx = document.createElement('canvas').getContext('2d');
/// Font size that fits `str` into `width`, never below half of `size`.
function fitFont(str, size, width, font, spacing = 0) {
  measureCtx.font = `${font.replace('SIZE', size + 'px')}`;
  const wide = measureCtx.measureText(str).width + spacing * str.length;
  return wide <= width ? size : Math.max(size * 0.5, size * width / wide);
}

const rgbStr = (c, a = 1) => rgba(c[0], c[1], c[2], a);

// ---------- Rendering ----------

function queueRender() {
  if (renderQueued) return;
  renderQueued = true;
  requestAnimationFrame(() => { renderQueued = false; render(); });
}

function render() {
  const root = document.getElementById('scene');
  W = window.innerWidth; H = window.innerHeight;
  refs = {};
  root.textContent = '';
  if (S.settings.scene === 'topdown') topDownScene(root); else deskScene(root);
  animate(performance.now());
  sendHits();
}

// ----- The desk -----

function deskScene(root) {
  const st = S.settings;
  const w = W, h = H;
  const deskY = h * 0.56;
  const u = Math.min(w * 0.42 / 1.3, h * 0.48);
  const frontBottom = h * 0.82;
  const coverBase = Math.min(h * 0.3, w * 0.2);
  const pileSize = Math.min(h * 0.2, w * 0.13);
  const lamp = LAMPS[st.lamp] || LAMPS.orange;
  const lampX = st.lampX * w, lampBase = st.lampY * h;
  const depth = clamp((lampBase - h * 0.617) / (h * 0.35), -0.2, 1);
  const lampH = h * 0.44 * (1 + depth * 0.5) * st.lampScale;
  const pileZ = st.pileY * h < frontBottom - h * 0.05 ? 60 : 160;
  const lampZ = lampBase < frontBottom - h * 0.02 ? 50 : (lampBase < h * 0.87 ? 130 : 200);
  const theme = THEMES[st.background];

  // Room
  if (theme) {
    root.appendChild(wall(theme, deskY, { x: lampX, y: lampBase - lampH * 0.4 },
      0.45 + 0.55 * Math.min(st.lampScale, 1.3), st.lamp === 'orange'));
    root.appendChild(desk(themeWithDesk(theme, st.desk), deskY, { x: lampX, y: lampBase }));
  } else if (st.background === 'custom' && st.customImageUrl) {
    root.appendChild(backdrop(st.customImageUrl, true));
  } else if (st.background === 'wallpaper' && st.wallpaperUrl) {
    root.appendChild(backdrop(st.wallpaperUrl, false));
  }

  // Wall posters and covers
  root.appendChild(wallItems());

  // Lamp cord, leaving by the nearer side of the screen
  const side = lampX < w / 2 ? -1 : 1;
  const edge = side < 0 ? -10 : w + 10;
  const sx = lampX + side * lampH * lamp.cordOffset, sy = lampBase - lampH * 0.01;
  const cx = (lampX + edge) / 2 + side * w * 0.03, cy = lampBase + h * 0.03;
  root.appendChild(svg(w, h,
    `<path d="M${sx},${sy} Q${cx},${cy} ${edge},${deskY + h * 0.02}" fill="none" stroke="rgba(0,0,0,0.7)" stroke-width="${Math.max(2, h * 0.003)}"/>`,
    { left: 0, top: 0, zIndex: lampZ - 2 }));

  // Contact shadows
  root.appendChild(contactShadow(w * 0.5, frontBottom, u * 1.5, u * 0.16, 0));
  root.appendChild(contactShadow(lampX, lampBase + lampH * 0.01, lampH * 0.5, lampH * 0.08, lampZ - 1));

  // Album cover
  const footX = st.coverX * w, footY = st.coverY * h;
  const coverS = coverBase * clamp(1 + (footY - h * 0.76) / (h * 0.35) * 0.4, 0.8, 1.3);
  const coverZ = footY < frontBottom - h * 0.03 ? 40 : 140;
  const drop = h * 0.33;
  root.appendChild(coverDisplay(st.coverMode, coverS, footX, footY, drop, coverZ));
  const box = coverHitBox(st.coverMode, coverS, drop);
  root.appendChild(at(footX + box.x, footY + box.y, box.w, box.h, { zIndex: coverZ }, null, { 'data-hit': 'cover' }));

  // Turntable: top tilted away from us, front face below it
  const tt = el('div', { left: w * 0.5 - u * 0.65, top: frontBottom - u * 1.15, width: u * 1.3, height: u * 1.15, zIndex: 100 });
  const top = turntable(u, false);
  top.style.transformOrigin = '50% 100%';
  top.style.transform = `perspective(${u * 1.72}px) rotateX(54deg)`;
  tt.appendChild(top);
  tt.appendChild(plinthFront(u));
  root.appendChild(tt);
  refs.recordGeometry = () => tiltedRecord(u, w * 0.5, frontBottom - u * 0.15);

  // Lamp
  const lampBox = el('div', {
    left: lampX - lampH * 0.3, top: lampBase - lampH, width: lampH * 0.6, height: lampH, zIndex: lampZ,
    display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'flex-end',
  });
  lampBox.appendChild(lampView(st.lamp, lampH * lamp.heightFactor));
  root.appendChild(lampBox);
  root.appendChild(at(lampX, lampBase - lampH * lamp.heightFactor / 2,
    lampH * (st.lamp === 'orange' ? 0.78 : 0.55), lampH * lamp.heightFactor,
    { zIndex: lampZ }, null, { 'data-hit': 'lamp' }));

  // History pile
  if (S.history.length) root.appendChild(contactShadow(st.pileX * w, st.pileY * h + h * 0.03, pileSize * 1.5, pileSize * 0.25, pileZ - 1));
  root.appendChild(historyPile(pileSize, st.pileX * w, st.pileY * h, pileZ));

  // Now playing, quietly on the wall
  const ink = st.background === 'daylight' ? [0.16, 0.11, 0.08] : [1, 1, 1];
  root.appendChild(nowPlayingText(u * 0.75, w * 0.5, h * 0.17, ink, 0));
}

function wall(theme, deskY, lamp, glowSize, orangeTint) {
  const w = W, h = H;
  const layers = [
    `linear-gradient(90deg, rgba(0,0,0,${theme.corner}) 0, transparent ${w * 0.45}px)`,
  ];
  layers.push(`radial-gradient(circle ${w * 0.55 * glowSize}px at ${lamp.x}px ${lamp.y}px, ${theme.glow} 0%, ${theme.glowEdge} 50%, transparent 100%)`);
  layers.push(`linear-gradient(180deg, ${theme.wallTop} 0, ${theme.wallBottom} ${deskY}px)`);
  const e = el('div', { left: 0, top: 0, width: w, height: h, background: layers.join(',') });
  if (orangeTint) {
    e.appendChild(el('div', {
      left: 0, top: 0, width: w, height: h, mixBlendMode: 'plus-lighter',
      background: `radial-gradient(circle ${w * 0.32 * glowSize}px at ${lamp.x}px ${lamp.y}px, ${rgba(0.98, 0.47, 0.06, 0.55)} 0%, ${rgba(0.98, 0.47, 0.06, 0.18)} 50%, transparent 100%)`,
    }));
    // keep the dark corner on top of the tint
    e.appendChild(el('div', { left: 0, top: 0, width: w, height: h, background: `linear-gradient(90deg, rgba(0,0,0,${theme.corner * 0.5}) 0, transparent ${w * 0.45}px)` }));
  }
  return e;
}

function desk(theme, deskY, lamp) {
  const w = W, deskH = H - deskY;
  const grain = texture(`desk${theme.deskGrain}`, w, deskH, (ctx, cw, ch) => {
    const r = rng(42);
    for (let i = 0; i < 90; i++) {
      const t = i / 90;
      const y = ch * t * t + r() * 4;
      ctx.beginPath();
      ctx.moveTo(0, y);
      ctx.bezierCurveTo(cw * 0.3, y - r() * 8, cw * 0.7, y + r() * 8, cw, y + r() * 6 - 3);
      ctx.strokeStyle = `rgba(0,0,0,${(0.05 + r() * 0.08) * theme.deskGrain})`;
      ctx.lineWidth = 0.5 + t * 2.5 * r();
      ctx.stroke();
    }
  });
  const lx = lamp.x - 0.07 * w, ly = lamp.y - deskY;
  return el('div', {
    left: 0, top: deskY, width: w, height: deskH,
    background: [
      `linear-gradient(180deg, rgba(255,191,128,0.25) 0, rgba(255,191,128,0.25) 1.5px, transparent 1.5px)`,
      `radial-gradient(ellipse ${w * 0.55}px ${deskH * 0.55}px at ${lx}px ${ly}px, ${theme.deskLight}, transparent)`,
      `url(${grain}) 0 0 / ${w}px ${deskH}px`,
      `linear-gradient(180deg, ${theme.deskTop}, ${theme.deskMid}, ${theme.deskBottom})`,
    ].join(','),
  });
}

function backdrop(url, dim) {
  const e = el('div', { left: 0, top: 0, width: W, height: H, overflow: 'hidden' }, [img(url)]);
  if (dim) {
    e.appendChild(el('div', { left: 0, top: 0, width: W, height: H, background: `radial-gradient(circle 1400px at 50% 50%, transparent, rgba(0,0,0,0.45))` }));
    e.appendChild(el('div', { left: 0, top: 0, width: W, height: H, background: 'rgba(0,0,0,0.15)' }));
  }
  return e;
}

function contactShadow(x, y, w, h, z) {
  return at(x, y, w, h, { zIndex: z }, [
    el('div', { left: 0, top: 0, width: w, height: h, borderRadius: '50%', background: 'rgba(0,0,0,0.45)', filter: `blur(${h * 0.3}px)` }),
    el('div', { left: 0, top: 0, width: w, height: h, borderRadius: '50%', background: 'radial-gradient(closest-side, rgba(0,0,0,0.65), transparent)' }),
  ]);
}

// ----- The top-down scene -----

function topDownScene(root) {
  const st = S.settings, w = W, h = H;
  const u = Math.min(w / 1.6, h) * 0.55;
  const theme = THEMES[st.background];
  if (theme) {
    root.appendChild(el('div', {
      left: 0, top: 0, width: w, height: h,
      background: [
        `radial-gradient(circle ${h * 0.6}px at 50% 50%, ${rgba(1, 0.75, 0.45, 0.10)}, transparent)`,
        `radial-gradient(circle ${Math.max(w, h) * 0.7}px at ${w * 0.82}px ${h * 0.18}px, ${theme.glowEdge}, transparent)`,
        `linear-gradient(180deg, ${theme.wallTop}, ${theme.deskBottom})`,
      ].join(','),
    }));
  } else if (st.background === 'custom' && st.customImageUrl) root.appendChild(backdrop(st.customImageUrl, true));
  else if (st.background === 'wallpaper' && st.wallpaperUrl) root.appendChild(backdrop(st.wallpaperUrl, false));

  const textH = u * 0.5;
  const total = u + u * 0.12 + textH;
  const top = h * 0.5 - total / 2;
  const tt = turntable(u, true);
  tt.style.left = px(w / 2 - u * 0.65);
  tt.style.top = px(top);
  tt.style.zIndex = 1;
  root.appendChild(tt);
  const rc = { x: w / 2 - u * 0.65 + 0.546 * u, y: top + 0.5 * u };
  refs.recordGeometry = () => ({ cx: rc.x, cy: rc.y, r: 0.42 * u, squash: 1 });
  const ink = st.background === 'daylight' ? [0.16, 0.11, 0.08] : [1, 1, 1];
  root.appendChild(nowPlayingText(u, w / 2, top + u * 1.12, ink, 2));
}

// ----- Turntable -----

/// Where a point on the tilted deck appears on screen. Same maths as the CSS transform:
/// perspective(1.72u) rotateX(54°) about the deck's bottom edge.
function tiltedPoint(u, ox, oy, x, y) {
  const d = u * 1.72, th = 54 * Math.PI / 180;
  const rx = x - u * 0.65, ry = y - u;
  const y2 = ry * Math.cos(th), z2 = ry * Math.sin(th);
  const s = d / (d - z2);
  return { x: ox + rx * s, y: oy + y2 * s };
}

function tiltedRecord(u, ox, oy) {
  const R = 0.42 * u, cx = 0.546 * u, cy = 0.5 * u;
  const c = tiltedPoint(u, ox, oy, cx, cy);
  const l = tiltedPoint(u, ox, oy, cx - R, cy), r = tiltedPoint(u, ox, oy, cx + R, cy);
  const t = tiltedPoint(u, ox, oy, cx, cy - R), b = tiltedPoint(u, ox, oy, cx, cy + R);
  const rh = (r.x - l.x) / 2, rv = (b.y - t.y) / 2;
  return { cx: c.x, cy: (t.y + b.y) / 2, r: rh, squash: rv / rh };
}

function turntable(u, castsShadow) {
  const look = DECKS[S.settings.deck] || DECKS.walnut;
  const hasTrack = !!S.track;
  const playing = !!(S.track && S.track.playing);
  const R = 0.42 * u;
  const rc = { x: 0.546 * u, y: 0.5 * u };
  const pivot = { x: 1.1 * u, y: 0.17 * u };
  const box = el('div', { left: 0, top: 0, width: 1.3 * u, height: u });

  // Plinth
  const grainC = look.grain;
  const grain = texture(`plinth${S.settings.deck}`, 1.3 * u, u, (ctx, cw, ch) => {
    const r = rng(7);
    for (let i = 0; i < 70; i++) {
      const y = r() * ch, amp = r() * ch * 0.01;
      ctx.beginPath();
      ctx.moveTo(0, y);
      ctx.bezierCurveTo(cw * 0.33, y - amp * 2, cw * 0.66, y + amp * 3, cw, y + amp);
      ctx.strokeStyle = rgbStr(grainC, (0.04 + r() * 0.06) * look.grainStrength);
      ctx.lineWidth = 0.5 + r() * 1.5;
      ctx.stroke();
    }
  });
  const b = u * 0.012;
  box.appendChild(el('div', {
    left: 0, top: 0, width: 1.3 * u, height: u, borderRadius: u * 0.035,
    background: [
      'linear-gradient(135deg, rgba(255,255,255,0.10), transparent 35%, transparent 70%, rgba(255,255,255,0.05))',
      `url(${grain}) 0 0 / 100% 100%`,
      `linear-gradient(135deg, ${look.top[0]}, ${look.top[1]})`,
    ].join(','),
    boxShadow: [
      `inset 0 ${b}px 0 rgba(255,255,255,0.3)`, `inset 0 -${b}px 0 rgba(0,0,0,0.35)`,
      `inset ${b * 0.6}px 0 0 rgba(255,255,255,0.08)`, `inset -${b * 0.6}px 0 0 rgba(0,0,0,0.12)`,
      castsShadow ? `0 ${u * 0.05}px ${u * 0.14}px rgba(0,0,0,0.65)` : null,
    ].filter(Boolean).join(','),
  }, null, { 'data-hit': 'block' }));

  // Platter side, platter, record edge
  box.appendChild(at(rc.x, rc.y + u * 0.045, R * 2.1, R * 2.1, {
    borderRadius: '50%', background: `linear-gradient(180deg, ${gray(0.35)}, ${gray(0.12)})`,
    boxShadow: `0 ${u * 0.03}px ${u * 0.05}px rgba(0,0,0,0.6)`,
  }));
  box.appendChild(at(rc.x, rc.y, R * 2.1, R * 2.1, {
    borderRadius: '50%',
    background: `conic-gradient(from 90deg, ${gray(0.55)}, ${gray(0.3)}, ${gray(0.6)}, ${gray(0.28)}, ${gray(0.55)})`,
    boxShadow: `0 ${u * 0.01}px ${u * 0.04}px rgba(0,0,0,0.5)`,
  }));
  box.appendChild(at(rc.x, rc.y + u * 0.012, R * 2, R * 2, { borderRadius: '50%', background: gray(0.02) }));

  // Record (spins; drag it to scrub)
  const holder = at(rc.x, rc.y, R * 2, R * 2, {}, null, hasTrack ? { 'data-hit': 'record' } : null);
  const rec = record(R * 2, S.track && S.track.art);
  holder.appendChild(rec);
  box.appendChild(holder);
  refs.record = rec;

  // Fixed light on the vinyl
  box.appendChild(at(rc.x, rc.y, R * 1.6, R * 1.6, {
    borderRadius: '50%', mixBlendMode: 'screen',
    background: 'conic-gradient(from 60deg, transparent, rgba(255,255,255,0.10), transparent, transparent, rgba(255,255,255,0.07), transparent, transparent)',
    WebkitMaskImage: 'radial-gradient(closest-side, transparent 62%, #000 63%, #000 100%)',
    maskImage: 'radial-gradient(closest-side, transparent 62%, #000 63%, #000 100%)',
  }));

  // Play / pause knob and its light
  const kd = u * 0.095;
  box.appendChild(knob(0.1 * u, 0.89 * u, kd, u, playing));
  if (hasTrack) box.appendChild(at(0.1 * u, 0.89 * u, kd * 1.3, kd * 1.3, { borderRadius: '50%' }, null, { 'data-hit': 'playPause' }));
  box.appendChild(at(0.18 * u, 0.9 * u, u * 0.018, u * 0.018, {
    borderRadius: '50%', background: playing ? rgba(1, 0.62, 0.25) : gray(0.25),
    boxShadow: playing ? `0 0 ${u * 0.03}px rgba(255,165,0,0.9)` : 'none',
  }));

  // Volume
  box.appendChild(volumeKnob(1.13 * u, 0.665 * u, u * 0.1, u));
  if (hasTrack) box.appendChild(at(1.13 * u, 0.665 * u, u * 0.16, u * 0.16, { borderRadius: '50%' }, null, { 'data-hit': 'volume' }));

  // Previous / next
  const gap = u * 0.035, kw = u * 0.1;
  const prevX = 1.13 * u - (kw + gap) / 2, nextX = 1.13 * u + (kw + gap) / 2;
  box.appendChild(deckKey(prevX, 0.86 * u, u, 'prev'));
  box.appendChild(deckKey(nextX, 0.86 * u, u, 'next'));
  if (hasTrack) {
    box.appendChild(at(prevX, 0.86 * u, u * 0.12, u * 0.09, {}, null, { 'data-hit': 'prev' }));
    box.appendChild(at(nextX, 0.86 * u, u * 0.12, u * 0.09, {}, null, { 'data-hit': 'next' }));
  }

  // Tonearm base and arm
  box.appendChild(at(pivot.x, pivot.y + u * 0.04, u * 0.13, u * 0.13, {
    borderRadius: '50%', background: gray(0.18), boxShadow: `0 ${u * 0.02}px ${u * 0.04}px rgba(0,0,0,0.6)`,
  }));
  box.appendChild(at(pivot.x, pivot.y, u * 0.13, u * 0.13, {
    borderRadius: '50%', background: `radial-gradient(circle ${u * 0.08}px at 0 0, ${gray(0.75)}, ${gray(0.3)})`,
    boxShadow: `0 ${u * 0.006}px ${u * 0.02}px rgba(0,0,0,0.5)`,
  }));
  const arm = tonearm(u, pivot);
  box.appendChild(arm);
  refs.arm = arm;
  refs.armTarget = () => playing ? 38.7 + progress() * 14 : 0;
  return box;
}

function progress() {
  const t = S.track;
  if (!t || !(t.duration > 0)) return 0;
  return clamp(currentPosition() / t.duration, 0, 1);
}

function record(d, art) {
  const r = el('div', { left: 0, top: 0, width: d, height: d, borderRadius: '50%', background: gray(0.05) });
  const grooves = texture('grooves', d, d, (ctx, cw) => {
    const c = cw / 2, rMax = cw / 2 * 0.97;
    let rr = cw / 2 * 0.37, i = 0;
    ctx.lineWidth = 0.6;
    while (rr < rMax) {
      ctx.beginPath(); ctx.arc(c, c, rr, 0, Math.PI * 2);
      ctx.strokeStyle = `rgba(255,255,255,${i % 6 === 0 ? 0.07 : 0.03})`;
      ctx.stroke();
      rr += cw * 0.004; i++;
    }
    ctx.lineWidth = 2; ctx.strokeStyle = '#000';
    for (const f of [0.52, 0.66, 0.8]) { ctx.beginPath(); ctx.arc(c, c, cw / 2 * f, 0, Math.PI * 2); ctx.stroke(); }
  });
  r.appendChild(el('div', { left: 0, top: 0, width: d, height: d, background: `url(${grooves}) 0 0 / 100% 100%` }));
  const ld = d * 0.35;
  const label = at(d / 2, d / 2, ld, ld, { borderRadius: '50%', overflow: 'hidden', background: rgba(0.78, 0.36, 0.18) });
  if (art) label.appendChild(img(art));
  else {
    label.appendChild(at(ld / 2, ld * 0.28, ld, ld * 0.2, {
      display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: SERIF, fontWeight: 700,
      fontSize: ld * 0.12, letterSpacing: '2px', color: 'rgba(0,0,0,0.7)',
    }, [text('SPINDLE')]));
    label.appendChild(at(ld / 2, ld * 0.74, ld, ld * 0.2, {
      display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: SERIF,
      fontSize: ld * 0.09, color: 'rgba(0,0,0,0.6)',
    }, [text('33⅓')]));
  }
  r.appendChild(label);
  r.appendChild(at(d / 2, d / 2, d * 0.022, d * 0.022, {
    borderRadius: '50%', background: `radial-gradient(circle ${d * 0.02}px at 0 0, ${gray(0.9)}, ${gray(0.4)})`,
  }));
  return r;
}

function knob(x, y, d, u, playing) {
  const icon = playing
    ? `<rect x="${d * 0.37}" y="${d * 0.35}" width="${d * 0.09}" height="${d * 0.3}" rx="${d * 0.02}" fill="${gray(0.18)}"/>
       <rect x="${d * 0.54}" y="${d * 0.35}" width="${d * 0.09}" height="${d * 0.3}" rx="${d * 0.02}" fill="${gray(0.18)}"/>`
    : `<path d="M${d * 0.41},${d * 0.34} L${d * 0.67},${d * 0.5} L${d * 0.41},${d * 0.66} Z" fill="${gray(0.18)}"/>`;
  return at(x, y, d, d, {}, [
    el('div', { left: 0, top: u * 0.016, width: d, height: d, borderRadius: '50%', background: gray(0.12), boxShadow: `0 ${u * 0.018}px ${u * 0.028}px rgba(0,0,0,0.6)` }),
    el('div', { left: 0, top: 0, width: d, height: d, borderRadius: '50%', background: `conic-gradient(from 90deg, ${gray(0.75)}, ${gray(0.4)}, ${gray(0.8)}, ${gray(0.35)}, ${gray(0.75)})` }),
    el('div', { left: d * 0.1, top: d * 0.1, width: d * 0.8, height: d * 0.8, borderRadius: '50%', background: `radial-gradient(circle ${d}px at 0 0, ${gray(0.85)}, ${gray(0.55)})` }),
    svg(d, d, icon, { left: 0, top: 0 }),
  ]);
}

function volumeKnob(x, y, d, u) {
  const sweep = 270, vol = S.volume;
  const angle = -sweep / 2 + vol / 100 * sweep;
  const f = d * 1.6;
  const kids = [];
  for (let i = 0; i <= 10; i++) {
    const lit = i * 10 <= vol + 0.5;
    kids.push(at(f / 2, f / 2 - d * 0.7, d * 0.05, d * 0.13, {
      borderRadius: d, background: lit ? rgba(1, 0.66, 0.3) : gray(0.45, 0.6),
      transformOrigin: `50% ${d * 0.7 + d * 0.065}px`, transform: `rotate(${-sweep / 2 + i * sweep / 10}deg)`,
    }));
  }
  kids.push(at(f / 2, f / 2 + u * 0.018, d, d, { borderRadius: '50%', background: gray(0.1), boxShadow: `0 ${u * 0.02}px ${u * 0.03}px rgba(0,0,0,0.6)` }));
  kids.push(at(f / 2, f / 2, d, d, { borderRadius: '50%', background: `conic-gradient(from 90deg, ${gray(0.3)}, ${gray(0.12)}, ${gray(0.35)}, ${gray(0.1)}, ${gray(0.3)})` }));
  kids.push(at(f / 2, f / 2, d * 0.78, d * 0.78, { borderRadius: '50%', background: `radial-gradient(circle ${d}px at 0 0, ${gray(0.32)}, ${gray(0.14)})` }));
  kids.push(at(f / 2, f / 2 - d * 0.24, d * 0.07, d * 0.26, {
    borderRadius: d, background: gray(0.92), transformOrigin: `50% ${d * 0.24 + d * 0.13}px`, transform: `rotate(${angle}deg)`,
  }));
  return at(x, y, f, f, {}, kids);
}

function deckKey(x, y, u, which) {
  const w = u * 0.1, h = u * 0.07, r = u * 0.014, c = gray(0.2), s = u * 0.03;
  const mx = w / 2, my = h / 2;
  const icon = which === 'prev'
    ? `<rect x="${mx - s * 0.5}" y="${my - s * 0.38}" width="${s * 0.16}" height="${s * 0.76}" fill="${c}"/>
       <path d="M${mx + s * 0.45},${my - s * 0.38} L${mx - s * 0.3},${my} L${mx + s * 0.45},${my + s * 0.38} Z" fill="${c}"/>`
    : `<rect x="${mx + s * 0.34}" y="${my - s * 0.38}" width="${s * 0.16}" height="${s * 0.76}" fill="${c}"/>
       <path d="M${mx - s * 0.45},${my - s * 0.38} L${mx + s * 0.3},${my} L${mx - s * 0.45},${my + s * 0.38} Z" fill="${c}"/>`;
  return at(x, y, w, h, {}, [
    el('div', { left: 0, top: u * 0.014, width: w, height: h, borderRadius: r, background: gray(0.16), boxShadow: `0 ${u * 0.015}px ${u * 0.024}px rgba(0,0,0,0.55)` }),
    el('div', { left: 0, top: 0, width: w, height: h, borderRadius: r, background: `linear-gradient(180deg, ${gray(0.82)}, ${gray(0.55)})`, boxShadow: 'inset 0 0 0 0.8px rgba(255,255,255,0.5)' }),
    svg(w, h, icon, { left: 0, top: 0 }),
  ]);
}

function tonearm(u, pivot) {
  const length = 0.359 * u;
  const n = { x: pivot.x, y: pivot.y + length };
  const g = gid('arm');
  const s = svg(1.3 * u, u, `
    <defs><linearGradient id="${g}" x1="0" x2="1" y1="0" y2="0">
      <stop offset="0" stop-color="${gray(0.92)}"/><stop offset="1" stop-color="${gray(0.55)}"/></linearGradient>
      <filter id="${g}s" x="-50%" y="-50%" width="200%" height="200%"><feDropShadow dx="${0.025 * u}" dy="${0.045 * u}" stdDeviation="${0.012 * u}" flood-color="#000" flood-opacity="0.5"/></filter>
      <filter id="${g}h" x="-80%" y="-80%" width="260%" height="260%"><feDropShadow dx="${0.01 * u}" dy="${0.015 * u}" stdDeviation="${0.006 * u}" flood-color="#000" flood-opacity="0.5"/></filter>
    </defs>
    <path d="M${pivot.x},${pivot.y - 0.08 * u} L${pivot.x},${pivot.y} C${pivot.x + 0.03 * u},${pivot.y + 0.12 * u} ${n.x - 0.03 * u},${n.y - 0.16 * u} ${n.x},${n.y - 0.06 * u}"
      fill="none" stroke="url(#${g})" stroke-width="${0.014 * u}" stroke-linecap="round" filter="url(#${g}s)"/>
    <rect x="${pivot.x - 0.0225 * u}" y="${pivot.y - 0.1075 * u}" width="${0.045 * u}" height="${0.055 * u}" rx="${0.01 * u}" fill="${gray(0.25)}"/>
    <rect x="${n.x - 0.0175 * u}" y="${n.y - 0.0675 * u}" width="${0.035 * u}" height="${0.075 * u}" rx="${0.006 * u}" fill="${gray(0.12)}" filter="url(#${g}h)"/>
    <circle cx="${pivot.x}" cy="${pivot.y}" r="${0.015 * u}" fill="${gray(0.85)}"/>`, { left: 0, top: 0 });
  s.style.transformOrigin = `${pivot.x}px ${pivot.y}px`;
  return s;
}

function plinthFront(u) {
  const look = DECKS[S.settings.deck] || DECKS.walnut;
  const w = 1.3 * u, h = 0.15 * u;
  const foot = (x) => el('div', { left: x, top: h - u * 0.03 + u * 0.025, width: u * 0.09, height: u * 0.03, borderRadius: u * 0.008, background: gray(0.08) });
  return el('div', { left: 0, top: u, width: w, height: h }, [
    foot(u * 0.08), foot(w - u * 0.08 - u * 0.09),
    el('div', {
      left: 0, top: 0, width: w, height: h, borderRadius: `0 0 ${u * 0.025}px ${u * 0.025}px`,
      background: [
        `linear-gradient(180deg, ${rgba(1, 0.8, 0.55, 0.45)}, transparent ${u * 0.018}px)`,
        'linear-gradient(90deg, rgba(0,0,0,0.35), transparent 33%, transparent 67%, rgba(0,0,0,0.35))',
        `linear-gradient(180deg, ${look.front.join(',')})`,
      ].join(','),
    }, [
      el('div', { left: w - u * 0.1 - u * 0.12, top: h / 2 - u * 0.0065, width: u * 0.12, height: u * 0.013, borderRadius: u, background: look.badge, opacity: 0.85 }),
    ], { 'data-hit': 'block' }),
  ]);
}

// ----- Album cover beside the turntable -----

function coverHitBox(mode, s, drop) {
  switch (mode) {
    case 'standing': return { x: 0, y: -s / 2, w: s, h: s * 1.05 };
    case 'flat': return { x: 0, y: -s * 0.17, w: s * 1.2, h: s * 0.5 };
    case 'stand': return { x: 0, y: -s * 0.62, w: s, h: s * 1.25 };
    default: return { x: 0, y: -drop, w: s * 1.1, h: s * 1.1 };
  }
}

function coverDisplay(mode, s, footX, footY, drop, z) {
  const fw = s * 1.8, fh = H * 0.7;
  const box = el('div', { left: footX - fw / 2, top: footY - drop - fh / 2, width: fw, height: fh, zIndex: z });
  const cx = fw / 2, cy = fh / 2;
  const art = S.track && S.track.art;
  const deskShadow = (w, h, o, dy = 0) =>
    at(cx, cy + drop + dy, w, h, { borderRadius: '50%', background: `rgba(0,0,0,${o})`, filter: `blur(${h * 0.35}px)` });
  const persp = (p) => s / p;

  if (mode === 'standing') {
    box.appendChild(deskShadow(s * 1.15, s * 0.16, 0.4, -s * 0.02));
    box.appendChild(deskShadow(s * 0.9, s * 0.05, 0.6));
    const outer = at(cx, cy + drop - s / 2, s, s, { transformOrigin: '50% 100%', transform: `perspective(${persp(0.55)}px) rotateX(8deg)` });
    const inner = sleeve(s, art);
    inner.style.transform = `perspective(${persp(0.55)}px) rotateY(22deg)`;
    outer.appendChild(inner);
    box.appendChild(outer);
  } else if (mode === 'flat') {
    box.appendChild(deskShadow(s * 1.35, s * 0.42, 0.35, -s * 0.12));
    const outer = at(cx, cy + drop - s * 0.17, s, s, { transform: `perspective(${persp(0.45)}px) rotateX(68deg)` });
    const inner = sleeve(s, art);
    inner.style.transform = 'rotate(-12deg)';
    outer.appendChild(inner);
    box.appendChild(outer);
  } else if (mode === 'stand') {
    const wood = `linear-gradient(90deg, ${rgba(0.5, 0.33, 0.19)}, ${rgba(0.33, 0.2, 0.11)})`;
    const ledgeY = cy + drop - s * 0.11;
    box.appendChild(deskShadow(s * 1.1, s * 0.14, 0.45));
    box.appendChild(at(cx + s * 0.02, cy + drop - s * 0.65, s * 0.045, s * 1.3, { borderRadius: s * 0.01, background: wood, boxShadow: `0 0 ${s * 0.02}px rgba(0,0,0,0.3)` }));
    for (const side of [-1, 1]) {
      box.appendChild(at(cx + side * s * 0.33, cy + drop - s * 0.06, s * 0.035, s * 0.14, { borderRadius: s * 0.008, background: wood, transform: `rotate(${side * 10}deg)` }));
    }
    const outer = at(cx, ledgeY - s / 2, s, s, { transformOrigin: '50% 100%', transform: `perspective(${persp(0.55)}px) rotateX(6deg)` });
    const inner = sleeve(s, art);
    inner.style.transform = `perspective(${persp(0.55)}px) rotateY(18deg)`;
    outer.appendChild(inner);
    box.appendChild(outer);
    box.appendChild(at(cx - s * 0.02, ledgeY, s * 0.95, s * 0.05, {
      borderRadius: s * 0.012, background: `linear-gradient(180deg, ${rgba(0.6, 0.42, 0.25)}, ${rgba(0.32, 0.2, 0.11)})`,
      boxShadow: `0 ${s * 0.01}px ${s * 0.03}px rgba(0,0,0,0.4)`,
    }));
  } else {
    // Floating, bobbing gently (moved every frame in animate())
    const shadow = at(cx + s * 0.08, cy + drop, s * 0.95, s * 0.14, { borderRadius: '50%', background: 'rgba(0,0,0,0.42)' });
    box.appendChild(shadow);
    const wrap = at(cx, cy, s, s, {});
    wrap.appendChild(sleeve(s, art));
    box.appendChild(wrap);
    refs.float = { wrap, shadow, s, persp: persp(0.55) };
  }
  return box;
}

function sleeve(s, art) {
  const depth = s * 0.03, corner = s * 0.012;
  const e = el('div', { left: 0, top: 0, width: s, height: s, filter: `drop-shadow(${-s * 0.03}px ${s * 0.05}px ${s * 0.06}px rgba(0,0,0,0.45))` });
  // Record sliding out of the right side
  const d = s * 0.94;
  const disc = at(s / 2 + s * 0.3, s / 2, d, d, { borderRadius: '50%', background: gray(0.06), boxShadow: `0 0 ${s * 0.06}px rgba(0,0,0,0.5)` });
  for (let i = 0; i < 14; i++) {
    const r = d * (0.4 + i * 0.04);
    disc.appendChild(at(d / 2, d / 2, r, r, { borderRadius: '50%', border: `0.6px solid rgba(255,255,255,${i % 4 === 0 ? 0.08 : 0.035})` }));
  }
  disc.appendChild(at(d / 2, d / 2, d, d, { borderRadius: '50%', background: 'conic-gradient(from 90deg, transparent, rgba(255,255,255,0.12), transparent, rgba(255,255,255,0.08), transparent)' }));
  disc.appendChild(at(d / 2, d / 2, d * 0.32, d * 0.32, { borderRadius: '50%', background: rgba(0.8, 0.4, 0.2) }));
  disc.appendChild(at(d / 2, d / 2, d * 0.025, d * 0.025, { borderRadius: '50%', background: gray(0.1) }));
  e.appendChild(disc);
  // Thick cardboard edge behind the face
  for (let i = 0; i < 8; i++) {
    e.appendChild(el('div', {
      left: -depth * (8 - i) / 8, top: depth * (8 - i) / 16, width: s, height: s, borderRadius: corner,
      background: rgba(0.16 - i * 0.01, 0.12 - i * 0.008, 0.09),
    }));
  }
  // Front face
  const face = el('div', { left: 0, top: 0, width: s, height: s, borderRadius: corner, overflow: 'hidden' });
  face.appendChild(art ? img(art) : houseSleeve(s));
  face.appendChild(el('div', { left: 0, top: 0, width: s, height: s, background: 'linear-gradient(135deg, rgba(255,255,255,0.22), transparent 33%, transparent 67%, rgba(0,0,0,0.25))' }));
  face.appendChild(el('div', { left: 0, top: 0, width: s, height: s, background: `linear-gradient(90deg, transparent, ${rgba(1, 0.6, 0.3, 0.2)})` }));
  face.appendChild(el('div', { left: 0, top: 0, width: s, height: s, borderRadius: corner, boxShadow: 'inset 1px 1px 0 rgba(255,255,255,0.35), inset -1px -1px 0 rgba(255,255,255,0.05)' }));
  e.appendChild(face);
  return e;
}

function houseSleeve(d) {
  const e = el('div', { left: 0, top: 0, width: d, height: d, background: `linear-gradient(180deg, ${rgba(0.12, 0.18, 0.2)}, ${rgba(0.05, 0.07, 0.08)})` });
  for (let i = 0; i < 6; i++) {
    const r = d * (0.25 + i * 0.09);
    e.appendChild(at(d / 2, d / 2, r, r, { borderRadius: '50%', border: `${d * 0.004}px solid ${rgba(0.85, 0.55, 0.3, 0.5 - i * 0.07)}` }));
  }
  e.appendChild(at(d / 2, d / 2 + d * 0.38, d, d * 0.1, {
    display: 'flex', alignItems: 'center', justifyContent: 'center', fontFamily: SERIF, fontWeight: 600,
    fontSize: d * 0.06, letterSpacing: px(d * 0.01), color: rgba(0.95, 0.85, 0.7, 0.85),
  }, [text('SPINDLE')]));
  return e;
}

// ----- History pile -----

function historyPile(size, x, y, z) {
  const box = at(x, y, size * 1.5, size * 0.9, { zIndex: z });
  const shown = S.history.slice(0, 7).reverse();   // bottom → top
  const thick = size * 0.035;
  const persp = size / 0.35;
  shown.forEach((e, i) => {
    const lift = -i * thick;
    const turn = jitter(e.id, 14);
    const slide = jitter(e.id, size * 0.06, 3);
    const place = (dy) => `translate(${slide}px, ${lift + dy}px) perspective(${persp}px) rotateX(64deg) rotate(${turn}deg)`;
    box.appendChild(at(size * 0.75, size * 0.45, size, size, {
      borderRadius: size * 0.01, background: rgba(0.12, 0.09, 0.07), transform: place(thick * 0.9),
      boxShadow: `0 ${size * 0.02}px ${size * 0.06}px rgba(0,0,0,0.5)`,
    }));
    const face = at(size * 0.75, size * 0.45, size, size, {
      borderRadius: size * 0.01, overflow: 'hidden', transform: place(0), background: rgba(0.2, 0.16, 0.13),
    }, null, { 'data-hit': 'pile', 'data-id': e.id, title: `${e.title} — ${e.artist}` });
    if (e.art) face.appendChild(img(e.art));
    else face.appendChild(el('div', {
      left: 0, top: 0, width: size, height: size, padding: size * 0.1, fontFamily: SERIF, fontStyle: 'italic',
      fontSize: size * 0.08, color: 'rgba(255,255,255,0.7)', display: 'flex', alignItems: 'center', justifyContent: 'center', textAlign: 'center',
    }, [text(e.title, { whiteSpace: 'normal' })]));
    face.appendChild(el('div', { left: 0, top: 0, width: size, height: size, background: 'linear-gradient(135deg, rgba(255,255,255,0.12), transparent 50%, rgba(0,0,0,0.2))' }));
    box.appendChild(face);
  });
  return box;
}

// ----- Wall -----

function wallItems() {
  const layer = el('div', { left: 0, top: 0, width: W, height: H });
  const unit = H * 0.128;
  for (const item of S.wall) {
    const isAlbum = item.kind === 'album';
    const bw = isAlbum ? unit * 1.3 : unit, bh = isAlbum ? unit * 1.3 : unit * 1.4;
    const view = isAlbum ? albumPrint(item, bw) : framedPoster(item, unit, bw, bh);
    const e = at(item.x * W, item.y * H, bw, bh, { transform: `rotate(${item.tilt || 0}deg)` }, [view],
      { 'data-hit': 'wall', 'data-id': item.id });
    layer.appendChild(e);
  }
  return layer;
}

function albumPrint(item, side) {
  const e = el('div', {
    left: 0, top: 0, width: side, height: side, overflow: 'hidden', background: gray(0.15),
    boxShadow: `0 ${side * 0.01}px ${side * 0.024}px rgba(0,0,0,0.45), ${side * 0.025}px ${side * 0.06}px ${side * 0.14}px rgba(0,0,0,0.4)`,
  });
  if (item.image) e.appendChild(img(item.image));
  else e.appendChild(placeholder(item.title, item.artist, side));
  e.appendChild(el('div', { left: 0, top: 0, width: side, height: side, background: 'linear-gradient(135deg, rgba(255,255,255,0.10), transparent 50%, rgba(0,0,0,0.08))' }));
  e.appendChild(el('div', { left: 0, top: 0, width: side, height: 1, background: 'rgba(255,255,255,0.18)' }));
  return e;
}

function placeholder(title, artist, side) {
  return el('div', {
    left: 0, top: 0, width: side, height: side, padding: side * 0.06, display: 'flex', flexDirection: 'column',
    alignItems: 'center', justifyContent: 'center', textAlign: 'center', color: 'rgba(255,255,255,0.8)', gap: '4px',
  }, [
    text(title || '', { whiteSpace: 'normal', fontFamily: SERIF, fontWeight: 600, fontSize: px(side * 0.07) }),
    text(artist || '', { whiteSpace: 'normal', fontFamily: SANS, fontSize: px(side * 0.05), opacity: 0.7 }),
  ]);
}

function framedPoster(item, width, bw, bh) {
  const frame = width * 0.035;
  const e = el('div', {
    left: 0, top: 0, width: bw, height: bh, background: gray(0.06),
    boxShadow: `${width * 0.02}px ${width * 0.05}px ${width * 0.12}px rgba(0,0,0,0.5)`,
  });
  const iw = bw - frame * 2, ih = bh - frame * 2;
  const inner = el('div', { left: frame, top: frame, width: iw, height: ih, overflow: 'hidden', background: gray(0.2) });
  const poster = item.kind === 'artist' && POSTERS.find((p) => p.id === item.ref);
  if (poster) inner.appendChild(artistPoster(poster, iw, ih));
  else if (item.kind === 'image' && item.image) inner.appendChild(img(item.image));
  else inner.appendChild(el('div', {
    left: 0, top: 0, width: iw, height: ih, display: 'flex', alignItems: 'center', justifyContent: 'center',
    fontFamily: SANS, fontSize: width * 0.07, color: 'rgba(255,255,255,0.6)',
  }, [text(item.label || '')]));
  e.appendChild(inner);
  e.appendChild(el('div', { left: frame, top: frame, width: iw, height: ih, background: 'linear-gradient(135deg, rgba(255,255,255,0.14), transparent 33%, transparent 67%, rgba(255,255,255,0.05))' }));
  return e;
}

function artistPoster(a, w, h) {
  const [bg, fg, ink] = a.colors;
  const e = el('div', { left: 0, top: 0, width: w, height: h, background: rgbStr(bg) });
  const mw = w, mh = h * 0.72;
  const pattern = texture(`poster-${a.id}`, mw, mh, (ctx, cw, ch) => drawMotif(a.motif, ctx, cw, ch, fg));
  e.appendChild(el('div', { left: 0, top: h * 0.38 - mh / 2, width: mw, height: mh, background: `url(${pattern}) 0 0 / 100% 100%` }));
  const pad = w * 0.07;
  const nameSize = fitFont(a.name, w * (a.name.length > 11 ? 0.1 : 0.13), w - pad * 2, `900 SIZE ${SANS}`, w * 0.006);
  const lineText = a.line.toUpperCase();
  const lineSize = fitFont(lineText, w * 0.045, w - pad * 2, `500 SIZE ${MONO}`, w * 0.004);
  e.appendChild(el('div', {
    left: pad, top: 0, width: w - pad * 2, height: h - h * 0.06, display: 'flex', flexDirection: 'column',
    justifyContent: 'flex-end', alignItems: 'center', gap: px(h * 0.012), color: rgbStr(ink),
  }, [
    text(a.name, { fontFamily: SANS, fontWeight: 900, fontSize: px(nameSize), letterSpacing: px(w * 0.006), lineHeight: 1.1 }),
    el('div', { position: 'relative', width: w * 0.3, height: Math.max(1, h * 0.004), background: rgbStr(ink, 0.6) }),
    text(lineText, { fontFamily: MONO, fontWeight: 500, fontSize: px(lineSize), letterSpacing: px(w * 0.004), opacity: 0.8, lineHeight: 1.2 }),
  ]));
  return e;
}

function drawMotif(motif, ctx, w, h, color) {
  const c = { x: w / 2, y: h / 2 };
  const col = (a) => rgbStr(color, a);
  if (motif === 'rings') {
    for (let i = 0; i < 9; i++) {
      const r = w * (0.08 + i * 0.05);
      ctx.beginPath(); ctx.arc(c.x, c.y, r, 0, Math.PI * 2);
      ctx.strokeStyle = col(1 - i * 0.1); ctx.lineWidth = w * 0.018; ctx.stroke();
    }
  } else if (motif === 'rays') {
    ctx.fillStyle = col(0.85);
    for (let i = 0; i < 24; i += 2) {
      const a0 = i / 24 * 2 * Math.PI, a1 = (i + 1) / 24 * 2 * Math.PI;
      ctx.beginPath();
      ctx.moveTo(c.x, h * 0.9);
      ctx.lineTo(c.x + Math.cos(a0) * w * 2, h * 0.9 + Math.sin(a0) * w * 2);
      ctx.lineTo(c.x + Math.cos(a1) * w * 2, h * 0.9 + Math.sin(a1) * w * 2);
      ctx.fill();
    }
    ctx.fillStyle = col(1);
    ctx.beginPath(); ctx.arc(c.x, h * 0.9, w * 0.2, 0, Math.PI * 2); ctx.fill();
  } else if (motif === 'waves') {
    for (let i = 0; i < 10; i++) {
      const y0 = h * (0.1 + i * 0.09);
      ctx.beginPath(); ctx.moveTo(0, y0);
      for (let x = 0; x <= w; x += 2) ctx.lineTo(x, y0 + Math.sin(x / w * 2 * Math.PI * 1.5 + i * 0.6) * h * 0.03);
      ctx.strokeStyle = col(0.9 - i * 0.06); ctx.lineWidth = w * 0.02; ctx.stroke();
    }
  } else if (motif === 'stripes') {
    for (let i = 0; i < 6; i++) {
      ctx.fillStyle = col(1 - i * 0.13);
      ctx.fillRect(0, h * (0.15 + i * 0.11), w, h * 0.06);
    }
  } else if (motif === 'dots') {
    const n = 7;
    ctx.fillStyle = col(1);
    for (let row = 0; row < n; row++) for (let colI = 0; colI < n; colI++) {
      const x = w * (colI + 0.5) / n, y = h * (row + 0.5) / n;
      const d = Math.hypot(x - c.x, y - c.y) / (w * 0.6);
      const r = w * 0.045 * Math.max(0.2, 1 - d);
      ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill();
    }
  } else if (motif === 'grid') {
    const horizon = h * 0.35;
    ctx.strokeStyle = col(0.8); ctx.lineWidth = 1;
    for (let i = 0; i <= 10; i++) {
      const x = w * i / 10;
      ctx.beginPath(); ctx.moveTo(c.x, horizon); ctx.lineTo((x - c.x) * 3 + c.x, h); ctx.stroke();
    }
    for (let j = 1; j <= 8; j++) {
      const y = horizon + (h - horizon) * Math.pow(j / 8, 2);
      ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(w, y); ctx.stroke();
    }
    const r = w * 0.18;
    ctx.fillStyle = col(0.9);
    ctx.beginPath(); ctx.arc(c.x, horizon - r * 0.2, r, 0, Math.PI * 2); ctx.fill();
  }
}

// ----- Lamps -----

function lampView(style, h) {
  if (style === 'mushroom') return domeLamp(h);
  if (style === 'globe') return globeLamp(h);
  if (style === 'classic') return glassLamp(h);
  return orangeLamp(h);
}

/// A stacked column of parts, bottom-aligned like a SwiftUI VStack.
function column(parts, h, gapAt) {
  const col = el('div', { position: 'relative', height: h, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'flex-end' });
  parts.forEach((p, i) => {
    p.style.position = 'relative';
    p.style.flexShrink = '0';
    if (gapAt && i > 0) p.style.marginTop = px(gapAt);
    col.appendChild(p);
  });
  return col;
}

function domeLamp(h) {
  const ww = rgbStr(WARM_WHITE), warm = (a) => rgbStr(WARM, a);
  const shadeW = h * 0.6, shadeH = h * 0.27;
  const matte = `linear-gradient(90deg, ${gray(0.06)}, ${gray(0.22)}, ${gray(0.05)})`;
  const shade = el('div', { width: shadeW, height: shadeH, zIndex: 1, filter: `drop-shadow(0 ${h * 0.05}px ${h * 0.12}px ${warm(0.55)})` }, [
    el('div', { left: 0, top: 0, width: shadeW, height: shadeH, overflow: 'hidden' }, [
      el('div', {
        left: 0, top: 0, width: shadeW, height: shadeH * 2, borderRadius: '50%',
        background: `radial-gradient(circle ${shadeW * 0.5}px at 75% 70%, ${warm(0.35)}, transparent), linear-gradient(135deg, ${rgba(0.96, 0.94, 0.9)}, ${rgba(0.84, 0.8, 0.74)})`,
      }),
    ]),
    el('div', { left: shadeW * 0.01, top: shadeH - shadeH * 0.16 + shadeH * 0.08, width: shadeW * 0.98, height: shadeH * 0.16, borderRadius: '50%', background: `linear-gradient(180deg, ${ww}, ${warm(0.8)})` }),
  ]);
  const stem = el('div', { width: shadeW * 1.1, height: h * 0.55 }, [
    at(shadeW * 0.55, h * 0.275 + h * 0.12, shadeW * 1.1, h * 0.32, {
      borderRadius: '50%', filter: `blur(${h * 0.02}px)`,
      background: `radial-gradient(circle ${shadeW * 0.55}px at 50% 0, ${rgbStr(WARM_WHITE, 0.9)}, ${warm(0.35)}, transparent)`,
    }),
    at(shadeW * 0.55, h * 0.275, h * 0.022, h * 0.55, { borderRadius: h, background: matte }),
  ]);
  const base = el('div', { width: h * 0.34, height: h * 0.055 }, [
    el('div', { left: 0, top: 0, width: h * 0.34, height: h * 0.055, borderRadius: h, background: matte }),
    el('div', { left: h * 0.01, top: 0, width: h * 0.32, height: h * 0.03, borderRadius: '50%', background: `linear-gradient(180deg, ${warm(0.55)}, ${gray(0.12)})` }),
  ]);
  return column([shade, stem, base], h);
}

function globeLamp(h) {
  const warm = (a) => rgbStr(WARM, a);
  const d = h * 0.56;
  const ball = el('div', {
    width: d, height: d, borderRadius: '50%', zIndex: 1,
    background: [
      `radial-gradient(circle ${d * 0.2}px at 35% 28%, rgba(255,255,255,0.55), transparent)`,
      `radial-gradient(circle ${d * 0.6}px at 45% 42%, #fff 0%, ${rgbStr(WARM_WHITE)} 33%, ${warm(1)} 67%, ${rgba(0.85, 0.5, 0.25)} 100%)`,
    ].join(','),
    boxShadow: `0 0 ${h * 0.28}px ${warm(0.9)}, inset 0 ${d * 0.02}px 0 rgba(255,255,255,0.4), inset 0 -${d * 0.02}px 0 ${rgba(0.7, 0.4, 0.2, 0.5)}`,
  });
  const base = el('div', { width: d * 0.42, height: h * 0.14 }, [
    el('div', { left: 0, top: 0, width: d * 0.42, height: h * 0.14, borderRadius: `0 0 ${h * 0.01}px ${h * 0.01}px`, background: `linear-gradient(90deg, ${gray(0.08)}, ${gray(0.24)}, ${gray(0.06)})` }),
    el('div', { left: 0, top: -h * 0.012, width: d * 0.42, height: h * 0.025, borderRadius: '50%', background: `linear-gradient(180deg, ${warm(0.8)}, ${gray(0.15)})` }),
  ]);
  return column([ball, base], h, -d * 0.06);
}

function glassLamp(h) {
  const shadeW = h * 0.56, shadeH = h * 0.64;
  const brass = `linear-gradient(90deg, ${rgba(0.45, 0.33, 0.16)}, ${rgba(0.92, 0.75, 0.45)}, ${rgba(0.40, 0.28, 0.13)})`;
  const radius = `${shadeW / 2}px ${shadeW / 2}px ${shadeW * 0.06}px ${shadeW * 0.06}px`;
  let ribs = '';
  for (let i = 0; i <= 16; i++) {
    const x = shadeW * i / 16, edge = Math.abs(x / shadeW - 0.5) * 2;
    ribs += `<line x1="${x}" y1="0" x2="${x}" y2="${shadeH}" stroke="rgba(255,255,255,${0.28 * (1 - edge)})" stroke-width="${shadeW * 0.012}"/>`;
    ribs += `<line x1="${x + shadeW * 0.02}" y1="0" x2="${x + shadeW * 0.02}" y2="${shadeH}" stroke="${rgba(0.6, 0.3, 0.1, 0.18)}" stroke-width="${shadeW * 0.01}"/>`;
  }
  const shade = el('div', {
    width: shadeW, height: shadeH, borderRadius: radius, overflow: 'hidden', zIndex: 1,
    background: `radial-gradient(circle ${shadeW * 0.75}px at 50% 55%, ${rgba(1, 0.95, 0.82)}, ${rgba(1, 0.74, 0.42)}, ${rgba(0.78, 0.42, 0.18)})`,
    boxShadow: `0 0 ${h * 0.24}px ${rgba(1, 0.6, 0.25, 0.9)}, inset 0 0 0 1px rgba(255,255,255,0.25)`,
  }, [
    svg(shadeW, shadeH, ribs, { left: 0, top: 0 }),
    at(shadeW / 2, shadeH / 2 + shadeH * 0.02, shadeW * 0.3, shadeH * 0.5, {
      borderRadius: shadeW, filter: `blur(${h * 0.01}px)`,
      background: `radial-gradient(circle ${shadeW * 0.22}px at 50% 50%, #fff, ${rgba(1, 0.9, 0.65)}, transparent)`,
    }),
  ]);
  const rim = el('div', { width: shadeW * 0.62, height: h * 0.025, borderRadius: h, background: brass });
  const neck = el('div', { width: shadeW * 0.1, height: h * 0.13, background: brass });
  const base = el('div', { width: shadeW * 0.72, height: h * 0.2, borderRadius: `${h * 0.1}px ${h * 0.1}px ${h * 0.012}px ${h * 0.012}px`, background: brass }, [
    at(shadeW * 0.36, h * 0.02 + h * 0.003, shadeW * 0.25, h * 0.006, { borderRadius: h, background: 'rgba(255,255,255,0.35)' }),
  ]);
  return column([shade, rim, neck, base], h);
}

function orangeLamp(h) {
  const shadeW = h * 1.3, shadeH = h * 0.47, stemW = h * 0.34, stemH = h * 0.36, baseH = h * 0.11;
  const g = gid('o');
  const shapeD = (w, hh) => `M${0.03 * w},${0.82 * hh} C${-0.02 * w},${0.2 * hh} ${0.22 * w},0 ${0.5 * w},0 ` +
    `C${0.78 * w},0 ${1.02 * w},${0.2 * hh} ${0.97 * w},${0.82 * hh} ` +
    `C${0.94 * w},${hh} ${0.8 * w},${hh} ${0.5 * w},${hh} C${0.2 * w},${hh} ${0.06 * w},${hh} ${0.03 * w},${0.82 * hh} Z`;
  const shade = svg(shadeW, shadeH, `
    <defs>
      <linearGradient id="${g}f" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${ORANGE.light}"/><stop offset="0.5" stop-color="${ORANGE.mid}"/><stop offset="1" stop-color="${ORANGE.deep}"/></linearGradient>
      <radialGradient id="${g}g" cx="${shadeW * 0.5}" cy="${shadeH * 0.65}" r="${shadeW * 0.45}" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="${rgba(1, 0.85, 0.45, 0.75)}"/><stop offset="1" stop-color="${rgba(1, 0.85, 0.45, 0)}"/></radialGradient>
      <linearGradient id="${g}d" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${rgba(0.78, 0.3, 0.02, 0.9)}"/><stop offset="1" stop-color="${ORANGE.mid}"/></linearGradient>
      <radialGradient id="${g}h"><stop offset="0" stop-color="rgba(255,255,255,0.75)"/><stop offset="1" stop-color="rgba(255,255,255,0)"/></radialGradient>
      <linearGradient id="${g}s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="rgba(255,255,255,0.45)"/><stop offset="0.5" stop-color="rgba(255,255,255,0)"/></linearGradient>
      <linearGradient id="${g}u" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${ORANGE.deep}"/><stop offset="1" stop-color="${rgba(0.5, 0.17, 0.02)}"/></linearGradient>
    </defs>
    <path d="${shapeD(shadeW, shadeH)}" fill="url(#${g}f)"/>
    <path d="${shapeD(shadeW, shadeH)}" fill="url(#${g}g)"/>
    <ellipse cx="${shadeW / 2}" cy="${shadeH / 2 - shadeH * 0.41}" rx="${shadeW * 0.18}" ry="${shadeH * 0.065}" fill="url(#${g}d)"/>
    <ellipse cx="${shadeW / 2 + shadeW * 0.34}" cy="${shadeH / 2 - shadeH * 0.08}" rx="${shadeW * 0.06}" ry="${shadeH * 0.1}" fill="url(#${g}h)"/>
    <path d="${shapeD(shadeW, shadeH)}" fill="none" stroke="url(#${g}s)" stroke-width="${h * 0.008}"/>
    <rect x="${shadeW * 0.05}" y="${shadeH / 2 + shadeH * 0.45 - shadeH * 0.05}" width="${shadeW * 0.9}" height="${shadeH * 0.1}" rx="${shadeH * 0.05}" fill="url(#${g}u)"/>`,
    { position: 'relative', zIndex: 1, filter: `drop-shadow(0 0 ${h * 0.12}px ${rgba(0.98, 0.47, 0.06, 0.8)})` });
  const trumpet = (w, hh) => {
    const t = w * 0.2, m = w / 2;
    return `M${m - t},0 L${m + t},0 C${m + t},${hh * 0.6} ${w - w * 0.1},${hh} ${w},${hh} L0,${hh} C${w * 0.1},${hh} ${m - t},${hh * 0.6} ${m - t},0 Z`;
  };
  const stem = svg(stemW, stemH, `
    <defs>
      <linearGradient id="${g}t" x1="0" x2="1" y1="0" y2="0"><stop offset="0" stop-color="${ORANGE.deep}"/><stop offset="0.25" stop-color="${ORANGE.mid}"/><stop offset="0.5" stop-color="${ORANGE.light}"/><stop offset="0.75" stop-color="${ORANGE.mid}"/><stop offset="1" stop-color="${ORANGE.deep}"/></linearGradient>
      <linearGradient id="${g}k" x1="0.55" x2="0.75" y1="0" y2="0"><stop offset="0" stop-color="rgba(255,255,255,0)"/><stop offset="0.5" stop-color="rgba(255,255,255,0.4)"/><stop offset="1" stop-color="rgba(255,255,255,0)"/></linearGradient>
      <filter id="${g}b"><feGaussianBlur stdDeviation="${h * 0.012}"/></filter>
    </defs>
    <path d="${trumpet(stemW, stemH)}" fill="url(#${g}t)"/>
    <path d="${trumpet(stemW, stemH)}" fill="url(#${g}k)"/>
    <ellipse cx="${stemW / 2}" cy="${h * 0.025}" rx="${h * 0.1}" ry="${h * 0.025}" fill="${rgba(1, 0.8, 0.4, 0.6)}" filter="url(#${g}b)"/>`,
    { position: 'relative' });
  const glossH = `linear-gradient(90deg, ${ORANGE.deep}, ${ORANGE.mid}, ${ORANGE.light}, ${ORANGE.mid}, ${ORANGE.deep})`;
  const foot = el('div', { width: h * 0.52, height: baseH, top: -h * 0.02 }, [
    el('div', { left: 0, top: 0, width: h * 0.52, height: baseH, borderRadius: h, background: glossH }),
    el('div', { left: h * 0.03, top: baseH * 0.08, width: h * 0.46, height: baseH * 0.5, borderRadius: h, background: `linear-gradient(180deg, ${ORANGE.light}, ${rgba(0.98, 0.47, 0.06, 0)})` }),
  ]);
  return column([shade, stem, foot], h);
}

// ----- Words -----

function nowPlayingText(u, cx, top, ink, z) {
  const c = (a) => rgbStr(ink, a);
  const glow = ink[0] > 0.5 ? 'rgba(0,0,0,0.5)' : 'rgba(255,255,255,0.35)';
  const wrap = el('div', {
    left: cx - u * 0.95, top, width: u * 1.9, zIndex: z, display: 'flex', flexDirection: 'column', alignItems: 'center',
    gap: px(u * 0.07), textShadow: `0 0 12px ${glow}`, textAlign: 'center',
  });
  const cap = el('div', { position: 'relative', width: u * 1.6, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: px(u * 0.025) });
  const t = S.track;
  const clip = { overflow: 'hidden', textOverflow: 'ellipsis', maxWidth: '100%' };
  if (t) {
    cap.appendChild(text(t.title, Object.assign({ fontFamily: SERIF, fontStyle: 'italic', fontSize: px(u * 0.075), color: c(0.92) }, clip)));
    cap.appendChild(text(`${t.artist} · ${t.album}`, Object.assign({ fontFamily: SANS, fontSize: px(u * 0.032), color: c(0.55) }, clip)));
    const now = text('', { fontFamily: SANS, fontVariantNumeric: 'tabular-nums' });
    const end = text(clock(t.duration), { fontFamily: SANS, fontVariantNumeric: 'tabular-nums' });
    const fill = el('div', { left: 0, top: 0, height: 2, width: 0, borderRadius: 2, background: c(0.7) });
    const bar = el('div', { position: 'relative', width: u * 0.6, height: 2, borderRadius: 2, background: c(0.15) }, [fill]);
    cap.appendChild(el('div', {
      position: 'relative', display: 'flex', alignItems: 'center', gap: px(u * 0.02), marginTop: px(u * 0.01),
      fontSize: px(u * 0.025), color: c(0.45),
    }, [now, bar, end]));
    refs.caption = { now, fill, w: u * 0.6, dur: t.duration };
  } else {
    cap.appendChild(text('Put a record on.', { fontFamily: SERIF, fontStyle: 'italic', fontSize: px(u * 0.06), color: c(0.6) }));
    cap.appendChild(text('Play something in Spotify, Apple Music or your browser', { fontFamily: SANS, fontSize: px(u * 0.028), color: c(0.35) }));
  }
  wrap.appendChild(cap);
  if (S.settings.showLyrics && t && S.lyrics && S.lyrics.length) {
    const cur = text('', { whiteSpace: 'normal', fontFamily: SERIF, fontSize: px(u * 0.06), color: c(0.95), lineHeight: 1.2, maxHeight: px(u * 0.15), overflow: 'hidden' });
    cur.style.setProperty('--rise', px(u * 0.02));
    const nxt = text('', Object.assign({ fontFamily: SERIF, fontSize: px(u * 0.034), color: c(0.4) }, clip));
    wrap.appendChild(el('div', {
      position: 'relative', width: u * 1.9, height: u * 0.24, display: 'flex', flexDirection: 'column',
      alignItems: 'center', gap: px(u * 0.02), textShadow: `0 0 16px ${ink[0] > 0.5 ? 'rgba(0,0,0,0.55)' : 'rgba(255,255,255,0.35)'}`,
    }, [cur, nxt]));
    refs.lyrics = { cur, nxt, index: -2 };
  }
  return wrap;
}

function clock(s) {
  s = Math.max(0, Math.floor(s || 0));
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
}

// ---------- Animation ----------

let lastFrame = performance.now();
function animate(now) {
  const dt = Math.min((now - lastFrame) / 1000, 0.1);
  lastFrame = now;
  if (refs.record) refs.record.style.transform = `rotate(${spinAngle(now) + scrub.offset}deg)`;
  if (refs.arm) {
    const target = refs.armTarget();
    const k = scrub.active ? 12 : 2.4;
    armShown += (target - armShown) * (1 - Math.exp(-k * dt));
    refs.arm.style.transform = `rotate(${armShown}deg)`;
  }
  if (refs.float) {
    const f = refs.float, t = Date.now() / 1000;
    const bob = Math.sin(t * 2 * Math.PI / 6), sway = Math.sin(t * 2 * Math.PI / 9);
    f.wrap.style.transform = `translateY(${-bob * f.s * 0.05}px) rotate(${-2 + sway}deg) perspective(${f.persp}px) rotateX(6deg) perspective(${f.persp}px) rotateY(${22 + sway * 3}deg)`;
    const sw = f.s * (0.95 + bob * 0.06);
    f.shadow.style.width = px(sw);
    f.shadow.style.marginLeft = px((f.s * 0.95 - sw) / 2);
    f.shadow.style.background = `rgba(0,0,0,${0.42 - bob * 0.08})`;
    f.shadow.style.filter = `blur(${f.s * (0.07 + bob * 0.015)}px)`;
  }
  const pos = currentPosition();
  if (refs.caption) {
    const c = refs.caption;
    const label = clock(pos);
    if (c.now.textContent !== label) c.now.textContent = label;
    c.fill.style.width = px(c.dur > 0 ? c.w * clamp(pos / c.dur, 0, 1) : 0);
  }
  if (refs.lyrics && S.lyrics) {
    const L = refs.lyrics, lines = S.lyrics;
    let i = -1;
    for (let k = 0; k < lines.length; k++) if (lines[k].t <= pos + 0.15) i = k; else break;
    if (i !== L.index) {
      L.index = i;
      const cur = i >= 0 ? (lines[i].text || '♪') : '';
      const nxt = lines[i + 1] ? lines[i + 1].text : '';
      L.cur.textContent = cur; L.nxt.textContent = nxt;
      for (const e of [L.cur, L.nxt]) { e.classList.remove('lyric-in'); void e.offsetWidth; e.classList.add('lyric-in'); }
    }
  }
}

function loop(now) {
  animate(now);
  requestAnimationFrame(loop);
}

// ---------- Clicks and drags ----------

/// Every place that takes clicks, so the Windows app knows where to catch the mouse
/// (everywhere else, clicks fall through to the desktop icons).
function sendHits() {
  const regions = [];
  for (const e of document.querySelectorAll('#scene [data-hit]')) {
    if (e.dataset.hit === 'block') continue;
    const r = e.getBoundingClientRect();
    if (r.width < 1 || r.height < 1) continue;
    regions.push({ x: Math.round(r.left), y: Math.round(r.top), w: Math.round(r.width), h: Math.round(r.height), round: e.dataset.hit === 'record' || e.dataset.hit === 'volume' || e.dataset.hit === 'playPause' });
  }
  // width and height let the host match CSS pixels to its own units
  const key = JSON.stringify([regions, innerWidth, innerHeight]);
  if (key === lastHits) return;
  lastHits = key;
  post({ type: 'hits', regions, width: innerWidth, height: innerHeight });
}

function targetAt(x, y) {
  for (const e of document.elementsFromPoint(x, y)) {
    const h = e.closest && e.closest('[data-hit]');
    if (!h) continue;
    const kind = h.dataset.hit;
    if (kind === 'block') return null;
    if (kind === 'record') {
      const g = refs.recordGeometry && refs.recordGeometry();
      if (!g) return null;
      const dx = (x - g.cx) / g.r, dy = (y - g.cy) / (g.r * g.squash);
      if (dx * dx + dy * dy > 1) return null;   // in the corner of the square, not on the record
    }
    return { kind, id: h.dataset.id };
  }
  return null;
}

function pointer(phase, x, y, button, alt) {
  if (phase === 'down') {
    const t = targetAt(x, y);
    gesture = null;
    if (!t) return;
    if (button === 2) {
      post(t.kind === 'wall' ? { type: 'wallMenu', id: t.id } : { type: 'menu' });
      return;
    }
    gesture = { kind: t.kind, id: t.id, x0: x, y0: y, moved: false, alt };
    startGesture(gesture, x, y);
  } else if (phase === 'move' && gesture) {
    if (Math.hypot(x - gesture.x0, y - gesture.y0) > (gesture.kind === 'pile' ? 6 : 2)) gesture.moved = true;
    moveGesture(gesture, x, y);
  } else if (phase === 'up' && gesture) {
    const g = gesture;
    gesture = null;
    endGesture(g, x, y);
  }
}

function recordAngle(x, y, g) {
  return Math.atan2((y - g.cy) / g.squash, x - g.cx) * 180 / Math.PI;
}

function startGesture(g, x, y) {
  const st = S.settings;
  if (g.kind === 'record') {
    g.geo = refs.recordGeometry();
    g.start = currentPosition();
    scrub.active = true;
    scrub.preview = g.start;
    g.last = recordAngle(x, y, g.geo);
    g.turned = 0;
    setSpinning(false);
  } else if (g.kind === 'volume') g.start = S.volume;
  else if (g.kind === 'lamp') g.start = { x: st.lampX, y: st.lampY, scale: st.lampScale };
  else if (g.kind === 'cover') g.start = { x: st.coverX, y: st.coverY };
  else if (g.kind === 'pile') g.start = { x: st.pileX, y: st.pileY };
  else if (g.kind === 'wall') {
    const i = S.wall.findIndex((w) => w.id === g.id);
    if (i >= 0) {
      const item = S.wall.splice(i, 1)[0];
      S.wall.push(item);                     // bring to the front
      g.start = { x: item.x, y: item.y };
      g.item = item;
    }
  }
}

let lastVolumeSent = 0;
function moveGesture(g, x, y) {
  const st = S.settings, dx = x - g.x0, dy = y - g.y0;
  const deskTop = 0.56;
  if (g.kind === 'record') {
    const a = recordAngle(x, y, g.geo);
    let d = a - g.last;
    if (d > 180) d -= 360; else if (d < -180) d += 360;
    g.last = a;
    g.turned += d;
    scrub.offset += d;
    const dur = S.track ? S.track.duration : 0;
    scrub.preview = clamp(g.start + g.turned / 360 * 30, 0, Math.max(dur - 1, 0));
    return;   // the animation loop shows it
  }
  if (g.kind === 'volume') {
    S.volume = clamp(g.start + (dx - dy) * 0.5, 0, 100);
    const now = performance.now();
    if (now - lastVolumeSent > 60) { lastVolumeSent = now; post({ type: 'command', name: 'volume', value: Math.round(S.volume) }); }
  } else if (g.kind === 'lamp') {
    if (g.alt) st.lampScale = clamp(g.start.scale * Math.pow(2, -dy / (H * 0.25)), 0.3, 1.6);
    else {
      st.lampX = clamp(g.start.x + dx / W, 0.04, 0.96);
      st.lampY = clamp(g.start.y + dy / H, deskTop + 0.03, 0.97);
    }
  } else if (g.kind === 'cover') {
    st.coverX = clamp(g.start.x + dx / W, 0.05, 0.95);
    st.coverY = clamp(g.start.y + dy / H, deskTop + 0.04, 0.95);
  } else if (g.kind === 'pile') {
    if (!g.moved) return;
    st.pileX = clamp(g.start.x + dx / W, 0.06, 0.94);
    st.pileY = clamp(g.start.y + dy / H, deskTop + 0.1, 0.93);
  } else if (g.kind === 'wall' && g.item) {
    g.item.x = clamp(g.start.x + dx / W, 0.03, 0.97);
    g.item.y = clamp(g.start.y + dy / H, 0.06, 0.94);
  } else return;
  queueRender();
}

function endGesture(g) {
  const st = S.settings;
  switch (g.kind) {
    case 'record':
      scrub.active = false;
      post({ type: 'command', name: 'seek', value: scrub.preview });
      if (S.track) { S.track.position = scrub.preview; positionAt = Date.now(); }
      setSpinning(!!(S.track && S.track.playing));
      break;
    case 'playPause': case 'prev': case 'next':
      if (!g.moved) post({ type: 'command', name: g.kind });
      break;
    case 'volume':
      post({ type: 'command', name: 'volume', value: Math.round(S.volume) });
      break;
    case 'lamp':
      post({ type: 'move', what: 'lamp', x: st.lampX, y: st.lampY, scale: st.lampScale });
      break;
    case 'cover':
      post({ type: 'move', what: 'cover', x: st.coverX, y: st.coverY });
      break;
    case 'pile':
      if (g.moved) post({ type: 'move', what: 'pile', x: st.pileX, y: st.pileY });
      else post({ type: 'command', name: 'replay', id: g.id });
      break;
    case 'wall':
      if (g.item) post({ type: 'wallMove', id: g.id, x: g.item.x, y: g.item.y });
      break;
  }
  queueRender();
}

// ---------- Wiring ----------

if (host) {
  host.addEventListener('message', (e) => {
    const m = e.data;
    if (!m) return;
    if (m.type === 'state') applyState(m.state);
    else if (m.type === 'pointer') pointer(m.phase, m.x, m.y, m.button, m.alt);
  });
} else {
  // In a browser, use the real mouse.
  window.addEventListener('pointerdown', (e) => pointer('down', e.clientX, e.clientY, e.button, e.altKey));
  window.addEventListener('pointermove', (e) => pointer('move', e.clientX, e.clientY, e.button, e.altKey));
  window.addEventListener('pointerup', (e) => pointer('up', e.clientX, e.clientY, e.button, e.altKey));
  window.addEventListener('contextmenu', (e) => e.preventDefault());
}
window.addEventListener('resize', queueRender);
requestAnimationFrame(loop);
window.Spindle = { applyState, pointer, render, S };
post({ type: 'ready' });
