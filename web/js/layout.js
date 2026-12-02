// Screen arrangements, ported from Layouts.swift (ScreenMode) and HingeReader.swift.
//   compact  – tall and narrow (folded, regular iPhone portrait): header above the board.
//   wide     – roomy (unfolded flat, landscape, iPad): board in the middle, panels on both sides.
//   tabletop – half open like a book: board on one page, button pad on the other.
//   laptop   – half open like a laptop: board on the upright half, button pad on the flat half.
//   laptopbig – laptop posture after "크게": big board over the fold, slim one-row pad at the bottom.

export const LAYOUTS = ['auto', 'compact', 'wide', 'tabletop', 'laptop', 'laptopbig'];

/**
 * Fold state from the web's Device Posture API, with Viewport Segments as a fallback.
 * Browsers that support neither report 'unknown', and the player can pick a layout in Settings.
 */
export function posture() {
  try {
    if (navigator.devicePosture && navigator.devicePosture.type === 'folded') return 'partiallyOpen';
    const segments = window.viewport && window.viewport.segments;
    if (segments && segments.length > 1) return 'partiallyOpen';
  } catch { /* ignore */ }
  return 'unknown';
}

export function watchPosture(callback) {
  try { navigator.devicePosture?.addEventListener?.('change', callback); } catch { /* ignore */ }
}

export const postureSupported = () => !!(navigator.devicePosture || (window.viewport && 'segments' in window.viewport));

/**
 * `foldChoice` comes from the fold button: 'fold' gives browsers that cannot report the
 * hinge (Safari) the half-open layouts with one tap; 'big' leaves them for a bigger board.
 */
export function chooseMode(width, height, setting, foldChoice = null) {
  if (setting && setting !== 'auto') return setting;
  // 'big': the player asked for a big board even though the device is half open.
  const folded = foldChoice === 'fold' || (foldChoice !== 'big' && posture() === 'partiallyOpen');
  if (folded) return width > height ? 'tabletop' : 'laptop';
  // A big board while half open like a laptop keeps a slim row of buttons.
  if (foldChoice === 'big' && height > width) return 'laptopbig';
  return height / Math.max(width, 1) >= 1.3 ? 'compact' : 'wide';
}

// MARK: Templates

/** Fold button: an open book. main.js removes it where a half fold cannot happen (narrow screens). */
export const BOOK_ICON = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 6.5C10 5 6.5 4.5 3.5 5v13c3-.5 6.5 0 8.5 1.5M12 6.5C14 5 17.5 4.5 20.5 5v13c-3-.5-6.5 0-8.5 1.5M12 6.5v13" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>';
/** Four arrows pointing out: "make the board big". */
export const BIG_ICON = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 4H4v5M15 4h5v5M9 20H4v-5M15 20h5v-5M4 4l6 6M20 4l-6 6M4 20l6-6M20 20l-6-6" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>';
const FOLD = `<button class="fold-btn" data-ref="fold" type="button" aria-label="반쯤 접은 화면으로 바꾸기" aria-pressed="false">${BOOK_ICON}</button>`;
const PAUSE = `<span class="corner-btns">${FOLD}<button class="pause-btn" data-ref="pause" type="button" aria-label="일시정지"></button></span>`;
const SCORE = (big) => `<div class="score-pill${big ? ' big' : ''}"><span class="star">★</span><span data-ref="score">0</span></div>`;
const HOLD = (vertical) => `<div class="panel hold-box${vertical ? ' vpanel' : ''}" data-ref="holdBox"><span class="tag">보관</span><canvas data-ref="hold"></canvas></div>`;
const NEXT = (vertical) => `<div class="panel next-box${vertical ? ' vpanel' : ''}"><span class="tag">다음</span><canvas data-ref="next"></canvas></div>`;
const LOGO = '<div class="logo small">Camel Drop</div>';
const MASCOT = '<canvas class="camel mascot" data-ref="mascot" aria-hidden="true"></canvas>';
const BOARD = (zone) => `<div class="board-area${zone ? ' zone' : ''}" data-ref="boardArea"></div>`;

const icon = (d, extra = '') => `<svg viewBox="0 0 24 24" aria-hidden="true"><path d="${d}" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" ${extra}/></svg>`;
const ICONS = {
  ccw: icon('M4 12a8 8 0 1 0 2.5-5.8M4 4v5h5'),
  cw: icon('M20 12a8 8 0 1 1-2.5-5.8M20 4v5h-5'),
  left: icon('M15 5l-7 7 7 7'),
  right: icon('M9 5l7 7-7 7'),
  down: icon('M5 9l7 7 7-7'),
  drop: icon('M12 4v11M6 10l6 6 6-6M5 20h14'),
};

