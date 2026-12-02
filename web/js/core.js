// Game engine, ported from GameCore (Swift). No UI or timing dependencies:
// the host calls apply(action) for input and update(dt) once per frame.

export const WIDTH = 10;
export const VISIBLE_ROWS = 20;
export const HIDDEN_ROWS = 2;
export const HEIGHT = VISIBLE_ROWS + HIDDEN_ROWS;

export const TYPES = ['i', 'o', 't', 's', 'z', 'j', 'l'];

const SPAWN_CELLS = {
  i: [[0, 1], [1, 1], [2, 1], [3, 1]],
  o: [[0, 0], [1, 0], [0, 1], [1, 1]],
  t: [[1, 0], [0, 1], [1, 1], [2, 1]],
  s: [[1, 0], [2, 0], [0, 1], [1, 1]],
  z: [[0, 0], [1, 0], [1, 1], [2, 1]],
  j: [[0, 0], [0, 1], [1, 1], [2, 1]],
  l: [[2, 0], [0, 1], [1, 1], [2, 1]],
};

const boxSize = (type) => (type === 'i' ? 4 : type === 'o' ? 2 : 3);
const spawnColumn = (type) => (type === 'o' ? 4 : 3);

// Every rotation state: each is the previous one turned 90° clockwise inside the box.
const CELL_TABLE = Object.fromEntries(TYPES.map((type) => {
  const n = boxSize(type);
  const states = [SPAWN_CELLS[type]];
  for (let r = 1; r < 4; r++) states.push(states[r - 1].map(([x, y]) => [n - 1 - y, x]));
  return [type, states];
}));

export function shapeCells(type, rotation = 0) {
  return CELL_TABLE[type][rotation];
}

// Wall kicks, written with y up and flipped to the board's y-down coordinates.
const KICKS_JLSTZ = {
  '01': [[0, 0], [-1, 0], [-1, 1], [0, -2], [-1, -2]],
  '10': [[0, 0], [1, 0], [1, -1], [0, 2], [1, 2]],
  '12': [[0, 0], [1, 0], [1, -1], [0, 2], [1, 2]],
  '21': [[0, 0], [-1, 0], [-1, 1], [0, -2], [-1, -2]],
  '23': [[0, 0], [1, 0], [1, 1], [0, -2], [1, -2]],
  '32': [[0, 0], [-1, 0], [-1, -1], [0, 2], [-1, 2]],
  '30': [[0, 0], [-1, 0], [-1, -1], [0, 2], [-1, 2]],
  '03': [[0, 0], [1, 0], [1, 1], [0, -2], [1, -2]],
};
const KICKS_I = {
  '01': [[0, 0], [-2, 0], [1, 0], [-2, -1], [1, 2]],
  '10': [[0, 0], [2, 0], [-1, 0], [2, 1], [-1, -2]],
  '12': [[0, 0], [-1, 0], [2, 0], [-1, 2], [2, -1]],
  '21': [[0, 0], [1, 0], [-2, 0], [1, -2], [-2, 1]],
  '23': [[0, 0], [2, 0], [-1, 0], [2, 1], [-1, -2]],
  '32': [[0, 0], [-2, 0], [1, 0], [-2, -1], [1, 2]],
  '30': [[0, 0], [1, 0], [-2, 0], [1, -2], [-2, 1]],
  '03': [[0, 0], [-1, 0], [2, 0], [-1, 2], [2, -1]],
};

function kickOffsets(type, from, to) {
  if (type === 'o') return [[0, 0]];
  const table = type === 'i' ? KICKS_I : KICKS_JLSTZ;
  return (table[`${from}${to}`] ?? [[0, 0]]).map(([x, y]) => [x, -y]);
}

// MARK: Pieces and board

export function pieceCells(p) {
  return shapeCells(p.type, p.rotation).map(([x, y]) => [x + p.x, y + p.y]);
}

const moved = (p, dx = 0, dy = 0) => ({ ...p, x: p.x + dx, y: p.y + dy });

export class Board {
  constructor() {
    this.cells = Array.from({ length: HEIGHT }, () => Array(WIDTH).fill(null));
  }

  /** Builds a board from text rows (bottom rows last); `.` is empty, letters are shapes. */
  static fromRows(rows) {
    const b = new Board();
    const start = HEIGHT - rows.length;
    rows.forEach((row, i) => {
      [...row].forEach((ch, x) => {
        if (x < WIDTH && ch !== '.') b.cells[start + i][x] = TYPES.includes(ch.toLowerCase()) ? ch.toLowerCase() : 'i';
      });
    });
    return b;
  }

  static contains(x, y) {
    return x >= 0 && x < WIDTH && y >= 0 && y < HEIGHT;
  }

