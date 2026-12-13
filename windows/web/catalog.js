'use strict';
// Colours and choices, matching the Mac app (Styles.swift, Posters.swift, Lamps.swift).

const rgba = (r, g, b, a = 1) =>
  `rgba(${Math.round(r * 255)},${Math.round(g * 255)},${Math.round(b * 255)},${a})`;
const gray = (w, a = 1) => rgba(w, w, w, a);

const THEMES = {
  evening: {
    wallTop: rgba(0.22, 0.12, 0.08), wallBottom: rgba(0.50, 0.30, 0.19),
    glow: rgba(1.0, 0.78, 0.52, 0.85), glowEdge: rgba(0.95, 0.55, 0.28, 0.35), corner: 0.45,
    deskTop: rgba(0.46, 0.22, 0.11), deskMid: rgba(0.30, 0.13, 0.06), deskBottom: rgba(0.14, 0.06, 0.03),
    deskLight: rgba(1, 0.62, 0.3, 0.45), deskGrain: 1,
  },
  midnight: {
    wallTop: rgba(0.04, 0.06, 0.12), wallBottom: rgba(0.13, 0.17, 0.29),
    glow: rgba(1.0, 0.8, 0.58, 0.55), glowEdge: rgba(0.45, 0.45, 0.7, 0.25), corner: 0.5,
    deskTop: rgba(0.24, 0.15, 0.11), deskMid: rgba(0.13, 0.08, 0.06), deskBottom: rgba(0.05, 0.03, 0.03),
    deskLight: rgba(1, 0.7, 0.45, 0.3), deskGrain: 1,
  },
  sage: {
    wallTop: rgba(0.13, 0.17, 0.13), wallBottom: rgba(0.36, 0.42, 0.32),
    glow: rgba(1.0, 0.86, 0.62, 0.7), glowEdge: rgba(0.75, 0.7, 0.4, 0.3), corner: 0.4,
    deskTop: rgba(0.48, 0.32, 0.19), deskMid: rgba(0.31, 0.2, 0.11), deskBottom: rgba(0.14, 0.09, 0.05),
    deskLight: rgba(1, 0.78, 0.45, 0.38), deskGrain: 1,
  },
  rose: {
    wallTop: rgba(0.25, 0.12, 0.14), wallBottom: rgba(0.6, 0.38, 0.38),
    glow: rgba(1.0, 0.82, 0.66, 0.75), glowEdge: rgba(0.95, 0.55, 0.5, 0.3), corner: 0.4,
    deskTop: rgba(0.44, 0.24, 0.16), deskMid: rgba(0.28, 0.14, 0.09), deskBottom: rgba(0.13, 0.06, 0.04),
    deskLight: rgba(1, 0.68, 0.5, 0.4), deskGrain: 1,
  },
  daylight: {
    wallTop: rgba(0.78, 0.73, 0.65), wallBottom: rgba(0.92, 0.88, 0.81),
    glow: rgba(1.0, 0.95, 0.85, 0.6), glowEdge: rgba(1, 0.9, 0.75, 0.2), corner: 0.15,
    deskTop: rgba(0.74, 0.55, 0.36), deskMid: rgba(0.58, 0.4, 0.24), deskBottom: rgba(0.36, 0.23, 0.13),
    deskLight: rgba(1, 0.92, 0.75, 0.3), deskGrain: 1,
  },
};

const DESKS = {
  match: null,
  walnut: [rgba(0.42, 0.25, 0.15), rgba(0.27, 0.15, 0.08), rgba(0.12, 0.06, 0.03)],
  oak: [rgba(0.78, 0.6, 0.4), rgba(0.6, 0.43, 0.26), rgba(0.36, 0.24, 0.13)],
  cherry: [rgba(0.58, 0.22, 0.13), rgba(0.4, 0.13, 0.07), rgba(0.18, 0.05, 0.03)],
  ebony: [gray(0.17), gray(0.09), gray(0.03)],
  white: [rgba(0.93, 0.91, 0.87), rgba(0.78, 0.76, 0.72), rgba(0.52, 0.5, 0.47)],
  green: [rgba(0.25, 0.38, 0.3), rgba(0.16, 0.26, 0.2), rgba(0.07, 0.12, 0.09)],
};

