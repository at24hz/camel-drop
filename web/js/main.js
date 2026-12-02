// App shell: screens, layouts, HUD, input and the frame loop. Ported from GameController.swift,
// GameScreen.swift, Layouts.swift, TitleScreen.swift and SettingsView.swift.
import { Game, Board, MODES, AutoRepeat, shapeCells, HIDDEN_ROWS } from './core.js';
import { BoardView, fitCell, boardFrame } from './board.js';
import { drawDesert, drawCamel, drawMiniPiece, clearSpriteCaches, shaded } from './art.js';
import { settings, MODE_INFO, Records, clock } from './settings.js';
import { sound } from './sound.js';
import { buildLayout, chooseMode, watchPosture, postureSupported, posture, BOOK_ICON, BIG_ICON } from './layout.js';

const $ = (id) => document.getElementById(id);
const dprOf = () => window.devicePixelRatio || 1;

const canVibrate = typeof navigator.vibrate === 'function';
const haptics = (pattern) => { if (canVibrate && settings.haptics) navigator.vibrate(pattern); };

const PAUSE_SVG = '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="6" y="5" width="4" height="14" rx="1.5" fill="currentColor"/><rect x="14" y="5" width="4" height="14" rx="1.5" fill="currentColor"/></svg>';
const PLAY_SVG = '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M7 4.5v15a1 1 0 0 0 1.5.86l12.5-7.5a1 1 0 0 0 0-1.72L8.5 3.64A1 1 0 0 0 7 4.5z"/></svg>';

// MARK: State

let game = null;
let modeKey = 'marathon';
let result = null;
let screen = 'title';
const autoRepeat = new AutoRepeat();
let heldDirection = null;
const boardView = new BoardView($('board'));
let hudKey = '';
let lastOverlayKey = '';

/** Current screen arrangement and its elements. */
let layoutMode = null;
let refs = {};
/** Mini-piece cell size (CSS px) for the hold and next previews in this layout. */
let previewCell = 11;
/**
 * Set by the fold button: 'fold' (use the half-open layouts) or 'big' (a big board even though
 * the device is half open). Cleared when the screen size really changes (fully folded or opened).
 */
let foldChoice = null;
let foldSize = null;
/** Until then the mascot looks happy after a line clear. */
let celebrateUntil = 0;
let mascotKey = '';
/** Direction of the latest sideways move (-1 / +1); the camel looks that way until `lookUntil`. */
let lastMoveDir = 0;
let lookDir = 0;
let lookUntil = 0;
const reducedMotion = () => window.matchMedia('(prefers-reduced-motion: reduce)').matches;

// MARK: Title

const CARD_COLORS = { marathon: [0xff8fc7, 0xc77dff], sprint: [0x5ce1e6, 0x4d96ff], ultra: [0xffd93d, 0xff9f45] };
const hex = (n) => `#${n.toString(16).padStart(6, '0')}`;

function buildTitle() {
  const cards = $('mode-cards');
  cards.innerHTML = '';
  for (const key of ['marathon', 'sprint', 'ultra']) {
    const info = MODE_INFO[key];
    const [a, b] = CARD_COLORS[key];
    const best = Records.best(key);
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'mode-card';
    button.style.background = `linear-gradient(135deg, ${hex(a)}, ${hex(b)})`;
    button.style.boxShadow = `0 5px 0 ${shaded(b, -0.35)}`;
    button.setAttribute('aria-label', `${info.title}. ${info.blurb}`);
    button.innerHTML = `
      <span class="text">
        <span class="name">${info.title}</span>
        <span class="blurb">${info.blurb}</span>
        ${best !== null ? `<span class="best">최고 ${Records.format(best, key)}</span>` : ''}
      </span>
      <span class="play">${PLAY_SVG}</span>`;
    button.addEventListener('click', () => {
      sound.play('tap');
      startGame(key);
    });
    cards.appendChild(button);
  }
  const wide = window.innerWidth > window.innerHeight * 1.2 && window.innerWidth > 700;
  $('mode-cards').classList.toggle('row', wide);
  drawCamel($('title-camel'), wide ? 96 : 110, 'happy');
}

function showScreen(name) {
  screen = name;
  $('title').classList.toggle('hidden', name !== 'title');
  $('game').classList.toggle('hidden', name !== 'game');
  if (name === 'title') {
    hideOverlay();
    buildTitle();
  } else {
    layoutMode = null; // rebuild for the current size
    layout();
  }
  syncBackGuard();
}

// MARK: Back button
// Android's back button (and back gesture) would close the installed app mid-game. While a game
// or the settings sheet is on screen, one extra history entry catches it instead: back closes
// settings, pauses a running game, and from a paused or finished game goes to the menu.

let ignoreNextPop = false;

function syncBackGuard() {
  const wanted = screen === 'game' || !$('settings').classList.contains('hidden');
  const present = !!(history.state && history.state.camelGuard);
  if (wanted && !present) {
    history.pushState({ camelGuard: true }, '');
  } else if (!wanted && present) {
    // Left by an on-screen button; drop the extra entry so back exits the app as usual.
    ignoreNextPop = true;
    history.back();
  }
}