  at(x, y) {
    return Board.contains(x, y) ? this.cells[y][x] : null;
  }

  /** Out of bounds counts as occupied, so walls and the floor block movement. */
  isBlocked(x, y) {
    return !Board.contains(x, y) || this.cells[y][x] !== null;
  }

  fits(piece) {
    return pieceCells(piece).every(([x, y]) => !this.isBlocked(x, y));
  }

  place(piece) {
    for (const [x, y] of pieceCells(piece)) {
      if (Board.contains(x, y)) this.cells[y][x] = piece.type;
    }
  }

  /** Removes full rows and returns their indices (top to bottom, before removal). */
  clearFullRows() {
    const full = [];
    this.cells.forEach((row, y) => { if (row.every((c) => c !== null)) full.push(y); });
    if (!full.length) return [];
    const kept = this.cells.filter((_, y) => !full.includes(y));
    this.cells = [...full.map(() => Array(WIDTH).fill(null)), ...kept];
    return full;
  }

  get isEmpty() {
    return this.cells.every((row) => row.every((c) => c === null));
  }

  clone() {
    const b = new Board();
    b.cells = this.cells.map((row) => row.slice());
    return b;
  }
}

// MARK: Randomizer

/** 7-bag: deals all seven shapes in a shuffled order, then reshuffles. */
class BagRandomizer {
  constructor(seed) {
    this.state = seed >>> 0;
    this.bag = [];
  }

  random() {
    // mulberry32
    this.state = (this.state + 0x6d2b79f5) >>> 0;
    let t = this.state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  }

  next() {
    if (!this.bag.length) {
      this.bag = TYPES.slice();
      for (let i = this.bag.length - 1; i > 0; i--) {
        const j = Math.floor(this.random() * (i + 1));
        [this.bag[i], this.bag[j]] = [this.bag[j], this.bag[i]];
      }
    }
    return this.bag.shift();
  }
}

// MARK: Scoring

function basePoints(lines, spin) {
  const n = Math.min(lines, 4);
  if (spin === 'mini') return [100, 200, 400, 400, 400][n];
  if (spin === 'full') return [400, 800, 1200, 1600, 1600][n];
  return [0, 100, 300, 500, 800][n];
}

const perfectClearPoints = (lines) => [0, 800, 1200, 1800, 2000][Math.min(lines, 4)];
const SOFT_DROP_PER_CELL = 1;
const HARD_DROP_PER_CELL = 2;

/** Seconds a piece takes to fall one row at the given level (standard curve). */
export function gravityInterval(level) {
  const l = Math.max(1, Math.min(level, 20)) - 1;
  return Math.pow(0.8 - l * 0.007, l);
}

export const isDifficult = (clear) => clear.lines === 4 || (clear.spin !== 'none' && clear.lines > 0);

// MARK: Modes

export const MODES = {
  marathon: { kind: 'marathon' },
  sprint: { kind: 'sprint', lines: 40 },
  ultra: { kind: 'ultra', seconds: 120 },
};

// MARK: Game

export class Game {
  constructor({ mode = MODES.marathon, startLevel = 1, seed = (Math.random() * 2 ** 32) >>> 0 } = {}) {
    this.config = {
      mode, startLevel, previewCount: 5, lockDelay: 0.5, maxLockResets: 15, softDropFactor: 20,
    };
    this.board = new Board();
    this.active = null;
    this.holdPiece = null;
    this.canHold = true;
    this.status = 'playing'; // playing | paused | gameOver | finished
    this.score = 0;
    this.lines = 0;
    this.level = Math.max(1, startLevel);
    this.elapsed = 0;
    this.combo = -1;
    this.backToBack = false;
    this.events = [];
    this.isSoftDropping = false;

    this.randomizer = new BagRandomizer(seed);
    this.queue = [];
    this.gravityTimer = 0;
    this.lockTimer = 0;
    this.lockResets = 0;
    this.lowestRow = 0;
    this.lastMoveWasRotation = false;
    this.lastKickIndex = 0;

    this.refillQueue();
    this.spawnNext();
  }

  // Queries

  get nextPieces() {
    return this.queue.slice(0, this.config.previewCount);
  }

  get ghost() {
    if (!this.active) return null;
    let p = this.active;
    while (this.board.fits(moved(p, 0, 1))) p = moved(p, 0, 1);
    return p;
  }

  get isOnGround() {
    return !!this.active && !this.board.fits(moved(this.active, 0, 1));
  }