function themeWithDesk(theme, desk) {
  const c = DESKS[desk];
  if (!c) return theme;
  return Object.assign({}, theme, {
    deskTop: c[0], deskMid: c[1], deskBottom: c[2],
    deskGrain: desk === 'white' ? 0.35 : desk === 'oak' ? 0.7 : 1,
  });
}

const DECKS = {
  walnut: {
    top: [rgba(0.40, 0.24, 0.14), rgba(0.24, 0.14, 0.08)], grain: [0, 0, 0], grainStrength: 1,
    front: [rgba(0.36, 0.21, 0.11), rgba(0.22, 0.12, 0.06), rgba(0.12, 0.07, 0.04)], badge: rgba(0.85, 0.68, 0.4),
  },
  black: {
    top: [gray(0.16), gray(0.08)], grain: [1, 1, 1], grainStrength: 0.15,
    front: [gray(0.13), gray(0.07), gray(0.03)], badge: gray(0.6),
  },
  white: {
    top: [rgba(0.95, 0.94, 0.91), rgba(0.82, 0.8, 0.76)], grain: [0, 0, 0], grainStrength: 0.12,
    front: [rgba(0.62, 0.44, 0.28), rgba(0.45, 0.3, 0.18), rgba(0.28, 0.18, 0.1)], badge: rgba(0.95, 0.88, 0.75),
  },
  silver: {
    top: [gray(0.78), gray(0.52)], grain: [1, 1, 1], grainStrength: 0.9,
    front: [gray(0.6), gray(0.4), gray(0.22)], badge: gray(0.2),
  },
  teal: {
    top: [rgba(0.18, 0.45, 0.46), rgba(0.09, 0.27, 0.29)], grain: [0, 0, 0], grainStrength: 0.3,
    front: [rgba(0.86, 0.8, 0.68), rgba(0.7, 0.63, 0.5), rgba(0.45, 0.39, 0.3)], badge: rgba(0.85, 0.68, 0.4),
  },
};