function onBack() {
  if (ignoreNextPop) { ignoreNextPop = false; return; }
  if (!$('settings').classList.contains('hidden')) {
    closeSettings();
  } else if (screen === 'game' && game && game.status === 'playing') {
    pauseGame();
    syncBackGuard();
  } else if (screen === 'game') {
    game = null;
    showScreen('title');
  }
}

// MARK: Game control

function startGame(key) {
  modeKey = key;
  game = new Game({ mode: MODES[key], startLevel: key === 'marathon' ? settings.startLevel : 1 });
  // Demo board for checking clear effects: open the page with #demo.
  if (location.hash === '#demo') {
    game.board = Board.fromRows(['ZZSSOOTTJ.', 'LLSSOOTJJ.', 'LIIZZTTJL.', 'IJJOOLLSS.']);
    game.active = null;
    game.spawn('i');
    game.drainEvents();
  }
  result = null;
  heldDirection = null;
  hudKey = '';
  mascotKey = '';
  celebrateUntil = 0;
  boardView.effects = [];
  boardView.popups = [];
  boardView.boardBefore = null;
  showScreen('game');
  publish();
}

function perform(action) {
  if (!game) return;
  if (action === 'moveLeft') lastMoveDir = -1;
  if (action === 'moveRight') lastMoveDir = 1;
  game.apply(action);
  publish();
}

function setSoftDrop(on) {
  if (game) game.isSoftDropping = on;
}

function pressDirection(direction) {
  autoRepeat.delay = settings.moveDelay;
  autoRepeat.rate = settings.moveRepeat;
  heldDirection = direction;
  autoRepeat.press(direction);
  perform(direction === 'left' ? 'moveLeft' : 'moveRight');
}

function releaseDirection(direction) {
  autoRepeat.release(direction);
  if (heldDirection === direction) heldDirection = null;
}

/** Releases held inputs, e.g. when the layout changes and the touches that held them are gone. */
function releaseAll() {
  heldDirection = null;
  if (game) game.isSoftDropping = false;
  touch.id = null;
  for (const b of document.querySelectorAll('.pad-btn.pressed')) b.classList.remove('pressed');
}

function togglePause() {
  if (!game) return;
  if (game.status === 'playing') game.pause(); else game.resume();
  publish();
}

function pauseGame() {
  if (!game || game.status !== 'playing') return;
  game.pause();
  releaseAll();
  publish();
}

function tick(dt) {
  if (game.status !== 'playing') return;
  if (heldDirection) {
    const action = heldDirection === 'left' ? 'moveLeft' : 'moveRight';
    lastMoveDir = heldDirection === 'left' ? -1 : 1;
    const n = autoRepeat.update(dt);
    for (let i = 0; i < n; i++) if (!game.apply(action)) break;
  }
  game.update(dt);
  publish();
}

function publish() {
  if (!game) return;
  const events = game.drainEvents();
  if (events.length) {
    boardView.handle(events, game, sound, haptics);
    if (events.some((e) => e.kind === 'cleared' && e.clear.lines > 0)) cheer();
    const reaction = strongestReaction(events);
    if (reaction) react(reaction);
  }
  // The board changes only when something happened (a lock), so copy it then, not every frame.
  // Clear effects read this copy to color the rows that were just removed.
  if (events.length || !boardView.boardBefore) boardView.boardBefore = game.board.clone();
  updateHUD();
  if (!result && (game.status === 'gameOver' || game.status === 'finished')) finishRun();
  updateMascot();
  updateOverlay();
}

/** Records the run as a local best. */
function finishRun() {
  let value = null;
  if (modeKey === 'sprint') value = game.status === 'finished' ? game.elapsed : null;
  else value = game.score;
  let isNewBest = false;
  if (value !== null && value > 0) isNewBest = Records.submit(value, modeKey);
  result = { value, isNewBest, best: Records.best(modeKey) };
}

// MARK: Layouts

function contentBox(el) {
  const s = getComputedStyle(el);
  return [
    el.clientWidth - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight),
    el.clientHeight - parseFloat(s.paddingTop) - parseFloat(s.paddingBottom),
  ];
}

const px = (n) => `${Math.floor(n)}px`;