  /** How far (0..1) the active piece has fallen toward the next row; only for drawing. */
  get fallProgress() {
    if (this.status !== 'playing' || !this.active || this.isOnGround) return 0;
    const base = gravityInterval(this.level);
    const interval = this.isSoftDropping ? base / this.config.softDropFactor : base;
    return Math.min(this.gravityTimer / interval, 1);
  }

  drainEvents() {
    const e = this.events;
    this.events = [];
    return e;
  }

  // Control

  pause() { if (this.status === 'playing') this.status = 'paused'; }
  resume() { if (this.status === 'paused') this.status = 'playing'; }

  /** Applies one input. Returns false when it had no effect. */
  apply(action) {
    if (this.status !== 'playing' || !this.active) return false;
    switch (action) {
      case 'moveLeft': return this.shift(-1);
      case 'moveRight': return this.shift(1);
      case 'rotateCW': return this.rotate(true);
      case 'rotateCCW': return this.rotate(false);
      case 'hardDrop': this.hardDrop(); return true;
      case 'hold': return this.hold();
      default: return false;
    }
  }

  /** Advances time: gravity, soft drop, lock delay and timed goals. */
  update(dt) {
    if (this.status !== 'playing' || !(dt > 0)) return;
    this.elapsed += dt;

    const mode = this.config.mode;
    if (mode.kind === 'ultra' && this.elapsed >= mode.seconds) {
      this.finish();
      return;
    }
    if (!this.active) return;

    const base = gravityInterval(this.level);
    const interval = this.isSoftDropping ? base / this.config.softDropFactor : base;
    this.gravityTimer += dt;
    while (this.gravityTimer >= interval) {
      this.gravityTimer -= interval;
      if (!this.stepDown()) { this.gravityTimer = 0; break; }
      if (this.isSoftDropping) {
        this.score += SOFT_DROP_PER_CELL;
        this.events.push({ kind: 'softDropped' });
      }
    }

    if (this.isOnGround) {
      this.lockTimer += dt;
      if (this.lockTimer >= this.config.lockDelay) this.lock();
    }
  }

  // Movement

  shift(dx) {
    const p = this.active;
    if (!p || !this.board.fits(moved(p, dx))) return false;
    this.active = moved(p, dx);
    this.lastMoveWasRotation = false;
    this.didMoveOrRotate();
    this.events.push({ kind: 'moved' });
    return true;
  }

  rotate(clockwise) {
    const p = this.active;
    if (!p) return false;
    const target = (p.rotation + (clockwise ? 1 : 3)) % 4;
    const offsets = kickOffsets(p.type, p.rotation, target);
    for (let index = 0; index < offsets.length; index++) {
      const [ox, oy] = offsets[index];
      const candidate = { ...p, rotation: target, x: p.x + ox, y: p.y + oy };
      if (this.board.fits(candidate)) {
        this.active = candidate;
        this.lastMoveWasRotation = true;
        this.lastKickIndex = index;
        this.didMoveOrRotate();
        this.events.push({ kind: 'rotated' });
        return true;
      }
    }
    return false;
  }

  stepDown() {
    const p = this.active;
    if (!p || !this.board.fits(moved(p, 0, 1))) return false;
    this.active = moved(p, 0, 1);
    this.lastMoveWasRotation = false;
    this.lockTimer = 0;
    this.trackLowestRow();
    return true;
  }

  hardDrop() {
    let distance = 0;
    while (this.stepDown()) distance++;
    this.score += distance * HARD_DROP_PER_CELL;
    this.events.push({ kind: 'hardDropped', distance });
    this.lock();
  }

  hold() {
    if (!this.canHold || !this.active) return false;
    const current = this.active.type;
    const previous = this.holdPiece;
    this.holdPiece = current;
    this.canHold = false;
    this.events.push({ kind: 'held', type: current });
    if (previous) this.spawn(previous); else this.spawnNext();
    return true;
  }

  /** Lock-delay reset: a successful move on the ground restarts the timer, up to a limit. */
  didMoveOrRotate() {
    this.trackLowestRow();
    if ((this.isOnGround || this.lockTimer > 0) && this.lockResets < this.config.maxLockResets) {
      this.lockResets++;
      this.lockTimer = 0;
    }
  }

  /** Reaching a new lowest row gives the piece a fresh set of lock resets. */
  trackLowestRow() {
    if (!this.active) return;
    const bottom = Math.max(...pieceCells(this.active).map(([, y]) => y));
    if (bottom > this.lowestRow) {
      this.lowestRow = bottom;
      this.lockResets = 0;
    }
  }

  // Spawning and locking

  refillQueue() {
    while (this.queue.length < Math.max(this.config.previewCount, 1) + 1) {
      this.queue.push(this.randomizer.next());
    }
  }

  spawnNext() {
    const type = this.queue.shift();
    this.refillQueue();
    this.spawn(type);
  }

