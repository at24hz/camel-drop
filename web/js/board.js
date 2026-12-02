// Board renderer and "juice": squishy locks, drop trails, candy bursts, popups, shake.
// Ported from BoardScene.swift and BoardScene+Effects.swift (SpriteKit) to Canvas 2D.
import { WIDTH, VISIBLE_ROWS, HIDDEN_ROWS, pieceCells } from './core.js';
import {
  PIECE_COLORS, css, blockSprite, ghostSprite, roundRect, starPath, heartPath, FONT,
} from './art.js';
import { settings } from './settings.js';

export const MARGIN = 6;

/** Largest whole-pixel cell size that fits a framed board into width × height. */
export const fitCell = (width, height) =>
  Math.max(4, Math.floor(Math.min((width - MARGIN * 2) / WIDTH, (height - MARGIN * 2) / VISIBLE_ROWS)));

/** Board size including the frame margin. */
export const boardFrame = (cell) => [cell * WIDTH + MARGIN * 2, cell * VISIBLE_ROWS + MARGIN * 2];

const easeOut = (t) => 1 - (1 - t) * (1 - t);
const easeIn = (t) => t * t;
const clamp01 = (t) => Math.max(0, Math.min(1, t));
const rand = (a, b) => a + Math.random() * (b - a);

const reducedMotionQuery = window.matchMedia('(prefers-reduced-motion: reduce)');

export class BoardView {
  constructor(canvas) {
    this.canvas = canvas;
    this.ctx = canvas.getContext('2d');
    this.cell = 0;
    this.effects = [];
    this.popups = [];
    this.shakeTime = -1;
    this.shakeStrength = 0;
    this.boardBefore = null;
    this.lastLock = null;
    this.pendingDrop = 0;
  }

  get reduceMotion() {
    return reducedMotionQuery.matches || !settings.sparklyEffects;
  }

  /** Sizes the canvas to the largest board that fits in width × height (CSS px). */
  layout(width, height) {
    this.setCell(fitCell(width, height));
  }

  setCell(cell) {
    const dpr = window.devicePixelRatio || 1;
    if (cell === this.cell && dpr === this.dpr) return;
    this.cell = cell;
    this.dpr = dpr;
    this.w = cell * WIDTH + MARGIN * 2;
    this.h = cell * VISIBLE_ROWS + MARGIN * 2;
    this.canvas.width = Math.round(this.w * dpr);
    this.canvas.height = Math.round(this.h * dpr);
    this.canvas.style.width = `${this.w}px`;
    this.canvas.style.height = `${this.h}px`;
    this.ox = MARGIN;
    this.oy = MARGIN;
    this.bw = cell * WIDTH;
    this.bh = cell * VISIBLE_ROWS;
    this.spritePx = Math.round(cell * dpr);
    this.buildBackground();
    this.effects = [];
    this.popups = [];
  }

  buildBackground() {
    const dpr = this.dpr;
    const bg = document.createElement('canvas');
    bg.width = this.canvas.width;
    bg.height = this.canvas.height;
    const ctx = bg.getContext('2d');
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    const inset = -MARGIN + 1.5;
    roundRect(ctx, this.ox + inset, this.oy + inset, this.bw - inset * 2, this.bh - inset * 2, this.cell * 0.45);
    ctx.fillStyle = 'rgba(28,18,51,0.88)';
    ctx.fill();
    ctx.save();
    ctx.shadowColor = 'rgba(255,143,199,0.8)';
    ctx.shadowBlur = 4;
    ctx.strokeStyle = 'rgba(255,143,199,0.85)';
    ctx.lineWidth = 3;
    ctx.stroke();
    ctx.restore();

    // Soft dots at grid intersections instead of hard lines.
    ctx.fillStyle = 'rgba(255,255,255,0.14)';
    const r = Math.max(1, this.cell * 0.05);
    for (let c = 1; c < WIDTH; c++) {
      for (let row = 1; row < VISIBLE_ROWS; row++) {
        ctx.beginPath();
        ctx.arc(this.ox + c * this.cell, this.oy + row * this.cell, r, 0, Math.PI * 2);
        ctx.fill();
      }
    }
    this.background = bg;
  }

  /** Center of a board cell. `row` counts hidden rows too. */
  center(column, row) {
    return [this.ox + (column + 0.5) * this.cell, this.oy + (row - HIDDEN_ROWS + 0.5) * this.cell];
  }

  // MARK: Events

