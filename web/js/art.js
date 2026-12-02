// Drawing helpers ported from Theme.swift, CamelMascot.swift and the effect art.

export const PIECE_COLORS = {
  i: 0x5ce1e6, // sky
  o: 0xffd93d, // lemon
  t: 0xc77dff, // grape
  s: 0x6bcb77, // mint
  z: 0xff6b8b, // strawberry
  j: 0x4d96ff, // blueberry
  l: 0xff9f45, // tangerine
};

export const rgbOf = (hex) => [(hex >> 16) & 255, (hex >> 8) & 255, hex & 255];

export function css(hex, alpha = 1) {
  const [r, g, b] = rgbOf(hex);
  return `rgba(${r},${g},${b},${alpha})`;
}

/** Mixes toward white (positive) or black (negative). */
export function shaded(hex, amount, alpha = 1) {
  const target = amount >= 0 ? 255 : 0;
  const t = Math.abs(amount);
  const [r, g, b] = rgbOf(hex).map((c) => Math.round(c + (target - c) * t));
  return `rgba(${r},${g},${b},${alpha})`;
}

export const FONT = 'ui-rounded, "SF Pro Rounded", "Apple SD Gothic Neo", "Malgun Gothic", system-ui, sans-serif';

function roundRect(ctx, x, y, w, h, r) {
  const rr = Math.max(0, Math.min(r, w / 2, h / 2));
  ctx.beginPath();
  ctx.moveTo(x + rr, y);
  ctx.arcTo(x + w, y, x + w, y + h, rr);
  ctx.arcTo(x + w, y + h, x, y + h, rr);
  ctx.arcTo(x, y + h, x, y, rr);
  ctx.arcTo(x, y, x + w, y, rr);
  ctx.closePath();
}
export { roundRect };

function oval(ctx, x, y, w, h) {
  ctx.beginPath();
  ctx.ellipse(x + w / 2, y + h / 2, w / 2, h / 2, 0, 0, Math.PI * 2);
}

function canvas(size) {
  const c = document.createElement('canvas');
  c.width = c.height = Math.max(1, Math.round(size));
  return c;
}

const blockCache = new Map();

/** Squishy jelly block with a face. `size` is in device pixels. */
export function blockSprite(type, size, face = true) {
  const key = `${type}:${size}:${face}`;
  if (blockCache.has(key)) return blockCache.get(key);
  const color = PIECE_COLORS[type];
  const c = canvas(size);
  const ctx = c.getContext('2d');
  const inset = Math.max(0.8, size * 0.04);
  const rx = inset, ry = inset, rw = size - inset * 2, rh = size - inset * 2;

  // Darker bottom edge gives a soft, jelly-like thickness.
  ctx.fillStyle = shaded(color, -0.28);
  roundRect(ctx, rx, ry, rw, rh, size * 0.3);
  ctx.fill();

  ctx.save();
  roundRect(ctx, rx, ry, rw, rh - size * 0.08, size * 0.3);
  ctx.clip();
  const g = ctx.createLinearGradient(0, ry, 0, ry + rh);
  g.addColorStop(0, shaded(color, 0.3));
  g.addColorStop(1, css(color));
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, size, size);
  ctx.restore();

  // Shine.
  ctx.fillStyle = 'rgba(255,255,255,0.55)';
  oval(ctx, rx + size * 0.14, ry + size * 0.1, size * 0.26, size * 0.14);
  ctx.fill();
  oval(ctx, rx + size * 0.44, ry + size * 0.11, size * 0.08, size * 0.08);
  ctx.fill();

  if (face && size >= 12) {
    const ink = shaded(color, -0.75);
    ctx.fillStyle = 'rgba(255,92,138,0.35)';
    for (const cx of [0.24, 0.76]) {
      oval(ctx, size * cx - size * 0.09, size * 0.58, size * 0.18, size * 0.1);
      ctx.fill();
    }
    for (const cx of [0.36, 0.64]) {
      const ex = size * cx - size * 0.06, ey = size * 0.4;
      ctx.fillStyle = ink;
      oval(ctx, ex, ey, size * 0.12, size * 0.14);
      ctx.fill();
      ctx.fillStyle = '#fff';
      oval(ctx, ex + size * 0.025, ey + size * 0.025, size * 0.04, size * 0.04);
      ctx.fill();
    }
    ctx.strokeStyle = ink;
    ctx.lineWidth = Math.max(1, size * 0.045);
    ctx.lineCap = 'round';
    ctx.beginPath();
    ctx.arc(size * 0.5, size * 0.58, size * 0.07, Math.PI * 0.15, Math.PI * 0.85, false);
    ctx.stroke();
  }
  blockCache.set(key, c);
  return c;
}

