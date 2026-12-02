// Player preferences and local best records, kept in localStorage.

const PREFIX = 'cameldrop.';

function load(key, fallback) {
  try {
    const raw = localStorage.getItem(PREFIX + key);
    return raw === null ? fallback : JSON.parse(raw);
  } catch {
    return fallback;
  }
}

function save(key, value) {
  try { localStorage.setItem(PREFIX + key, JSON.stringify(value)); } catch { /* private mode */ }
}

const DEFAULTS = {
  music: true,
  soundEffects: true,
  haptics: true,
  ghostPiece: true,
  sparklyEffects: true,
  moveDelay: 0.167, // DAS
  moveRepeat: 0.033, // ARR; 0 slides straight to the wall
  startLevel: 1,
  layout: 'auto', // auto | compact | wide | tabletop | laptop
};

export const settings = {};
for (const [key, value] of Object.entries(DEFAULTS)) {
  let current = load(key, value);
  Object.defineProperty(settings, key, {
    get: () => current,
    set: (v) => { current = v; save(key, v); },
    enumerable: true,
  });
}

// MARK: Modes and records

export const MODE_INFO = {
  marathon: { title: '마라톤', blurb: '끝없이 · 10줄마다 빨라져요', recordKey: 'best.marathon', ranksByTime: false },
  sprint: { title: '스프린트', blurb: '40줄을 최대한 빨리 지워요', recordKey: 'best.sprint.40', ranksByTime: true },
  ultra: { title: '울트라', blurb: '2분 동안 최고 점수에 도전해요', recordKey: 'best.ultra.120', ranksByTime: false },
};

export const Records = {
  best(modeKey) {
    const v = load(MODE_INFO[modeKey].recordKey, null);
    return typeof v === 'number' ? v : null;
  },

  /** Stores `value` if it beats the saved best. Returns whether it did. */
  submit(value, modeKey) {
    const info = MODE_INFO[modeKey];
    const current = this.best(modeKey);
    const better = current === null || (info.ranksByTime ? value < current : value > current);
    if (better) save(info.recordKey, value);
    return better;
  },

  format(value, modeKey) {
    return MODE_INFO[modeKey].ranksByTime ? clock(value, true) : Math.floor(value).toLocaleString('ko-KR');
  },
};

export function clock(seconds, tenths) {
  const s = Math.max(0, seconds);
  if (tenths) {
    const t = Math.floor(s * 10 + 1e-6) / 10;
    const minutes = Math.floor(t / 60);
    const rest = t - minutes * 60;
    return `${minutes}:${rest.toFixed(1).padStart(4, '0')}`;
  }
  // Countdowns round up, so the clock shows 0:00 only when time is really out.
  const total = Math.ceil(s);
  return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`;
}