  handle(events, game, sound, haptics) {
    if (!this.cell) return;
    for (const e of events) {
      switch (e.kind) {
        case 'hardDropped':
          this.pendingDrop = e.distance;
          haptics(12);
          sound.play('drop');
          break;
        case 'locked':
          if (this.pendingDrop > 0) this.dropTrail(e.type, e.cells, this.pendingDrop);
          else { haptics(6); sound.play('lock'); }
          this.pendingDrop = 0;
          this.squish(e.type, e.cells);
          this.lastLock = e;
          break;
        case 'cleared': {
          const { clear, rows } = e;
          if (rows.length) this.burst(rows);
          this.popupFor(clear);
          if (clear.spin !== 'none') sound.play('spin');
          else if (clear.lines >= 4 || clear.perfectClear) sound.play('clear4');
          else if (clear.lines > 0) sound.play(['clear1', 'clear2', 'clear3'][clear.lines - 1]);
          const big = clear.lines === 4 || (clear.spin !== 'none' && clear.lines > 0) || clear.perfectClear;
          if (big) {
            haptics([20, 40, 20]);
            this.shake(clear.lines >= 4 || clear.perfectClear ? 7 : 4);
          } else if (clear.lines > 0) {
            haptics(15);
          }
          break;
        }
        case 'held':
          haptics(8);
          sound.play('hold');
          break;
        case 'moved':
          sound.play('move');
          break;
        case 'rotated':
          sound.play('rotate');
          break;
        case 'levelUp':
          this.showPopup([['레벨 업!', 0.9], [`레벨 ${e.level}`, 1.25]], [0xffd93d, 0xff9f45], 0.62, 0.25);
          haptics([20, 40, 20]);
          sound.play('levelUp');
          break;
        case 'gameOver':
          haptics([40, 60, 40]);
          sound.play('gameOver');
          break;
        case 'finished':
          haptics([20, 40, 20]);
          sound.play('levelUp');
          break;
        default:
          break;
      }
    }
    this.lastLock = null;
  }

  // MARK: Effects

  squish(type, cells) {
    if (this.reduceMotion) return;
    for (const [x, y] of cells) {
      if (y < HIDDEN_ROWS) continue;
      const [cx, cy] = this.center(x, y);
      this.effects.push({
        life: 0.18, t: 0, z: 5,
        draw: (ctx, t) => {
          const k = easeOut(t / 0.18);
          const sx = 1.14 + (1 - 1.14) * k, sy = 0.82 + (1 - 0.82) * k;
          const w = this.cell * sx, h = this.cell * sy;
          ctx.drawImage(blockSprite(type, this.spritePx), cx - w / 2, cy - h / 2, w, h);
        },
      });
    }
  }

  dropTrail(type, cells, distance) {
    if (this.reduceMotion) return;
    const tops = new Map();
    for (const [x, y] of cells) tops.set(x, Math.min(tops.get(x) ?? Infinity, y));
    const color = PIECE_COLORS[type];
    for (const [column, top] of tops) {
      const length = Math.min(distance, 8) * this.cell;
      const [cx, cy] = this.center(column, top);
      const bottom = cy - this.cell * 0.3;
      this.effects.push({
        life: 0.25, t: 0, z: 1,
        draw: (ctx, t) => {
          const k = t / 0.25;
          const h = length * (1 - 0.8 * k);
          ctx.fillStyle = css(color, 0.35 * (1 - k));
          ctx.fillRect(cx - this.cell * 0.35, bottom - h, this.cell * 0.7, h);
        },
      });
    }
  }