  spawn(type) {
    let piece = { type, rotation: 0, x: spawnColumn(type), y: 0 };
    if (!this.board.fits(piece)) {
      this.active = null;
      this.endGame();
      return;
    }
    // Drop one row right away when there is room, so the piece shows at the top edge.
    if (this.board.fits(moved(piece, 0, 1))) piece = moved(piece, 0, 1);
    this.active = piece;
    this.gravityTimer = 0;
    this.lockTimer = 0;
    this.lockResets = 0;
    this.lowestRow = Math.max(...pieceCells(piece).map(([, y]) => y));
    this.lastMoveWasRotation = false;
    this.lastKickIndex = 0;
    this.events.push({ kind: 'spawned', type });
  }

  lock() {
    const p = this.active;
    if (!p) return;
    const spin = this.detectSpin(p);
    const cells = pieceCells(p);
    this.board.place(p);
    this.active = null;
    this.events.push({ kind: 'locked', type: p.type, cells });

    // Lock out: the whole piece came to rest above the visible field.
    if (cells.every(([, y]) => y < HIDDEN_ROWS)) {
      this.endGame();
      return;
    }

    const rows = this.board.clearFullRows();
    this.scoreLock(rows.length, spin, rows);
    if (this.status !== 'playing') return;

    this.canHold = true;
    this.spawnNext();
  }

  scoreLock(cleared, spin, rows) {
    this.combo = cleared > 0 ? this.combo + 1 : -1;
    if (cleared === 0 && spin === 'none') return;

    const level = this.level;
    const clear = {
      lines: cleared, spin, combo: Math.max(this.combo, 0), backToBack: false, perfectClear: false, points: 0,
    };
    let points = basePoints(cleared, spin) * level;

    if (cleared > 0) {
      if (isDifficult(clear)) {
        if (this.backToBack) {
          points = Math.floor((points * 3) / 2);
          clear.backToBack = true;
        }
        this.backToBack = true;
      } else {
        this.backToBack = false;
      }
      if (this.combo > 0) points += 50 * this.combo * level;
      if (this.board.isEmpty) {
        clear.perfectClear = true;
        points += perfectClearPoints(cleared) * level;
      }
    }

    clear.points = points;
    this.score += points;
    this.events.push({ kind: 'cleared', clear, rows });

    if (cleared === 0) return;
    this.lines += cleared;
    const mode = this.config.mode;
    const newLevel = Math.max(1, this.config.startLevel) + Math.floor(this.lines / 10);
    if (mode.kind === 'marathon' && newLevel > this.level) {
      this.level = newLevel;
      this.events.push({ kind: 'levelUp', level: newLevel });
    }
    if (mode.kind === 'sprint' && this.lines >= mode.lines) this.finish();
  }

  /** T-spin: last action was a rotation and three of the four corners around the T are filled. */
  detectSpin(p) {
    if (p.type !== 't' || !this.lastMoveWasRotation) return 'none';
    const filled = [[0, 0], [2, 0], [2, 2], [0, 2]].map(([x, y]) => this.board.isBlocked(x + p.x, y + p.y));
    if (filled.filter(Boolean).length < 3) return 'none';
    const front = [[0, 1], [1, 2], [2, 3], [3, 0]][p.rotation];
    if ((filled[front[0]] && filled[front[1]]) || this.lastKickIndex === 4) return 'full';
    return 'mini';
  }

  endGame() {
    this.status = 'gameOver';
    this.events.push({ kind: 'gameOver' });
  }

  finish() {
    this.status = 'finished';
    this.active = null;
    this.events.push({ kind: 'finished' });
  }
}

// MARK: Auto repeat

/** Turns a held left/right input into repeated moves (DAS / ARR). */
export class AutoRepeat {
  constructor(delay = 0.167, rate = 0.033) {
    this.delay = delay;
    this.rate = rate;
    this.direction = null;
    this.held = 0;
    this.repeatTimer = 0;
  }

  press(direction) {
    this.direction = direction;
    this.held = 0;
    this.repeatTimer = 0;
  }

  release(direction) {
    if (this.direction === direction) this.direction = null;
  }

  /** Returns how many extra moves to perform this frame. */
  update(dt) {
    if (!this.direction) return 0;
    const before = this.held;
    this.held += dt;
    if (this.held < this.delay) return 0;
    if (this.rate <= 0) return WIDTH;
    this.repeatTimer += before < this.delay ? this.held - this.delay : dt;
    let moves = before < this.delay ? 1 : 0;
    while (this.repeatTimer >= this.rate) {
      this.repeatTimer -= this.rate;
      moves++;
    }
    return moves;
  }
}
