// Every sound is synthesized at start: soft bell plucks for effects and a gentle
// pentatonic loop for music. Ported from SoundEngine.swift to Web Audio.
import { settings } from './settings.js';

function note(midi, start, duration, volume, wave = 'bell') {
  return { midi, start, duration, volume, wave };
}

const arp = (midis, step, length, volume) => midis.map((m, i) => note(m, i * step, length, volume));

function effectNotes(effect) {
  switch (effect) {
    case 'move': return [note(93, 0, 0.035, 0.1, 'sine')];
    case 'rotate': return [note(88, 0, 0.05, 0.12), note(95, 0.025, 0.05, 0.08)];
    case 'lock': return [note(64, 0, 0.09, 0.28, 'sine')];
    case 'drop': return [note(52, 0, 0.14, 0.45, 'sine'), note(40, 0, 0.16, 0.3, 'sine')];
    case 'hold': return arp([81, 88], 0.05, 0.08, 0.14);
    case 'clear1': return arp([84, 88, 91], 0.06, 0.25, 0.2);
    case 'clear2': return arp([84, 88, 91, 96], 0.06, 0.28, 0.2);
    case 'clear3': return arp([84, 88, 91, 96, 100], 0.055, 0.3, 0.2);
    case 'clear4':
      return [...arp([84, 88, 91, 96], 0.07, 0.25, 0.2), ...[96, 100, 103].map((m) => note(m, 0.3, 0.7, 0.16))];
    case 'spin': return arp([79, 83, 86, 89, 91], 0.04, 0.22, 0.18);
    case 'levelUp': return arp([84, 86, 88, 91, 96, 100], 0.07, 0.3, 0.18);
    case 'gameOver': return arp([79, 76, 72, 67, 60], 0.18, 0.4, 0.22).map((n) => ({ ...n, wave: 'triangle' }));
    case 'tap': return [note(86, 0, 0.06, 0.14)];
    default: return [];
  }
}

const EFFECTS = ['move', 'rotate', 'lock', 'drop', 'hold', 'clear1', 'clear2', 'clear3', 'clear4', 'spin',
  'levelUp', 'gameOver', 'tap'];

/** 8 bars at 100 bpm over C – Am – F – G, rendered so the loop point is seamless. */
function musicNotes() {
  const beat = 0.6;
  const bars = 8;
  const chords = [[60, false], [57, true], [53, false], [55, false]];
  const scale = [72, 74, 76, 79, 81, 84];
  let seed = 0xca3e1n;
  const random = (n) => {
    seed = (seed * 6364136223846793005n + 1442695040888963407n) & 0xffffffffffffffffn;
    return Number((seed >> 33n) % BigInt(n));
  };
  const notes = [];
  for (let bar = 0; bar < bars; bar++) {
    const [root, minor] = chords[Math.floor(bar / 2) % chords.length];
    const tones = [root, root + (minor ? 3 : 4), root + 7, root + 12];
    const barStart = bar * 4 * beat;
    for (let b = 0; b < 4; b++) notes.push(note(root - 24, barStart + b * beat, beat * 0.9, 0.2, 'sine'));
    for (let e = 0; e < 8; e++) {
      notes.push(note(tones[[0, 1, 2, 3, 2, 1, 2, 3][e]], barStart + (e * beat) / 2, beat * 0.8, 0.07));
    }
    for (const b of [0, 2, 3]) {
      if (random(3) > 0) notes.push(note(scale[random(scale.length)], barStart + b * beat, beat * 1.2, 0.1));
    }
  }
  return { notes, length: bars * 4 * beat };
}