  burst(rows) {
    for (const row of rows) {
      const [, cy] = this.center(0, row);
      const cx = this.ox + this.bw / 2;
      this.effects.push({
        life: 0.3, t: 0, z: 6,
        draw: (ctx, t) => {
          const k = t / 0.3;
          const h = this.cell * 0.9 * (1 + 0.6 * k);
          ctx.fillStyle = `rgba(255,255,255,${0.9 * (1 - k)})`;
          roundRect(ctx, cx - this.bw / 2, cy - h / 2, this.bw, h, this.cell * 0.4);
          ctx.fill();
        },
      });

      if (this.reduceMotion) continue;
      const colors = this.rowColors(row);
      for (let i = 0; i < 16; i++) {
        const size = this.cell * rand(0.3, 0.6);
        const x0 = cx + rand(-0.45, 0.45) * this.bw;
        const y0 = cy + rand(-0.3, 0.3) * this.cell;
        const upX = rand(-1.5, 1.5) * this.cell, upY = -rand(1.2, 3.2) * this.cell;
        const downX = rand(-0.5, 0.5) * this.cell, downY = 2.5 * this.cell;
        const spin = rand(-4, 4);
        const color = colors[i % colors.length];
        const star = i % 2 === 0;
        this.effects.push({
          life: 0.8, t: 0, z: 7,
          draw: (ctx, t) => {
            let x = x0, y = y0;
            if (t < 0.3) {
              const k = easeOut(t / 0.3);
              x += upX * k; y += upY * k;
            } else {
              const k = easeIn(clamp01((t - 0.3) / 0.5));
              x += upX + downX * k; y += upY + downY * k;
            }
            const fade = t < 0.4 ? 0 : clamp01((t - 0.4) / 0.4);
            const scale = 1 - 0.7 * fade;
            ctx.save();
            ctx.globalAlpha = 1 - fade;
            ctx.translate(x, y);
            ctx.rotate(spin * (t / 0.8));
            ctx.fillStyle = css(color);
            if (star) starPath(ctx, 0, 0, size * scale); else heartPath(ctx, 0, 0, size * scale);
            ctx.fill();
            ctx.restore();
          },
        });
      }
    }
  }

  /** Up to three distinct colors that were in the row just before it cleared. */
  rowColors(row) {
    const seen = [];
    if (this.boardBefore) {
      for (let x = 0; x < WIDTH; x++) {
        const type = this.boardBefore.at(x, row);
        if (type && !seen.includes(type)) seen.push(type);
      }
    }
    const lock = this.lastLock;
    if (lock && lock.cells.some(([, y]) => y === row) && !seen.includes(lock.type)) seen.unshift(lock.type);
    if (!seen.length) seen.push('z', 'o', 'i');
    return seen.slice(0, 3).map((t) => PIECE_COLORS[t]);
  }

  shake(strength) {
    if (this.reduceMotion) return;
    this.shakeTime = 0;
    this.shakeStrength = strength;
  }

  shakeOffset() {
    if (this.shakeTime < 0) return [0, 0];
    const offsets = [0, 1, -0.8, 0.6, -0.4, 0.2, 0];
    const step = this.shakeTime / 0.035;
    const i = Math.floor(step);
    if (i >= offsets.length - 1) { this.shakeTime = -1; return [0, 0]; }
    const o = offsets[i] + (offsets[i + 1] - offsets[i]) * (step - i);
    return [o * this.shakeStrength, Math.abs(o) * this.shakeStrength * 0.5];
  }

  // MARK: Popups

  popupFor(clear) {
    const lines = [];
    if (clear.backToBack) lines.push(['연속 보너스', 0.55]);
    let main = null;
    if (clear.spin === 'full') main = clear.lines === 0 ? 'T-스핀!' : `T-스핀 ${['', '싱글', '더블', '트리플'][Math.min(clear.lines, 3)]}!`;
    else if (clear.spin === 'mini') main = '미니 T-스핀!';
    else if (clear.lines === 4) main = 'CAMEL DROP!';
    else if (clear.lines === 3) main = '최고예요!';
    else if (clear.lines === 2) main = '잘했어요!';
    else if (clear.lines === 1) main = '좋아요!';
    if (main) lines.push([main, clear.lines >= 4 || clear.spin === 'full' ? 1.2 : 1]);
    if (clear.perfectClear) lines.push(['퍼펙트!!', 1.1]);
    if (clear.combo > 0) lines.push([`콤보 ×${clear.combo + 1}`, 0.7]);
    if (clear.points > 0) lines.push([`+${clear.points.toLocaleString('ko-KR')}`, 0.6]);
    if (!lines.length) return;
    let colors = [0xff8fc7, 0xff9f45];
    if (clear.lines >= 4) colors = [0x5ce1e6, 0xc77dff];
    else if (clear.spin !== 'none') colors = [0xc77dff, 0xff8fc7];
    this.showPopup(lines, colors, 0.45, 0);
  }

  /** Bubbly text that pops in, floats up and fades. `at` is a fraction of board height from the bottom. */
  showPopup(lines, colors, at, delay) {
    const base = Math.max(16, this.cell * 1.1);
    const items = lines.map(([text, scale]) => ({ text, size: base * scale }));
    const total = items.reduce((sum, it) => sum + it.size * 1.25, 0);
    this.popups.push({
      t: -delay, life: 1.2, items, colors, total,
      cx: this.ox + this.bw / 2,
      cy: this.oy + this.bh * (1 - at),
      rise: this.reduceMotion ? 0 : this.cell * 1.5,
    });
  }