function buildGame(mode) {
  layoutMode = mode;
  // Park the board canvas outside #game so rebuilding the layout does not destroy it.
  document.body.appendChild(boardView.canvas);
  refs = buildLayout($('game'), mode);
  refs.boardArea.appendChild(boardView.canvas);
  refs.pause.addEventListener('click', togglePause);
  // The laptop board is limited by the height of the upright half: trim the top and bottom padding.
  $('game').classList.toggle('tight', mode === 'laptop' || mode === 'laptopbig');
  if (refs.fold && !foldButtonWanted(mode, contentBox($('game'))[0])) {
    refs.fold.remove();
    refs.fold = null;
  }
  if (refs.fold) {
    const half = mode === 'tabletop' || mode === 'laptop';
    // In a half-open layout the button offers a big board; on a big board while still
    // half open it offers the button pad back; otherwise it is the manual fold switch.
    const backToPad = !half && (foldChoice === 'big' || posture() === 'partiallyOpen');
    refs.fold.classList.toggle('pill', half || backToPad);
    refs.fold.innerHTML = half ? `${BIG_ICON}<span>크게</span>` : backToPad ? `${BOOK_ICON}<span>패드</span>` : BOOK_ICON;
    refs.fold.setAttribute('aria-pressed', String(half));
    refs.fold.setAttribute('aria-label', half ? '보드 크게 보기' : backToPad ? '버튼 패드 화면으로' : '반쯤 접은 화면으로 바꾸기');
    refs.fold.addEventListener('click', toggleFold);
  }
  if (refs.pad) bindPad(refs.pad);
  if (refs.mascot) {
    refs.mascot.addEventListener('animationend', (e) => {
      if (e.animationName.startsWith('r-')) refs.mascot.removeAttribute('data-react');
    });
  }
  hudKey = '';
  mascotKey = '';
}

/**
 * A tall layout can still be half folded when it is a rotated, unfolded screen (laptop posture).
 * Only narrow screens (folded Duo, regular iPhones) cannot fold, so they get no fold button.
 */
function foldButtonWanted(mode, width) {
  return !(mode === 'compact' && width < 560 && foldChoice !== 'big' && posture() !== 'partiallyOpen');
}

/** Sizes everything for the current layout, the way Layouts.swift does. */
function sizeGame() {
  const [W, H] = contentBox($('game'));
  const mode = layoutMode;

  if (mode === 'compact') {
    previewCell = 11;
    // Take the camel out of the flow first so it does not eat into the board's room.
    const m = refs.mascot;
    refs.boardArea.appendChild(m);
    m.classList.add('beside');
    boardView.layout(refs.boardArea.clientWidth, refs.boardArea.clientHeight);
    const margin = (refs.boardArea.clientWidth - boardView.w) / 2;
    const beside = margin - 4 >= 56;
    if (beside) {
      m.style.right = px(Math.max(0, (margin - Math.min(margin - 4, 110)) / 2));
      m.dataset.size = Math.round(Math.min(margin - 4, 110));
    } else {
      refs.scoreBox.before(m);
      m.classList.remove('beside');
      m.style.right = '';
      m.dataset.size = 70;
    }
    $('game').classList.toggle('narrow-hud', !beside);
    // The header grows to fit the bigger camel, so the board gets measured again.
    if (!beside) boardView.layout(refs.boardArea.clientWidth, refs.boardArea.clientHeight);
    return;
  }

  if (mode === 'laptopbig') {
    // Big board over the fold, slim one-row pad along the bottom edge.
    const padH = 64, spacing = 8, minSide = 92;
    const cell = fitCell(W - (minSide + spacing) * 2, H - padH - spacing);
    const [bw, bh] = boardFrame(cell);
    const side = (W - bw) / 2 - spacing;
    previewCell = Math.floor(Math.min(cell * 0.4, 14));
    boardView.setCell(cell);
    $('game').style.setProperty('--slim-h', px(padH));
    for (const s of [refs.sideL, refs.sideR]) { s.style.width = px(side); s.style.height = px(bh); }
    sizeColumn(refs.hold, 1);
    sizeColumn(refs.next, 4);
    refs.mascot.dataset.size = Math.round(Math.min(side * 0.95, 96));
    return;
  }

  if (mode === 'wide') {
    const spacing = 16, minSide = 130;
    const cell = fitCell(W - (minSide + spacing) * 2, H);
    const [bw, bh] = boardFrame(cell);
    const side = Math.min(220, (W - bw) / 2 - spacing);
    previewCell = Math.floor(Math.min(cell * 0.6, 18));
    boardView.setCell(cell);
    for (const s of [refs.sideL, refs.sideR]) { s.style.width = px(side); s.style.height = px(bh); }
    sizeColumn(refs.hold, 1);
    sizeColumn(refs.next, 5);
    if (refs.mascot) refs.mascot.dataset.size = Math.round(Math.min(cell * 3.2, side * 0.9));
    return;
  }

  if (mode === 'tabletop') {
    const gutter = 40;
    const page = (W - gutter) / 2;
    const cell = fitCell(page, H);
    previewCell = 13;
    boardView.setCell(cell);
    $('game').style.setProperty('--page', px(page));
    $('game').style.setProperty('--gutter', px(gutter));
    $('game').style.setProperty('--pad', px(Math.min(78, (page - 32) / 3)));
    refs.mascot.dataset.size = 64;
    return;
  }

  // laptop: a thinner fold gutter, since the upright half's height is what limits the board.
  const gutter = 24, spacing = 12, minSide = 110;
  const page = (H - gutter) / 2;
  const cell = fitCell(W - (minSide + spacing) * 2, page);
  const [bw, bh] = boardFrame(cell);
  const side = Math.min(180, (W - bw) / 2 - spacing);
  previewCell = Math.floor(Math.min(cell * 0.6, 15));
  boardView.setCell(cell);
  $('game').style.setProperty('--page', px(page));
  $('game').style.setProperty('--gutter', px(gutter));
  $('game').style.setProperty('--pad', px(Math.min(88, (W - 28) / 3, (page - 80) / 2.8)));
  for (const s of [refs.sideL, refs.sideR]) { s.style.width = px(side); s.style.height = px(bh); }
  sizeColumn(refs.hold, 1);
  sizeColumn(refs.next, 4);
  refs.mascot.dataset.size = Math.round(Math.min(side * 0.9, 110));
}

