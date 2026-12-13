'use strict';
// Sample data for opening the scene in a plain browser (no Windows app around it).
// Settings can be given in the address, e.g. index.html?bg=midnight&deck=black&lamp=globe&cover=stand
(function () {
  if (window.chrome && window.chrome.webview) return;
  const q = new URLSearchParams(window.DEMO_QUERY || location.search);
  const num = (k) => (q.get(k) || '').split(',').map(Number);

  function paint(w, draw) {
    const c = document.createElement('canvas');
    c.width = c.height = w;
    draw(c.getContext('2d'), w);
    return c.toDataURL();
  }
  const art = paint(600, (ctx, w) => {
    const g = ctx.createLinearGradient(0, w, w * 0.5, 0);
    g.addColorStop(0, 'rgb(38,26,89)'); g.addColorStop(1, 'rgb(217,89,102)');
    ctx.fillStyle = g; ctx.fillRect(0, 0, w, w);
    ctx.fillStyle = 'rgba(255,217,128,0.9)';
    ctx.beginPath(); ctx.arc(410, 190, 80, 0, Math.PI * 2); ctx.fill();
  });
  const pairs = [['#5ac8fa', '#5856d6'], ['#ff9500', '#ff2d55'], ['#34c759', '#007aff'],
    ['#ffcc00', '#ff3b30'], ['#af52de', '#5ac8fa'], ['#a2845e', '#ff9500']];
  const history = pairs.map((p, i) => ({
    id: `demo-${i}`, title: `Song ${i + 1}`, artist: 'Artist',
    art: paint(300, (ctx, w) => {
      const a = i * 50 * Math.PI / 180;
      const g = ctx.createLinearGradient(w / 2 - Math.cos(a) * w / 2, w / 2 + Math.sin(a) * w / 2, w / 2 + Math.cos(a) * w / 2, w / 2 - Math.sin(a) * w / 2);
      g.addColorStop(0, p[0]); g.addColorStop(1, p[1]);
      ctx.fillStyle = g; ctx.fillRect(0, 0, w, w);
      ctx.strokeStyle = 'rgba(255,255,255,0.8)'; ctx.lineWidth = 6;
      ctx.beginPath(); ctx.arc(w / 2, w / 2, w / 2 - 70, 0, Math.PI * 2); ctx.stroke();
    }),
  }));

  // Wall: "pinkfloyd;Rumours|Fleetwood Mac;…" (album covers come from ?coverbase=…)
  const spots = [[0.1, 0.135], [0.2, 0.142], [0.72, 0.16], [0.3, 0.12], [0.62, 0.13], [0.95, 0.14], [0.4, 0.1], [0.85, 0.08]];
  const coverBase = q.get('coverbase');
  const wallSpec = q.get('wall') || 'The Dark Side of the Moon|Pink Floyd;bowie;Rumours|Fleetwood Mac';
  const wall = wallSpec.split(';').filter(Boolean).map((entry, i) => {
    const [a, b] = entry.split('|');
    const [x, y] = spots[i % spots.length];
    const tilt = (Math.sin(i * 12.9898) * 2);
    if (b) {
      const safe = `${b}-${a}`.toLowerCase().replace(/[^\p{L}\p{N}]/gu, '_').slice(0, 120);
      return { id: `w${i}`, kind: 'album', title: a, artist: b, x, y, tilt, image: (window.DEMO_COVERS && window.DEMO_COVERS[safe]) || (coverBase ? `${coverBase}${safe}.jpg` : null), label: `${a} — ${b}` };
    }
    const p = POSTERS.find((p) => p.id === a);
    return { id: `w${i}`, kind: 'artist', ref: a, x, y, tilt, label: p ? p.name : a };
  });

  const settings = {};
  if (q.get('scene')) settings.scene = q.get('scene');
  if (q.get('bg')) settings.background = q.get('bg');
  if (q.get('deck')) settings.deck = q.get('deck');
  if (q.get('desk')) settings.desk = q.get('desk');
  if (q.get('lamp')) settings.lamp = q.get('lamp');
  if (q.get('cover')) settings.coverMode = q.get('cover');
  if (q.get('lampat')) { const c = num('lampat'); settings.lampX = c[0]; settings.lampY = c[1]; if (c.length > 2) settings.lampScale = c[2]; }
  if (q.get('coverat')) { const c = num('coverat'); settings.coverX = c[0]; settings.coverY = c[1]; }
  if (q.get('pileat')) { const c = num('pileat'); settings.pileX = c[0]; settings.pileY = c[1]; }
  if (q.get('lyrics') === '0') settings.showLyrics = false;

  const empty = q.get('empty') === '1';
  window.Spindle.applyState({
    settings,
    volume: q.get('volume') ? Number(q.get('volume')) : 50,
    track: empty ? null : {
      title: 'Midnight Drive', artist: 'The Night Owls', album: 'After Dark',
      duration: 214, position: Number(q.get('pos') || 70), playing: q.get('paused') !== '1', art, canSeek: true,
    },
    lyrics: [
      { t: 58, text: 'Streetlights hum a slower tune' },
      { t: 64, text: "We're driving out past the edge of June" },
      { t: 72, text: 'Nothing left but the radio' },
      { t: 79, text: 'And the long road home' },
    ],
    history: empty ? [] : history,
    wall,
  });

  // ?zoom=x,y,k magnifies the area from (x, y) by k, for checking details.
  if (q.get('zoom')) {
    const [zx, zy, k] = num('zoom');
    const sc = document.getElementById('scene');
    sc.style.transformOrigin = '0 0';
    sc.style.transform = `scale(${k}) translate(${-zx}px, ${-zy}px)`;
  }

  // Show what the Windows app would be told, for testing.
  window.demoLog = [];
  window.demoPost = (m) => { if (m.type !== 'hits') window.demoLog.push(m); };
})();