  drawPopup(ctx, p) {
    const t = p.t;
    if (t < 0) return;
    let scale, alpha, dy = 0;
    if (t < 0.14) { const k = easeOut(t / 0.14); scale = 0.3 + 0.8 * k; alpha = clamp01(t / 0.12); }
    else if (t < 0.22) { scale = 1.1 - 0.1 * ((t - 0.14) / 0.08); alpha = 1; }
    else if (t < 0.67) { scale = 1; alpha = 1; }
    else { const k = clamp01((t - 0.67) / 0.5); scale = 1; alpha = 1 - k; dy = -p.rise * k; }

    // Shrink long lines so they stay inside the board.
    if (p.fit === undefined) {
      let widest = 0;
      for (const it of p.items) {
        ctx.font = `900 ${it.size}px ${FONT}`;
        widest = Math.max(widest, ctx.measureText(it.text).width + it.size * 0.3);
      }
      p.fit = Math.min(1, (this.bw * 0.86) / widest);
    }
    scale *= p.fit;

    ctx.save();
    ctx.globalAlpha = alpha;
    ctx.translate(p.cx, p.cy + dy);
    ctx.scale(scale, scale);
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.lineJoin = 'round';
    let y = -p.total / 2;
    for (const it of p.items) {
      const h = it.size * 1.25;
      const ly = y + h / 2;
      ctx.font = `900 ${it.size}px ${FONT}`;
      ctx.shadowColor = 'rgba(255,143,199,0.6)';
      ctx.shadowBlur = it.size * 0.25;
      ctx.shadowOffsetY = it.size * 0.08;
      ctx.strokeStyle = '#2A1545';
      ctx.lineWidth = it.size * 0.22;
      ctx.strokeText(it.text, 0, ly);
      ctx.shadowColor = 'transparent';
      const g = ctx.createLinearGradient(0, ly - it.size / 2, 0, ly + it.size / 2);
      g.addColorStop(0, '#ffffff');
      g.addColorStop(0.45, css(p.colors[0]));
      g.addColorStop(1, css(p.colors[1]));
      ctx.fillStyle = g;
      ctx.fillText(it.text, 0, ly);
      y += h * 0.9;
    }
    ctx.restore();
  }

  // MARK: Frame

  render(game, dt) {
    if (!this.cell) return;
    const ctx = this.ctx;
    const dpr = this.dpr;
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, this.canvas.width, this.canvas.height);

    if (this.shakeTime >= 0) this.shakeTime += dt;
    const [sx, sy] = this.shakeOffset();
    ctx.setTransform(dpr, 0, 0, dpr, sx * dpr, sy * dpr);
    ctx.drawImage(this.background, 0, 0, this.w, this.h);

    // Effects under the pieces (trails).
    for (const e of this.effects) e.t += dt;
    this.effects = this.effects.filter((e) => e.t < e.life);
    for (const e of this.effects) if (e.z < 2) e.draw(ctx, e.t);

    const cell = this.cell;
    const px = this.spritePx;
    const board = game.board;
    for (let row = 0; row < VISIBLE_ROWS; row++) {
      for (let x = 0; x < WIDTH; x++) {
        const type = board.cells[row + HIDDEN_ROWS][x];
        if (type) ctx.drawImage(blockSprite(type, px), this.ox + x * cell, this.oy + row * cell, cell, cell);
      }
    }
    if (settings.ghostPiece && game.active) {
      const ghost = game.ghost;
      for (const [x, y] of pieceCells(ghost)) {
        if (y < HIDDEN_ROWS || board.at(x, y)) continue;
        ctx.drawImage(ghostSprite(ghost.type, px), this.ox + x * cell, this.oy + (y - HIDDEN_ROWS) * cell, cell, cell);
      }
    }
    if (game.active) {
      // Slide smoothly between rows instead of jumping a whole cell at each gravity step.
      const fall = game.fallProgress * cell;
      for (const [x, y] of pieceCells(game.active)) {
        if (y < HIDDEN_ROWS) continue;
        ctx.drawImage(blockSprite(game.active.type, px), this.ox + x * cell, this.oy + (y - HIDDEN_ROWS) * cell + fall, cell, cell);
      }
    }

    for (const e of this.effects) if (e.z >= 2) e.draw(ctx, e.t);

    // Popups stay still while the board shakes.
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    for (const p of this.popups) p.t += dt;
    this.popups = this.popups.filter((p) => p.t < p.life);
    for (const p of this.popups) this.drawPopup(ctx, p);
  }
}