/** Gives a vertical preview canvas room for `count` pieces. */
function sizeColumn(canvas, count) {
  const c = previewCell;
  const h = count === 1 ? c * 2.4 : c * 2 + (count - 1) * (Math.floor(c * 0.8) * 2 + c * 0.7);
  canvas.style.height = px(h + 4);
}

function layout() {
  drawDesert($('bg'));
  if (screen !== 'game') {
    if (screen === 'title') buildTitle();
    return;
  }
  const [W, H] = contentBox($('game'));
  const mode = chooseMode(W, H, settings.layout, foldChoice);
  // Rebuild on a new layout, and also when the fold button should appear or go away
  // (e.g. a rotated, unfolded Duo folding shut stays 'compact' but loses its fold button).
  const foldChanged = refs.boardArea && !!refs.fold !== foldButtonWanted(mode, W);
  if (mode !== layoutMode || !refs.boardArea || !refs.boardArea.isConnected || foldChanged) {
    releaseAll();
    buildGame(mode);
  }
  sizeGame();
  if (game) {
    updateHUD(true);
    updateMascot(true);
  }
}

/**
 * Fold button. Safari cannot tell a web page that the device is half folded, so the player
 * switches to the book / laptop layout with one tap (which one follows the screen shape).
 */
function toggleFold() {
  if (settings.layout !== 'auto') {
    // A layout picked in Settings wins; tapping the button goes back to automatic.
    settings.layout = 'auto';
    foldChoice = null;
  } else {
    const half = layoutMode === 'tabletop' || layoutMode === 'laptop';
    foldChoice = half ? 'big' : 'fold';
  }
  foldSize = [window.innerWidth, window.innerHeight];
  const before = layoutMode;
  layout();
  if (before !== layoutMode) freezeUntil = performance.now() + 600;
}

/** Keeps the fold setting through a rotation; drops it when the screen size really changes. */
function checkFoldSize() {
  if (!foldChoice || !foldSize) return;
  const [w, h] = [window.innerWidth, window.innerHeight];
  const close = (a, b) => Math.abs(a - b) <= Math.max(a, b) * 0.06;
  const same = close(w, foldSize[0]) && close(h, foldSize[1]);
  const rotated = close(w, foldSize[1]) && close(h, foldSize[0]);
  if (same || rotated) foldSize = [w, h];
  else { foldChoice = null; foldSize = null; }
}

// MARK: HUD

function stats() {
  const mode = game.config.mode;
  if (mode.kind === 'sprint') {
    return [['남은 줄', Math.max(0, mode.lines - game.lines)], ['시간', clock(Math.floor(game.elapsed * 10) / 10, true)]];
  }
  if (mode.kind === 'ultra') return [['시간', clock(mode.seconds - game.elapsed, false)], ['줄', game.lines]];
  return [['레벨', game.level], ['줄', game.lines]];
}

function sizeCanvas(c) {
  const dpr = dprOf();
  const w = Math.round(c.clientWidth * dpr), h = Math.round(c.clientHeight * dpr);
  if (c.width !== w || c.height !== h) { c.width = w; c.height = h; }
  const ctx = c.getContext('2d');
  ctx.setTransform(1, 0, 0, 1, 0, 0);
  ctx.clearRect(0, 0, w, h);
  return ctx;
}

const spoken = (title, pieces) => (pieces.length ? `${title}: ${pieces.map((p) => p.toUpperCase()).join(', ')} 블록` : `${title}: 비어 있음`);

function pieceSize(type, cell) {
  const cells = shapeCells(type);
  const xs = cells.map(([x]) => x), ys = cells.map(([, y]) => y);
  return [(Math.max(...xs) - Math.min(...xs) + 1) * cell, (Math.max(...ys) - Math.min(...ys) + 1) * cell];
}