const ghostCache = new Map();

export function ghostSprite(type, size) {
  const key = `${type}:${size}`;
  if (ghostCache.has(key)) return ghostCache.get(key);
  const color = PIECE_COLORS[type];
  const c = canvas(size);
  const ctx = c.getContext('2d');
  const inset = Math.max(1.5, size * 0.1);
  roundRect(ctx, inset, inset, size - inset * 2, size - inset * 2, size * 0.28);
  ctx.fillStyle = css(color, 0.15);
  ctx.fill();
  ctx.strokeStyle = css(color, 0.8);
  ctx.lineWidth = Math.max(1.2, size * 0.07);
  ctx.setLineDash([size * 0.14, size * 0.1]);
  ctx.lineCap = 'round';
  ctx.stroke();
  ghostCache.set(key, c);
  return c;
}

export function clearSpriteCaches() {
  blockCache.clear();
  ghostCache.clear();
}

/** Draws a small piece preview centered in the canvas region. Sizes in device pixels. */
export function drawMiniPiece(ctx, cells, type, cell, cx, cy) {
  const xs = cells.map(([x]) => x), ys = cells.map(([, y]) => y);
  const minX = Math.min(...xs), maxX = Math.max(...xs), minY = Math.min(...ys), maxY = Math.max(...ys);
  const w = (maxX - minX + 1) * cell, h = (maxY - minY + 1) * cell;
  const sprite = blockSprite(type, Math.round(cell));
  ctx.save();
  ctx.shadowColor = css(PIECE_COLORS[type], 0.45);
  ctx.shadowBlur = 4 * (window.devicePixelRatio || 1);
  for (const [x, y] of cells) {
    ctx.drawImage(sprite, cx - w / 2 + (x - minX) * cell, cy - h / 2 + (y - minY) * cell, cell, cell);
  }
  ctx.restore();
}

// MARK: Background

/** Twilight sky with a few stars and soft sand dunes. */
export function drawDesert(c) {
  const dpr = window.devicePixelRatio || 1;
  const w = window.innerWidth, h = window.innerHeight;
  c.width = Math.round(w * dpr);
  c.height = Math.round(h * dpr);
  const ctx = c.getContext('2d');
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  const g = ctx.createLinearGradient(0, 0, 0, h);
  g.addColorStop(0, '#221544');
  g.addColorStop(1, '#5B2A6E');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, w, h);

  // Fixed sequence so the stars do not jump around.
  let s = 0xca3e1d20;
  const rnd = () => {
    s = (s + 0x6d2b79f5) >>> 0;
    let t = s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  for (let i = 0; i < 40; i++) {
    const x = rnd() * w, y = rnd() * h * 0.75, r = 0.6 + rnd() * 1.2, a = 0.25 + rnd() * 0.55;
    ctx.fillStyle = `rgba(255,255,255,${a})`;
    ctx.beginPath();
    ctx.arc(x, y, r, 0, Math.PI * 2);
    ctx.fill();
  }
  const dune = (base, amp, phase, alpha) => {
    ctx.beginPath();
    ctx.moveTo(0, h);
    for (let x = 0; x <= w; x += 4) {
      const t = (x / w) * Math.PI * 2;
      ctx.lineTo(x, h * (base - amp * Math.sin(t + phase)));
    }
    ctx.lineTo(w, h);
    ctx.closePath();
    ctx.fillStyle = css(0xe89a6b, alpha);
    ctx.fill();
  };
  dune(0.8, 0.05, 0.3, 0.22);
  dune(0.88, 0.04, 1.7, 0.35);
}

