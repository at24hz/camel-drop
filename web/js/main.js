// App shell: screens, HUD, input and the frame loop. Ported from GameController.swift,
// GameScreen.swift, TitleScreen.swift and SettingsView.swift.
import { Game, Board, MODES, AutoRepeat, shapeCells } from './core.js';
import { BoardView } from './board.js';
import { drawDesert, drawCamel, drawMiniPiece, clearSpriteCaches, shaded } from './art.js';
import { settings, MODE_INFO, Records, clock } from './settings.js';
import { sound } from './sound.js';

const $ = (id) => document.getElementById(id);
const dprOf = () => window.devicePixelRatio || 1;

const canVibrate = typeof navigator.vibrate === 'function';
const haptics = (pattern) => { if (canVibrate && settings.haptics) navigator.vibrate(pattern); };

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

// MARK: Title

const CARD_COLORS = { marathon: [0xff8fc7, 0xc77dff], sprint: [0x5ce1e6, 0x4d96ff], ultra: [0xffd93d, 0xff9f45] };
const hex = (n) => `#${n.toString(16).padStart(6, '0')}`;
const PLAY_ICON = '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M7 4.5v15a1 1 0 0 0 1.5.86l12.5-7.5a1 1 0 0 0 0-1.72L8.5 3.64A1 1 0 0 0 7 4.5z"/></svg>';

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
      <span class="play">${PLAY_ICON}</span>`;
    button.addEventListener('click', () => {
      sound.play('tap');
      startGame(key);
    });
    cards.appendChild(button);
  }
  drawCamel($('title-camel'), 110, 'happy');
}

function showScreen(name) {
  screen = name;
  $('title').classList.toggle('hidden', name !== 'title');
  $('game').classList.toggle('hidden', name !== 'game');
  if (name === 'title') {
    hideOverlay();
    buildTitle();
  } else {
    layout();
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
  boardView.effects = [];
  boardView.popups = [];
  showScreen('game');
  publish();
}

function perform(action) {
  if (!game) return;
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

function togglePause() {
  if (!game) return;
  if (game.status === 'playing') game.pause(); else game.resume();
  publish();
}

function pauseGame() {
  if (!game || game.status !== 'playing') return;
  game.pause();
  heldDirection = null;
  game.isSoftDropping = false;
  publish();
}

function tick(dt) {
  if (game.status !== 'playing') return;
  if (heldDirection) {
    const action = heldDirection === 'left' ? 'moveLeft' : 'moveRight';
    const n = autoRepeat.update(dt);
    for (let i = 0; i < n; i++) if (!game.apply(action)) break;
  }
  game.update(dt);
  publish();
}

function publish() {
  if (!game) return;
  const events = game.drainEvents();
  if (events.length) boardView.handle(events, game, sound, haptics);
  boardView.boardBefore = game.board.clone();
  updateHUD();
  if (!result && (game.status === 'gameOver' || game.status === 'finished')) finishRun();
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

function drawHold() {
  const c = $('hold');
  const ctx = sizeCanvas(c);
  const dpr = dprOf();
  if (game.holdPiece) drawMiniPiece(ctx, shapeCells(game.holdPiece), game.holdPiece, 11 * dpr, c.width / 2, c.height / 2);
  $('hold-box').classList.toggle('dimmed', !game.canHold);
  c.setAttribute('aria-label', spoken('보관', game.holdPiece ? [game.holdPiece] : []));
}

function drawNext() {
  const c = $('next');
  const ctx = sizeCanvas(c);
  const dpr = dprOf();
  const pieces = game.nextPieces.slice(0, 3);
  const base = 11 * dpr;
  const sizes = pieces.map((_, i) => (i === 0 ? base : Math.floor(base * 0.8)));
  const widths = pieces.map((p, i) => {
    const xs = shapeCells(p).map(([x]) => x);
    return (Math.max(...xs) - Math.min(...xs) + 1) * sizes[i];
  });
  const gap = base * 0.9;
  let x = (c.width - widths.reduce((a, b) => a + b, 0) - gap * (pieces.length - 1)) / 2;
  pieces.forEach((p, i) => {
    drawMiniPiece(ctx, shapeCells(p), p, sizes[i], x + widths[i] / 2, c.height / 2);
    x += widths[i] + gap;
  });
  c.setAttribute('aria-label', spoken('다음', pieces));
}

function updateHUD(force = false) {
  const statLine = stats().map(([t, v]) => `${t} ${v}`).join(' · ');
  const key = [game.score, statLine, game.holdPiece, game.canHold, game.nextPieces.slice(0, 3).join(''), game.status].join('|');
  if (key === hudKey && !force) return;
  const prev = hudKey.split('|');
  hudKey = key;
  $('score').textContent = game.score.toLocaleString('ko-KR');
  $('stats').textContent = statLine;
  if (force || prev[2] !== String(game.holdPiece) || prev[3] !== String(game.canHold)) drawHold();
  if (force || prev[4] !== game.nextPieces.slice(0, 3).join('')) drawNext();
  const paused = game.status === 'paused';
  $('pause').setAttribute('aria-label', paused ? '계속하기' : '일시정지');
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
  box.innerHTML = '';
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
  $('settings').classList.remove('hidden');
  $('close-settings').focus({ preventScroll: true });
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
}

function bindSettings() {
  for (const input of document.querySelectorAll('[data-setting]')) {
    const key = input.dataset.setting;
    input.addEventListener(input.type === 'checkbox' ? 'change' : 'input', () => {
      settings[key] = input.type === 'checkbox' ? input.checked : Number(input.value);
      refreshSettingLabels();
      if (key === 'music') sound.updateMusic();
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

// MARK: Touch controls

/**
 * Drag sideways to move one column per cell width, drag down slowly to soft drop,
 * flick down to hard drop, flick up to hold, tap left/right half to rotate.
 */
const touch = { id: null };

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

function onPointerDown(e) {
  if (!game || screen !== 'game' || touch.id !== null) return;
  if (e.target.closest('button')) return;
  if (e.pointerType === 'mouse' && e.button !== 0) return;
  touch.id = e.pointerId;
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
  const target = Math.trunc(dx / cell);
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
  if (Math.hypot(dx, dy) < 12 && duration < 0.35) {
    perform(e.clientX < window.innerWidth / 2 ? 'rotateCCW' : 'rotateCW');
  } else if (vy > 1100 && Math.abs(vy) > Math.abs(vx) * 1.5 && dy > cell) {
    perform('hardDrop');
  } else if (vy < -900 && Math.abs(vy) > Math.abs(vx) * 1.5 && dy < -cell) {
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

// MARK: Layout and loop

function layout() {
  drawDesert($('bg'));
  if (screen === 'game') {
    const area = $('board-area');
    boardView.layout(area.clientWidth, area.clientHeight);
    if (game) updateHUD(true);
  }
}

let last = null;
function frame(now) {
  requestAnimationFrame(frame);
  // Clamp so a stall (backgrounding) does not drop pieces several rows.
  const dt = last === null ? 0 : Math.min((now - last) / 1000, 0.1);
  last = now;
  if (screen !== 'game' || !game) return;
  tick(dt);
  boardView.render(game, dt);
}

// MARK: Boot

function boot() {
  buildTitle();
  bindSettings();
  showScreen('title');

  $('open-settings').addEventListener('click', openSettings);
  $('pause').addEventListener('click', togglePause);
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
      layout();
    }, 60);
  };
  window.addEventListener('resize', onResize);
  window.addEventListener('orientationchange', onResize);
  layout();
  requestAnimationFrame(frame);

  if ('serviceWorker' in navigator && location.protocol === 'https:') {
    navigator.serviceWorker.register('sw.js').catch(() => {});
  }
}

boot();