/** Pieces in a row (compact, tabletop) or a column (wide, laptop), the nearest a little larger. */
function drawPieces(c, pieces, vertical) {
  // Right after the game screen appears the canvas may not have a width yet; draw on the next frame.
  if (!c.clientWidth) { requestAnimationFrame(() => c.clientWidth && drawPieces(c, pieces, vertical)); return; }
  const ctx = sizeCanvas(c);
  const base = previewCell * dprOf();
  const sizes = pieces.map((_, i) => (i === 0 ? base : Math.floor(base * 0.8)));
  const dims = pieces.map((p, i) => pieceSize(p, sizes[i]));
  if (vertical) {
    const gap = base * 0.7;
    const total = dims.reduce((a, d) => a + d[1], 0) + gap * Math.max(0, pieces.length - 1);
    let y = pieces.length === 1 ? (c.height - total) / 2 : base * 0.2;
    if (pieces.length > 1 && total < c.height) y = (c.height - total) / 2;
    pieces.forEach((p, i) => {
      drawMiniPiece(ctx, shapeCells(p), p, sizes[i], c.width / 2, y + dims[i][1] / 2);
      y += dims[i][1] + gap;
    });
  } else {
    const gap = base * 0.9;
    let x = (c.width - dims.reduce((a, d) => a + d[0], 0) - gap * (pieces.length - 1)) / 2;
    pieces.forEach((p, i) => {
      drawMiniPiece(ctx, shapeCells(p), p, sizes[i], x + dims[i][0] / 2, c.height / 2);
      x += dims[i][0] + gap;
    });
  }
}

const isVertical = () => layoutMode === 'wide' || layoutMode === 'laptop' || layoutMode === 'laptopbig';
const nextCount = () => ({ compact: 3, wide: 5, tabletop: 4, laptop: 4, laptopbig: 4 })[layoutMode] ?? 3;

function drawHold() {
  const pieces = game.holdPiece ? [game.holdPiece] : [];
  drawPieces(refs.hold, pieces, isVertical());
  refs.holdBox.classList.toggle('dimmed', !game.canHold);
  refs.hold.setAttribute('aria-label', spoken('보관', pieces));
}

function drawNext() {
  const pieces = game.nextPieces.slice(0, nextCount());
  drawPieces(refs.next, pieces, isVertical());
  refs.next.setAttribute('aria-label', spoken('다음', pieces));
}

function renderStats(list) {
  const el = refs.stats;
  el.textContent = '';
  if (el.classList.contains('chips')) {
    for (const [title, value] of list) {
      const chip = document.createElement('div');
      chip.className = 'chip';
      const t = document.createElement('span');
      t.textContent = title;
      const v = document.createElement('b');
      v.textContent = value;
      chip.append(t, v);
      el.appendChild(chip);
    }
  } else {
    el.textContent = list.map(([t, v]) => `${t} ${v}`).join(' · ');
  }
}

function updateHUD(force = false) {
  if (!refs.score) return;
  const list = stats();
  const statLine = list.map(([t, v]) => `${t} ${v}`).join(' · ');
  const nextKey = game.nextPieces.slice(0, nextCount()).join('');
  const key = [game.score, statLine, game.holdPiece, game.canHold, nextKey, game.status].join('|');
  if (key === hudKey && !force) return;
  const prev = hudKey.split('|');
  hudKey = key;
  refs.score.textContent = game.score.toLocaleString('ko-KR');
  if (force || prev[1] !== statLine) renderStats(list);
  if (force || prev[2] !== String(game.holdPiece) || prev[3] !== String(game.canHold)) drawHold();
  if (force || prev[4] !== nextKey) drawNext();
  const paused = game.status === 'paused';
  if (force || prev[5] !== game.status) {
    refs.pause.innerHTML = paused ? PLAY_SVG : PAUSE_SVG;
    refs.pause.setAttribute('aria-label', paused ? '계속하기' : '일시정지');
  }
}

// MARK: Mascot

/**
 * The camel acts out what happens on the board: it looks toward moves, wiggles on rotations,
 * squashes on hard drops, hops and grins on clears, spins on big clears, gets nervous when the
 * stack is high, naps while paused and gets dizzy on game over. Same rules as the iOS app.
 */
function cheer() {
  celebrateUntil = performance.now() + 1200;
}

/** The most exciting thing among one update's events, as a CSS reaction name. */
function strongestReaction(events) {
  let best = null;
  const offer = (rank, name) => { if (!best || rank > best.rank) best = { rank, name }; };
  for (const e of events) {
    if (e.kind === 'moved') offer(0, lastMoveDir < 0 ? 'move-left' : 'move-right');
    else if (e.kind === 'rotated') offer(1, 'rotate');
    else if (e.kind === 'held') offer(2, 'hold');
    else if (e.kind === 'hardDropped') offer(3, 'drop');
    else if (e.kind === 'cleared' && e.clear.lines > 0) {
      const big = e.clear.lines >= 4 || e.clear.spin !== 'none' || e.clear.perfectClear;
      offer(big ? 6 : 4, big ? 'big' : `clear${e.clear.lines}`);
    } else if (e.kind === 'levelUp') offer(5, 'level');
  }
  return best?.name ?? null;
}