function render(notes, rate, length = null, wrap = false) {
  const total = length ?? Math.max(0, ...notes.map((n) => n.start + n.duration));
  const count = Math.max(1, Math.floor(total * rate));
  const out = new Float32Array(count);
  for (const n of notes) {
    const first = Math.floor(n.start * rate);
    const samples = Math.floor(n.duration * rate);
    const freq = 440 * Math.pow(2, (n.midi - 69) / 12);
    const step = (2 * Math.PI * freq) / rate;
    for (let i = 0; i < samples; i++) {
      let index = first + i;
      if (index >= count) {
        if (!wrap) break;
        index %= count;
      }
      const t = i / rate;
      const env = Math.min(1, t / 0.004) * Math.exp((-t * 5) / n.duration);
      const phase = step * i;
      let wave;
      if (n.wave === 'sine') wave = Math.sin(phase);
      else if (n.wave === 'triangle') wave = (Math.asin(Math.sin(phase)) * 2) / Math.PI;
      else wave = Math.sin(phase) + 0.3 * Math.sin(2 * phase) + 0.1 * Math.sin(3 * phase);
      out[index] += wave * env * n.volume;
    }
  }
  // Gentle limiter so stacked notes never clip harshly.
  for (let i = 0; i < count; i++) out[i] = Math.tanh(out[i]);
  return out;
}

class SoundEngine {
  constructor() {
    this.ctx = null;
    this.buffers = {};
    this.music = null;
    this.musicSource = null;
    this.musicGain = null;
    this.musicWanted = false;
  }

  /** Must run inside a user gesture (iOS only unlocks audio on a tap). */
  unlock() {
    if (!this.ctx) {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return;
      // Ambient: mixes with other audio and honors the silent switch on iOS 17+.
      try { if (navigator.audioSession) navigator.audioSession.type = 'ambient'; } catch { /* ignore */ }
      this.ctx = new AC();
      this.master = this.ctx.createGain();
      this.master.connect(this.ctx.destination);
      this.musicGain = this.ctx.createGain();
      this.musicGain.gain.value = 0.55;
      this.musicGain.connect(this.master);
      const rate = this.ctx.sampleRate;
      for (const effect of EFFECTS) this.buffers[effect] = this.makeBuffer(render(effectNotes(effect), rate));
      // Music takes a moment to render; do it after the tap returns.
      setTimeout(() => {
        const { notes, length } = musicNotes();
        this.music = this.makeBuffer(render(notes, rate, length, true));
        this.updateMusic();
      }, 50);
    }
    if (this.ctx.state !== 'running') this.ctx.resume().catch(() => {});
    // Play a silent buffer: older iOS needs a sound started inside the gesture.
    const silent = this.ctx.createBufferSource();
    silent.buffer = this.ctx.createBuffer(1, 1, this.ctx.sampleRate);
    silent.connect(this.ctx.destination);
    silent.start();
  }

  makeBuffer(samples) {
    const buffer = this.ctx.createBuffer(1, samples.length, this.ctx.sampleRate);
    buffer.copyToChannel(samples, 0);
    return buffer;
  }

  play(effect) {
    if (!this.ctx || !settings.soundEffects || this.ctx.state !== 'running') return;
    const buffer = this.buffers[effect];
    if (!buffer) return;
    const src = this.ctx.createBufferSource();
    src.buffer = buffer;
    src.connect(this.master);
    src.start();
  }

  /** Music plays only while a game is running and the setting is on. */
  setMusicActive(active) {
    this.musicWanted = active;
    this.updateMusic();
  }

  updateMusic() {
    if (!this.ctx || !this.music) return;
    const on = this.musicWanted && settings.music;
    if (on && !this.musicSource) {
      const src = this.ctx.createBufferSource();
      src.buffer = this.music;
      src.loop = true;
      src.connect(this.musicGain);
      src.start();
      this.musicSource = src;
    } else if (!on && this.musicSource) {
      try { this.musicSource.stop(); } catch { /* already stopped */ }
      this.musicSource = null;
    }
  }

  suspend() {
    if (this.ctx && this.ctx.state === 'running') this.ctx.suspend().catch(() => {});
  }

  resume() {
    if (this.ctx && this.ctx.state !== 'running') this.ctx.resume().catch(() => {});
  }
}

export const sound = new SoundEngine();