// MARK: Mascot

/**
 * Chibi camel drawn with shapes. mood: idle | happy | sleepy | dizzy | worried. Size in CSS px.
 * `look` turns the eyes (-1 left … +1 right); `blink` closes them for a moment.
 */
export function drawCamel(c, size, mood, { look = 0, blink = false } = {}) {
  const dpr = window.devicePixelRatio || 1;
  c.width = c.height = Math.round(size * dpr);
  c.style.width = c.style.height = `${size}px`;
  const ctx = c.getContext('2d');
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, size, size);
  const s = size / 100;
  const R = (x, y, w, h) => [x * s, y * s, w * s, h * s];
  const fur = 'rgb(237,186,122)';
  const furDark = 'rgb(204,145,87)';
  const cream = 'rgb(255,235,204)';
  const ink = (a = 1) => `rgba(64,36,26,${a})`;
  const fillRound = (rect, r, color) => { roundRect(ctx, ...rect, r * s); ctx.fillStyle = color; ctx.fill(); };
  const fillOval = (rect, color) => { oval(ctx, ...rect); ctx.fillStyle = color; ctx.fill(); };

  // Legs (back pair darker for depth).
  for (const [x, color] of [[38, furDark], [74, furDark], [31, fur], [67, fur]]) {
    fillRound(R(x, 66, 9, 26), 4, color);
    fillRound(R(x - 1, 87, 11, 6), 3, ink(0.55));
  }
  // Tail.
  ctx.beginPath();
  ctx.moveTo(88 * s, 56 * s);
  ctx.quadraticCurveTo(97 * s, 58 * s, 95 * s, 70 * s);
  ctx.strokeStyle = furDark;
  ctx.lineWidth = 3 * s;
  ctx.lineCap = 'round';
  ctx.stroke();

  // Body and two humps.
  fillOval(R(26, 46, 64, 32), fur);
  fillOval(R(36, 30, 24, 28), fur);
  fillOval(R(58, 30, 24, 28), fur);
  // Saddle blanket with polka dots.
  fillRound(R(42, 50, 34, 16), 6, 'rgb(255,143,199)');
  for (const [x, y] of [[48, 55], [58, 59], [68, 55]]) fillOval(R(x, y, 4, 4), 'rgba(255,255,255,0.85)');

  // Neck and head.
  fillRound(R(22, 30, 13, 34), 6, fur);
  fillOval(R(6, 12, 32, 28), fur);
  fillOval(R(26, 8, 8, 11), furDark);
  fillOval(R(0, 24, 20, 15), cream);
  fillOval(R(4, 29, 3, 2.5), ink(0.6));
  fillOval(R(19, 28, 9, 5), 'rgba(255,107,153,0.45)');

  const eyes = [[15 * s, 22 * s], [25 * s, 22 * s]];
  ctx.strokeStyle = ink();
  ctx.lineWidth = 2.2 * s;
  ctx.lineCap = 'round';
  const rad = (d) => (d * Math.PI) / 180;
  for (const [ex0, ey] of eyes) {
    const ex = ex0 + look * 1.6 * s;
    if ((mood === 'idle' || mood === 'worried') && blink) {
      ctx.beginPath();
      ctx.moveTo(ex0 - 2.8 * s, ey);
      ctx.lineTo(ex0 + 2.8 * s, ey);
      ctx.stroke();
    } else if (mood === 'idle' || mood === 'worried') {
      fillOval([ex - 2.6 * s, ey - 3 * s, 5.2 * s, 6 * s], ink());
      fillOval([ex - 1.4 * s, ey - 2 * s, 1.8 * s, 1.8 * s], '#fff');
    } else if (mood === 'happy') {
      ctx.beginPath();
      ctx.arc(ex, ey + 1.5 * s, 3 * s, rad(200), rad(340), false);
      ctx.stroke();
    } else if (mood === 'sleepy') {
      ctx.beginPath();
      ctx.moveTo(ex - 3 * s, ey);
      ctx.quadraticCurveTo(ex, ey + 2.5 * s, ex + 3 * s, ey);
      ctx.stroke();
    } else {
      ctx.beginPath();
      ctx.moveTo(ex - 2.5 * s, ey - 2.5 * s);
      ctx.lineTo(ex + 2.5 * s, ey + 2.5 * s);
      ctx.moveTo(ex + 2.5 * s, ey - 2.5 * s);
      ctx.lineTo(ex - 2.5 * s, ey + 2.5 * s);
      ctx.stroke();
    }
  }

  if (mood === 'worried') {
    // Brows tilted up in the middle.
    ctx.lineWidth = 1.6 * s;
    for (const [[ex, ey], dir] of [[eyes[0], 1], [eyes[1], -1]]) {
      ctx.beginPath();
      ctx.moveTo(ex - 3 * s * dir, ey - 5.5 * s);
      ctx.lineTo(ex + 2.5 * s * dir, ey - 7.5 * s);
      ctx.stroke();
    }
    // Wobbly mouth.
    ctx.beginPath();
    ctx.moveTo(6 * s, 33 * s);
    ctx.quadraticCurveTo(7.5 * s, 31.5 * s, 9 * s, 33 * s);
    ctx.quadraticCurveTo(10.5 * s, 34.5 * s, 12 * s, 33 * s);
    ctx.stroke();
    // Sweat drop beside the head.
    ctx.beginPath();
    const dx = 36 * s, dy = 16 * s, r = 2.6 * s;
    ctx.moveTo(dx, dy - r * 2.2);
    ctx.quadraticCurveTo(dx + r * 1.3, dy - r * 0.2, dx, dy + r);
    ctx.quadraticCurveTo(dx - r * 1.3, dy - r * 0.2, dx, dy - r * 2.2);
    ctx.fillStyle = '#5CE1E6';
    ctx.fill();
  } else if (mood === 'happy') {
    ctx.beginPath();
    ctx.arc(9 * s, 32 * s, 3.5 * s, 0, Math.PI, false);
    ctx.closePath();
    ctx.fillStyle = ink(0.8);
    ctx.fill();
  } else if (mood === 'dizzy') {
    fillOval(R(7, 32, 4, 4), ink(0.7));
  } else {
    ctx.beginPath();
    ctx.arc(9 * s, 32 * s, 3 * s, rad(20), rad(160), false);
    ctx.lineWidth = 1.8 * s;
    ctx.stroke();
  }

  // Little bubble by mood.
  const bubble = { sleepy: ['z z', '#FFF1D6', 0.18, 0.78, 0.12], dizzy: ['✦', '#FFD93D', 0.2, 0.42, 0.14], happy: ['♪', '#FF8FC7', 0.22, 0.72, 0.16] }[mood];
  if (bubble) {
    const [text, color, scale, x, y] = bubble;
    ctx.font = `900 ${size * scale}px ${FONT}`;
    ctx.fillStyle = color;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(text, size * x, size * y);
  }
}