/** Restarts the matching CSS animation (see `.mascot[data-react]` in style.css). */
function react(name) {
  const m = refs.mascot;
  if (!m || reducedMotion()) return;
  if (name.startsWith('move')) {
    lookDir = name === 'move-left' ? -1 : 1;
    lookUntil = performance.now() + 800;
  }
  m.removeAttribute('data-react');
  void m.offsetWidth; // restart the animation
  m.dataset.react = name;
  // animationend may not arrive (hidden tab); never leave the camel stuck in a reaction.
  clearTimeout(reactTimer);
  reactTimer = setTimeout(() => m.removeAttribute('data-react'), 1200);
}
let reactTimer = 0;

/** A locked block sits in the top six visible rows. */
function stackReachesTop() {
  for (let y = HIDDEN_ROWS; y < HIDDEN_ROWS + 6; y++) {
    if (game.board.cells[y].some((c) => c !== null)) return true;
  }
  return false;
}

function updateMascot(force = false) {
  const m = refs.mascot;
  if (!m || !game) return;
  const now = performance.now();
  const danger = game.status === 'playing' && stackReachesTop();
  let mood = 'idle';
  if (game.status === 'paused') mood = 'sleepy';
  else if (game.status === 'gameOver') mood = 'dizzy';
  else if (game.status === 'finished' || now < celebrateUntil) mood = 'happy';
  else if (danger) mood = 'worried';
  const still = reducedMotion();
  const look = !still && now < lookUntil ? lookDir : 0;
  const blink = !still && (mood === 'idle' || mood === 'worried') && now % 3700 < 140;
  const size = Number(m.dataset.size) || 60;
  const key = `${mood}|${size}|${look}|${blink}`;
  m.classList.toggle('shiver', danger && !still);
  if (key === mascotKey && !force) return;
  mascotKey = key;
  drawCamel(m, size, mood, { look, blink });
  m.classList.toggle('breathe', mood !== 'dizzy');
}

// MARK: Overlay

function updateOverlay() {
  if (screen !== 'game' || !game) return;
  const status = game.status;
  const key = `${status}|${result ? 1 : 0}`;
  if (key === lastOverlayKey) return;
  lastOverlayKey = key;
  if (status === 'playing') { hideOverlay(); return; }

  const titles = { paused: '잠깐 쉬는 중', finished: '해냈어요!', gameOver: '앗! 게임 오버' };
  $('overlay-title').textContent = titles[status];
  let mood = 'dizzy';
  if (status === 'paused') mood = 'sleepy';
  else if (status === 'finished' || result?.isNewBest) mood = 'happy';
  drawCamel($('overlay-camel'), 80, mood);

  const box = $('result');
  box.textContent = '';
  if (result) {
    const info = MODE_INFO[modeKey];
    const add = (cls, text) => {
      const el = document.createElement('div');
      el.className = cls;
      el.textContent = text;
      box.appendChild(el);
    };
    if (result.isNewBest) add('badge', '신기록!');
    add('mode', info.title);
    add('value', result.value !== null ? Records.format(result.value, modeKey) : '완주 실패');
    if (result.best !== null && !result.isNewBest) add('best', `최고 ${Records.format(result.best, modeKey)}`);
  }

  const paused = status === 'paused';
  $('btn-resume').classList.toggle('hidden', !paused);
  $('btn-restart').textContent = paused ? '처음부터' : '다시 하기';
  $('btn-settings').classList.toggle('hidden', !paused);
  $('overlay').classList.remove('hidden');
}

function hideOverlay() {
  $('overlay').classList.add('hidden');
  lastOverlayKey = '';
}

// MARK: Settings

function openSettings() {
  for (const input of document.querySelectorAll('[data-setting]')) {
    const key = input.dataset.setting;
    if (input.type === 'checkbox') input.checked = settings[key];
    else input.value = settings[key];
  }
  refreshSettingLabels();
  $('haptics-row').classList.toggle('hidden', !canVibrate);
  $('posture-status').textContent = postureSupported()
    ? '지원됨 (반쯤 접으면 저절로 바뀌어요)'
    : '이 브라우저는 지원 안 함 (책 버튼을 써 주세요)';
  $('settings').classList.remove('hidden');
  $('close-settings').focus({ preventScroll: true });
  syncBackGuard();
}

function refreshSettingLabels() {
  for (const out of document.querySelectorAll('output[data-for]')) {
    out.textContent = `${Math.round(settings[out.dataset.for] * 1000)} ms`;
  }
  $('start-level').textContent = settings.startLevel;
  const [down, up] = document.querySelectorAll('[data-step]');
  down.disabled = settings.startLevel <= 1;
  up.disabled = settings.startLevel >= 15;
}

function closeSettings() {
  $('settings').classList.add('hidden');
  if (screen === 'title') buildTitle();
  syncBackGuard();
}