const PAD = `
  <div class="pad" data-ref="pad">
    <div class="pad-row">
      <button type="button" class="pad-btn purple" data-pad="rotateCCW" aria-label="왼쪽으로 회전">${ICONS.ccw}</button>
      <button type="button" class="pad-btn pink" data-pad="hold" aria-label="보관"><span>보관</span></button>
      <button type="button" class="pad-btn purple" data-pad="rotateCW" aria-label="오른쪽으로 회전">${ICONS.cw}</button>
    </div>
    <div class="pad-row">
      <button type="button" class="pad-btn blue" data-pad="left" aria-label="왼쪽 이동">${ICONS.left}</button>
      <button type="button" class="pad-btn green" data-pad="soft" aria-label="천천히 내리기">${ICONS.down}</button>
      <button type="button" class="pad-btn blue" data-pad="right" aria-label="오른쪽 이동">${ICONS.right}</button>
    </div>
    <button type="button" class="pad-btn yellow long" data-pad="hardDrop" aria-label="바로 내리기">${ICONS.drop}<span>바로 내리기</span></button>
  </div>`;

/** One row of buttons along the bottom edge: moves for the left thumb, the rest for the right. */
const SLIM_PAD = `
  <div class="pad slim" data-ref="pad">
    <button type="button" class="pad-btn blue" data-pad="left" aria-label="왼쪽 이동">${ICONS.left}</button>
    <button type="button" class="pad-btn green" data-pad="soft" aria-label="천천히 내리기">${ICONS.down}</button>
    <button type="button" class="pad-btn blue" data-pad="right" aria-label="오른쪽 이동">${ICONS.right}</button>
    <button type="button" class="pad-btn pink" data-pad="hold" aria-label="보관"><span>보관</span></button>
    <button type="button" class="pad-btn purple" data-pad="rotateCCW" aria-label="왼쪽으로 회전">${ICONS.ccw}</button>
    <button type="button" class="pad-btn purple" data-pad="rotateCW" aria-label="오른쪽으로 회전">${ICONS.cw}</button>
    <button type="button" class="pad-btn yellow" data-pad="hardDrop" aria-label="바로 내리기">${ICONS.drop}</button>
  </div>`;

const TEMPLATES = {
  compact: `
    <div class="lay-compact">
      <header class="hud">
        ${HOLD(false)}
        ${NEXT(false)}
        <div class="score-box" data-ref="scoreBox">${SCORE(false)}<div class="stats" data-ref="stats"></div></div>
        ${PAUSE}
      </header>
      ${BOARD(true)}
      ${MASCOT}
    </div>`,
  laptopbig: `
    <div class="lay-laptopbig">
      <div class="upper">
        <aside class="side left" data-ref="sideL">
          ${SCORE(false)}
          ${HOLD(true)}
          <div class="chips column" data-ref="stats"></div>
          <div class="spacer"></div>
          ${MASCOT}
        </aside>
        ${BOARD(true)}
        <aside class="side right" data-ref="sideR">
          ${PAUSE}
          ${NEXT(true)}
        </aside>
      </div>
      ${SLIM_PAD}
    </div>`,
  wide: `
    <div class="lay-wide">
      <aside class="side left" data-ref="sideL">
        ${LOGO}
        ${SCORE(true)}
        ${HOLD(true)}
        <div class="chips" data-ref="stats"></div>
        <div class="spacer"></div>
        ${MASCOT}
      </aside>
      ${BOARD(true)}
      <aside class="side right" data-ref="sideR">
        ${PAUSE}
        ${NEXT(true)}
      </aside>
    </div>`,
  tabletop: `
    <div class="lay-tabletop">
      <div class="page">${BOARD(true)}</div>
      <div class="page controls" data-ref="controls">
        <div class="top-row">
          <div class="title-score">${LOGO}${SCORE(true)}</div>
          ${MASCOT}
          ${PAUSE}
        </div>
        <div class="preview-row">${HOLD(false)}${NEXT(false)}</div>
        <div class="stats" data-ref="stats"></div>
        <div class="spacer"></div>
        ${PAD}
      </div>
    </div>`,
  laptop: `
    <div class="lay-laptop">
      <div class="half upper">
        <aside class="side left" data-ref="sideL">
          ${HOLD(true)}
          <div class="chips column" data-ref="stats"></div>
          <div class="spacer"></div>
          ${MASCOT}
        </aside>
        ${BOARD(true)}
        <aside class="side right" data-ref="sideR">
          ${PAUSE}
          ${NEXT(true)}
        </aside>
      </div>
      <div class="half lower">
        <div class="title-row">${LOGO}${SCORE(true)}</div>
        ${PAD}
      </div>
    </div>`,
};

/** Fills `root` with the layout's elements and returns them by their data-ref names. */
export function buildLayout(root, mode) {
  root.innerHTML = TEMPLATES[mode];
  root.dataset.layout = mode;
  const refs = {};
  for (const el of root.querySelectorAll('[data-ref]')) refs[el.dataset.ref] = el;
  return refs;
}