// MARK: Effect shapes

export function starPath(ctx, cx, cy, size) {
  ctx.beginPath();
  for (let i = 0; i < 10; i++) {
    const r = i % 2 === 0 ? size / 2 : size / 4.2;
    const a = (i * Math.PI) / 5 - Math.PI / 2;
    const x = cx + Math.cos(a) * r, y = cy + Math.sin(a) * r;
    if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
  }
  ctx.closePath();
}

export function heartPath(ctx, cx, cy, size) {
  const w = size, h = size, ox = cx - w / 2, oy = cy - h / 2;
  const P = (x, y) => [ox + x, oy + y];
  ctx.beginPath();
  ctx.moveTo(...P(w / 2, h * 0.9));
  ctx.bezierCurveTo(...P(w * 0.2, h * 0.75), ...P(0.05 * w, h * 0.55), ...P(0.05 * w, h * 0.35));
  ctx.arc(ox + w * 0.28, oy + h * 0.3, w * 0.23, Math.PI, 0, false);
  ctx.arc(ox + w * 0.72, oy + h * 0.3, w * 0.23, Math.PI, 0, false);
  ctx.bezierCurveTo(...P(0.95 * w, h * 0.55), ...P(w * 0.8, h * 0.75), ...P(w / 2, h * 0.9));
  ctx.closePath();
}