function bindSettings() {
  for (const input of document.querySelectorAll('[data-setting]')) {
    const key = input.dataset.setting;
    const event = input.type === 'checkbox' || input.tagName === 'SELECT' ? 'change' : 'input';
    input.addEventListener(event, () => {
      if (input.type === 'checkbox') settings[key] = input.checked;
      else if (input.tagName === 'SELECT') settings[key] = input.value;
      else settings[key] = Number(input.value);
      refreshSettingLabels();
      if (key === 'music') sound.updateMusic();
      if (key === 'layout') layout();
    });
  }
  for (const button of document.querySelectorAll('[data-step]')) {
    button.addEventListener('click', () => {
      settings.startLevel = Math.max(1, Math.min(15, settings.startLevel + Number(button.dataset.step)));
      refreshSettingLabels();
    });
  }
  $('close-settings').addEventListener('click', closeSettings);
  $('settings').addEventListener('click', (e) => { if (e.target === $('settings')) closeSettings(); });
}

// MARK: Button pad (half-open layouts)

/** Big candy buttons for the lower page. Moves and soft drop repeat while held. */
function bindPad(pad) {
  for (const button of pad.querySelectorAll('[data-pad]')) {
    const action = button.dataset.pad;
    let held = false;
    const press = (e) => {
      e.preventDefault();
      if (held) return;
      held = true;
      button.classList.add('pressed');
      try { button.setPointerCapture(e.pointerId); } catch { /* ignore */ }
      if (action === 'left' || action === 'right') pressDirection(action);
      else if (action === 'soft') setSoftDrop(true);
      else perform(action);
    };
    const release = () => {
      if (!held) return;
      held = false;
      button.classList.remove('pressed');
      if (action === 'left' || action === 'right') releaseDirection(action);
      else if (action === 'soft') setSoftDrop(false);
    };
    button.addEventListener('pointerdown', press);
    button.addEventListener('pointerup', release);
    button.addEventListener('pointercancel', release);
    button.addEventListener('lostpointercapture', release);
    // Keyboard and VoiceOver activation.
    button.addEventListener('click', (e) => {
      if (e.detail !== 0) return;
      if (action === 'left') perform('moveLeft');
      else if (action === 'right') perform('moveRight');
      else if (action === 'soft') { setSoftDrop(true); setTimeout(() => setSoftDrop(false), 150); }
      else perform(action);
    });
  }
}

// MARK: Touch controls

/**
 * Drag sideways to move one column per cell width, drag down slowly to soft drop,
 * flick down to hard drop, flick up to hold, tap left/right half to rotate.
 * In the half-open layouts only the board page takes gestures; the other page has buttons.
 */
const touch = { id: null };

/** Finger travel, in cells, that moves the piece one column. */
const DRAG_STEP = 0.65;

function velocity() {
  const s = touch.samples;
  const last = s[s.length - 1];
  let first = last;
  for (let i = s.length - 1; i >= 0; i--) {
    if (last.t - s[i].t > 100) break;
    first = s[i];
  }
  const dt = (last.t - first.t) / 1000;
  if (dt < 0.008) return [0, 0];
  return [(last.x - first.x) / dt, (last.y - first.y) / dt];
}

function gestureZone() {
  return layoutMode === 'tabletop' || layoutMode === 'laptop' || layoutMode === 'laptopbig' ? refs.boardArea : $('game');
}

function onPointerDown(e) {
  if (!game || screen !== 'game' || touch.id !== null) return;
  if (e.target.closest('button')) return;
  if (e.pointerType === 'mouse' && e.button !== 0) return;
  const zone = gestureZone();
  if (!zone.contains(e.target)) return;
  const rect = zone.getBoundingClientRect();
  touch.id = e.pointerId;
  touch.mid = rect.left + rect.width / 2;
  touch.x0 = e.clientX;
  touch.y0 = e.clientY;
  touch.t0 = performance.now();
  touch.columns = 0;
  touch.soft = false;
  touch.samples = [{ t: touch.t0, x: e.clientX, y: e.clientY }];
  try { $('game').setPointerCapture(e.pointerId); } catch { /* ignore */ }
}

function onPointerMove(e) {
  if (e.pointerId !== touch.id) return;
  const now = performance.now();
  touch.samples.push({ t: now, x: e.clientX, y: e.clientY });
  if (touch.samples.length > 20) touch.samples.shift();
  if (game.status !== 'playing') return;
  const cell = boardView.cell || 20;
  const dx = e.clientX - touch.x0, dy = e.clientY - touch.y0;
  // A column per DRAG_STEP of a cell, so the piece keeps up with the finger.
  const target = Math.trunc(dx / (cell * DRAG_STEP));
  while (touch.columns < target) { perform('moveRight'); touch.columns++; }
  while (touch.columns > target) { perform('moveLeft'); touch.columns--; }
  const [, vy] = velocity();
  const downward = dy > cell * 1.2 && dy > Math.abs(dx) && vy < 1400;
  if (downward !== touch.soft) {
    touch.soft = downward;
    setSoftDrop(downward);
  }
}