// Original typographic posters: name, home town and year over an abstract pattern.
const POSTERS = [
  { id: 'pinkfloyd', name: 'PINK FLOYD', line: 'London · 1965', motif: 'rings', colors: [[0.06, 0.04, 0.1], [0.62, 0.3, 0.85], [0.95, 0.9, 1]] },
  { id: 'ledzeppelin', name: 'LED ZEPPELIN', line: 'London · 1968', motif: 'rays', colors: [[0.85, 0.74, 0.55], [0.55, 0.3, 0.15], [0.2, 0.1, 0.05]] },
  { id: 'beatles', name: 'THE BEATLES', line: 'Liverpool · 1960', motif: 'dots', colors: [[0.95, 0.93, 0.88], [0.15, 0.15, 0.15], [0.1, 0.1, 0.1]] },
  { id: 'bowie', name: 'DAVID BOWIE', line: 'London · 1947', motif: 'stripes', colors: [[0.08, 0.1, 0.2], [0.9, 0.25, 0.3], [0.95, 0.85, 0.4]] },
  { id: 'fleetwood', name: 'FLEETWOOD MAC', line: 'London · 1967', motif: 'waves', colors: [[0.92, 0.82, 0.68], [0.75, 0.45, 0.3], [0.3, 0.16, 0.1]] },
  { id: 'queen', name: 'QUEEN', line: 'London · 1970', motif: 'rays', colors: [[0.1, 0.05, 0.05], [0.85, 0.65, 0.2], [1, 0.9, 0.6]] },
  { id: 'nirvana', name: 'NIRVANA', line: 'Aberdeen, WA · 1987', motif: 'waves', colors: [[0.25, 0.55, 0.75], [0.9, 0.95, 1], [1, 1, 1]] },
  { id: 'radiohead', name: 'RADIOHEAD', line: 'Abingdon · 1985', motif: 'grid', colors: [[0.9, 0.9, 0.86], [0.2, 0.35, 0.6], [0.12, 0.12, 0.15]] },
  { id: 'daftpunk', name: 'DAFT PUNK', line: 'Paris · 1993', motif: 'grid', colors: [[0.03, 0.03, 0.05], [0.95, 0.75, 0.3], [1, 0.85, 0.5]] },
  { id: 'marley', name: 'BOB MARLEY', line: 'Nine Mile, Jamaica · 1945', motif: 'stripes', colors: [[0.1, 0.35, 0.2], [0.95, 0.8, 0.2], [1, 0.95, 0.85]] },
  { id: 'prince', name: 'PRINCE', line: 'Minneapolis · 1958', motif: 'rings', colors: [[0.25, 0.08, 0.35], [0.85, 0.5, 0.95], [1, 0.95, 1]] },
  { id: 'mj', name: 'MICHAEL JACKSON', line: 'Gary, Indiana · 1958', motif: 'dots', colors: [[0.08, 0.08, 0.08], [0.9, 0.9, 0.9], [1, 1, 1]] },
  { id: 'stones', name: 'THE ROLLING STONES', line: 'London · 1962', motif: 'stripes', colors: [[0.95, 0.92, 0.85], [0.8, 0.1, 0.12], [0.1, 0.1, 0.1]] },
  { id: 'hendrix', name: 'JIMI HENDRIX', line: 'Seattle · 1942', motif: 'waves', colors: [[0.3, 0.08, 0.3], [1, 0.55, 0.2], [1, 0.9, 0.6]] },
  { id: 'doors', name: 'THE DOORS', line: 'Los Angeles · 1965', motif: 'rays', colors: [[0.12, 0.1, 0.08], [0.6, 0.2, 0.1], [0.95, 0.85, 0.7]] },
  { id: 'amy', name: 'AMY WINEHOUSE', line: 'London · 1983', motif: 'dots', colors: [[0.12, 0.06, 0.06], [0.85, 0.25, 0.3], [1, 0.92, 0.9]] },
  { id: 'kendrick', name: 'KENDRICK LAMAR', line: 'Compton · 1987', motif: 'grid', colors: [[0.9, 0.88, 0.82], [0.2, 0.2, 0.2], [0.08, 0.08, 0.08]] },
  { id: 'arctic', name: 'ARCTIC MONKEYS', line: 'Sheffield · 2002', motif: 'waves', colors: [[0.02, 0.02, 0.03], [0.95, 0.95, 0.95], [1, 1, 1]] },
];

const LAMPS = {
  orange: { heightFactor: 0.6, cordOffset: 0.14 },
  mushroom: { heightFactor: 1, cordOffset: 0.16 },
  globe: { heightFactor: 0.75, cordOffset: 0.08 },
  classic: { heightFactor: 1, cordOffset: 0.16 },
};

const ORANGE = { light: rgba(1, 0.66, 0.2), mid: rgba(0.98, 0.47, 0.06), deep: rgba(0.78, 0.3, 0.02) };
const WARM_WHITE = [1, 0.93, 0.8];
const WARM = [1, 0.72, 0.4];

const DEFAULT_SETTINGS = {
  scene: 'desk', background: 'evening', deck: 'walnut', desk: 'match', lamp: 'orange',
  lampX: 0.87, lampY: 0.617, lampScale: 1,
  coverMode: 'floating', coverX: 0.17, coverY: 0.76,
  pileX: 0.83, pileY: 0.84, showLyrics: true,
  customImageUrl: null, wallpaperUrl: null,
};