function onPointerUp(e) {
  if (e.pointerId !== touch.id) return;
  touch.id = null;
  setSoftDrop(false);
  if (e.type === 'pointercancel' || !game || game.status !== 'playing') return;
  touch.samples.push({ t: performance.now(), x: e.clientX, y: e.clientY });
  const cell = boardView.cell || 20;
  const dx = e.clientX - touch.x0, dy = e.clientY - touch.y0;
  const [vx, vy] = velocity();
  const duration = (performance.now() - touch.t0) / 1000;
  if (touch.columns === 0 && Math.hypot(dx, dy) < Math.min(16, cell * DRAG_STEP) && duration < 0.3) {
    perform(e.clientX < touch.mid ? 'rotateCCW' : 'rotateCW');
  } else if (vy > 750 && Math.abs(vy) > Math.abs(vx) * 1.5 && dy > cell * 0.6) {
    perform('hardDrop');
  } else if (vy < -750 && Math.abs(vy) > Math.abs(vx) * 1.5 && dy < -cell * 0.6) {
    perform('hold');
  }
}

// MARK: Keyboard

function onKey(e) {
  if (screen !== 'game' || !game || !$('settings').classList.contains('hidden')) return;
  const down = e.type === 'keydown';
  const k = e.key;
  let handled = true;
  if (k === 'ArrowLeft') { if (down && !e.repeat) pressDirection('left'); else if (!down) releaseDirection('left'); }
  else if (k === 'ArrowRight') { if (down && !e.repeat) pressDirection('right'); else if (!down) releaseDirection('right'); }
  else if (k === 'ArrowDown') setSoftDrop(down);
  else if (!down || e.repeat) handled = ['ArrowUp', 'x', 'X', 'z', 'Z', ' ', 'c', 'C', 'Escape', 'p', 'P'].includes(k);
  else if (k === 'ArrowUp' || k === 'x' || k === 'X') perform('rotateCW');
  else if (k === 'z' || k === 'Z') perform('rotateCCW');
  else if (k === ' ') perform('hardDrop');
  else if (k === 'c' || k === 'C') perform('hold');
  else if (k === 'Escape' || k === 'p' || k === 'P') togglePause();
  else handled = false;
  if (handled) e.preventDefault();
}

// MARK: Loop

let last = null;
let freezeUntil = 0;
function frame(now) {
  requestAnimationFrame(frame);
  // Clamp so a stall (backgrounding) does not drop pieces several rows.
  const dt = last === null ? 0 : Math.min((now - last) / 1000, 0.1);
  last = now;
  if (screen !== 'game' || !game) return;
  // The layout jumps while the device folds; give the player a beat to re-grip.
  if (now >= freezeUntil) tick(dt);
  updateMascot();
  boardView.render(game, dt);
}

// MARK: Boot

function boot() {
  bindSettings();
  showScreen('title');

  $('open-settings').addEventListener('click', openSettings);
  $('btn-resume').addEventListener('click', togglePause);
  $('btn-restart').addEventListener('click', () => startGame(modeKey));
  $('btn-settings').addEventListener('click', openSettings);
  $('btn-menu').addEventListener('click', () => { game = null; showScreen('title'); });

  const gameEl = $('game');
  gameEl.addEventListener('pointerdown', onPointerDown);
  gameEl.addEventListener('pointermove', onPointerMove);
  gameEl.addEventListener('pointerup', onPointerUp);
  gameEl.addEventListener('pointercancel', onPointerUp);
  // Stop iOS from scrolling, bouncing or zooming while playing.
  gameEl.addEventListener('touchmove', (e) => e.preventDefault(), { passive: false });
  document.addEventListener('gesturestart', (e) => e.preventDefault());
  document.addEventListener('dblclick', (e) => e.preventDefault());
  document.addEventListener('contextmenu', (e) => e.preventDefault());

  window.addEventListener('keydown', onKey);
  window.addEventListener('keyup', onKey);
  window.addEventListener('popstate', onBack);

  // iOS only allows audio after a user gesture.
  const unlock = () => {
    sound.unlock();
    sound.setMusicActive(true);
  };
  window.addEventListener('pointerdown', unlock, { capture: true });
  window.addEventListener('keydown', unlock, { capture: true });

  document.addEventListener('visibilitychange', () => {
    if (document.hidden) {
      pauseGame();
      sound.suspend();
    } else {
      last = null;
      sound.resume();
    }
  });
  window.addEventListener('blur', pauseGame);

  let resizeTimer = 0;
  const onResize = () => {
    clearTimeout(resizeTimer);
    resizeTimer = setTimeout(() => {
      if (boardView.dpr !== dprOf()) clearSpriteCaches();
      checkFoldSize();
      const before = layoutMode;
      layout();
      if (screen === 'game' && before && before !== layoutMode) {
        freezeUntil = performance.now() + 600;
      }
    }, 60);
  };
  window.addEventListener('resize', onResize);
  window.addEventListener('orientationchange', onResize);
  watchPosture(onResize);
  layout();
  requestAnimationFrame(frame);

  if ('serviceWorker' in navigator && location.protocol === 'https:') {
    navigator.serviceWorker.register('sw.js').catch(() => {});
  }
}

boot();
