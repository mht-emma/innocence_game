/**
 * Sons d'INNOCENCE, synthétisés avec Web Audio : aucun fichier à télécharger,
 * poids nul, timbre cohérent (sons « boisés et brillants », comme un plateau de jeu).
 *
 * Le rire « Héhéhé… » est une version PROVISOIRE synthétique (D-A5) : il sera remplacé
 * par un enregistrement de vraie voix (fichiers dans public/sounds/, même nom d'événement).
 *
 * Tout passe par play(name) : respecte la préférence « Sons » de l'appareil.
 */
import { prefs } from './storage';

export type SoundName =
  | 'tap'
  | 'reveal'
  | 'yourTurn'
  | 'points'
  | 'joker'
  | 'pass'
  | 'tick'
  | 'timeout'
  | 'level'
  | 'levelEnd'
  | 'badge'
  | 'victory'
  | 'join'
  | 'giggle'
  | 'boing'
  | 'open';

let ctx: AudioContext | null = null;
let master: GainNode | null = null;

function audio(): AudioContext | null {
  try {
    if (!ctx) {
      const AC = window.AudioContext || (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
      if (!AC) return null;
      ctx = new AC();
      master = ctx.createGain();
      master.gain.value = 0.55;
      master.connect(ctx.destination);
    }
    if (ctx.state === 'suspended') void ctx.resume();
    return ctx;
  } catch {
    return null;
  }
}

/** Les navigateurs mobiles exigent un premier geste de l'utilisateur pour activer le son. */
export function unlockAudioOnFirstGesture() {
  const unlock = () => {
    audio();
    window.removeEventListener('pointerdown', unlock);
    window.removeEventListener('keydown', unlock);
  };
  window.addEventListener('pointerdown', unlock, { once: true });
  window.addEventListener('keydown', unlock, { once: true });
}

interface ToneOpts {
  freq: number;
  to?: number;
  at?: number;
  dur?: number;
  type?: OscillatorType;
  gain?: number;
  attack?: number;
}

function tone(c: AudioContext, { freq, to, at = 0, dur = 0.15, type = 'sine', gain = 0.2, attack = 0.005 }: ToneOpts) {
  const t = c.currentTime + at;
  const osc = c.createOscillator();
  const g = c.createGain();
  osc.type = type;
  osc.frequency.setValueAtTime(freq, t);
  if (to) osc.frequency.exponentialRampToValueAtTime(to, t + dur);
  g.gain.setValueAtTime(0.0001, t);
  g.gain.exponentialRampToValueAtTime(gain, t + attack);
  g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
  osc.connect(g).connect(master!);
  osc.start(t);
  osc.stop(t + dur + 0.02);
}

/** Cloche : fondamentale + partiels inharmoniques légers. */
function bell(c: AudioContext, freq: number, at = 0, dur = 0.5, gain = 0.16) {
  tone(c, { freq, at, dur, gain, type: 'sine' });
  tone(c, { freq: freq * 2.76, at, dur: dur * 0.5, gain: gain * 0.25, type: 'sine' });
  tone(c, { freq: freq * 5.4, at, dur: dur * 0.25, gain: gain * 0.1, type: 'sine' });
}

function noise(c: AudioContext, { at = 0, dur = 0.3, from = 400, to = 2400, gain = 0.12, q = 1.2 }) {
  const t = c.currentTime + at;
  const buffer = c.createBuffer(1, Math.ceil(c.sampleRate * dur), c.sampleRate);
  const data = buffer.getChannelData(0);
  for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
  const src = c.createBufferSource();
  src.buffer = buffer;
  const bp = c.createBiquadFilter();
  bp.type = 'bandpass';
  bp.Q.value = q;
  bp.frequency.setValueAtTime(from, t);
  bp.frequency.exponentialRampToValueAtTime(to, t + dur);
  const g = c.createGain();
  g.gain.setValueAtTime(0.0001, t);
  g.gain.exponentialRampToValueAtTime(gain, t + dur * 0.35);
  g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
  src.connect(bp).connect(g).connect(master!);
  src.start(t);
  src.stop(t + dur + 0.02);
}

/** Syllabe chantée « hé » : onde riche filtrée par deux formants de la voyelle [e]. */
function syllable(c: AudioContext, at: number, pitch: number, dur = 0.11, gain = 0.22) {
  const t = c.currentTime + at;
  const osc = c.createOscillator();
  osc.type = 'sawtooth';
  osc.frequency.setValueAtTime(pitch * 1.08, t);
  osc.frequency.exponentialRampToValueAtTime(pitch * 0.86, t + dur);
  const out = c.createGain();
  out.gain.setValueAtTime(0.0001, t);
  out.gain.exponentialRampToValueAtTime(gain, t + 0.012);
  out.gain.exponentialRampToValueAtTime(0.0001, t + dur);
  for (const [f, q, g] of [
    [480, 6, 1],
    [2100, 10, 0.55],
    [2900, 12, 0.25],
  ] as const) {
    const bp = c.createBiquadFilter();
    bp.type = 'bandpass';
    bp.frequency.value = f;
    bp.Q.value = q;
    const fg = c.createGain();
    fg.gain.value = g;
    osc.connect(bp).connect(fg).connect(out);
  }
  // souffle du « h »
  noise(c, { at, dur: 0.05, from: 1800, to: 2600, gain: gain * 0.35, q: 0.8 });
  out.connect(master!);
  osc.start(t);
  osc.stop(t + dur + 0.02);
}

const SOUNDS: Record<SoundName, (c: AudioContext) => void> = {
  tap: (c) => tone(c, { freq: 1500, to: 1100, dur: 0.05, type: 'triangle', gain: 0.06 }),
  open: (c) => {
    tone(c, { freq: 420, to: 620, dur: 0.12, type: 'sine', gain: 0.08 });
  },
  reveal: (c) => {
    noise(c, { dur: 0.32, from: 300, to: 3200, gain: 0.1 });
    bell(c, 1318.5, 0.2, 0.45, 0.07);
    bell(c, 1760, 0.26, 0.45, 0.05);
  },
  yourTurn: (c) => {
    bell(c, 784, 0, 0.35, 0.18);
    bell(c, 1175, 0.14, 0.6, 0.2);
  },
  points: (c) => {
    [988, 1319, 1760].forEach((f, i) => tone(c, { freq: f, at: i * 0.07, dur: 0.16, type: 'triangle', gain: 0.13 }));
  },
  joker: (c) => {
    [1047, 1319, 1568, 2093, 2637, 3136].forEach((f, i) => tone(c, { freq: f, at: i * 0.045, dur: 0.18, type: 'sine', gain: 0.07 }));
    noise(c, { at: 0.05, dur: 0.35, from: 4000, to: 8000, gain: 0.04, q: 3 });
  },
  pass: (c) => {
    tone(c, { freq: 523, at: 0, dur: 0.18, gain: 0.1 });
    tone(c, { freq: 392, at: 0.12, dur: 0.3, gain: 0.1 });
  },
  tick: (c) => tone(c, { freq: 1200, dur: 0.04, type: 'square', gain: 0.035 }),
  timeout: (c) => {
    [659, 523, 392].forEach((f, i) => tone(c, { freq: f, at: i * 0.11, dur: 0.2, type: 'triangle', gain: 0.1 }));
    tone(c, { freq: 110, to: 60, at: 0.33, dur: 0.3, gain: 0.2 });
  },
  level: (c) => {
    noise(c, { dur: 0.6, from: 200, to: 1500, gain: 0.08, q: 0.7 });
    [523, 659, 784, 1047].forEach((f, i) => tone(c, { freq: f, at: 0.25 + i * 0.09, dur: 0.5, type: 'triangle', gain: 0.1 }));
  },
  levelEnd: (c) => {
    [784, 988, 1175].forEach((f, i) => bell(c, f, i * 0.1, 0.6, 0.1));
  },
  badge: (c) => {
    [1568, 2093, 2637].forEach((f, i) => bell(c, f, i * 0.06, 0.7, 0.08));
  },
  victory: (c) => {
    [523, 659, 784, 1047, 1319].forEach((f, i) => tone(c, { freq: f, at: i * 0.08, dur: 0.22, type: 'triangle', gain: 0.12 }));
    [523, 659, 784].forEach((f) => tone(c, { freq: f, at: 0.45, dur: 1.1, type: 'triangle', gain: 0.08 }));
    bell(c, 2093, 0.45, 1, 0.06);
  },
  join: (c) => tone(c, { freq: 320, to: 760, dur: 0.09, type: 'sine', gain: 0.12 }),
  boing: (c) => {
    tone(c, { freq: 180, to: 520, dur: 0.18, type: 'sine', gain: 0.16 });
    tone(c, { freq: 520, to: 390, at: 0.16, dur: 0.16, type: 'sine', gain: 0.1 });
  },
  // « Héhéhé… » provisoire : trois syllabes qui descendent, la dernière traîne
  giggle: (c) => {
    syllable(c, 0, 560);
    syllable(c, 0.15, 520);
    syllable(c, 0.3, 470, 0.2, 0.18);
  },
};

export function play(name: SoundName) {
  if (!prefs.get().sound) return;
  const c = audio();
  if (!c || !master) return;
  try {
    SOUNDS[name](c);
  } catch {
    /* un son raté ne doit jamais casser le jeu */
  }
}

/** Vibration courte (Android ; ignorée par Safari iOS). */
export function vibrate(pattern: number | number[]) {
  if (!prefs.get().haptics) return;
  try {
    navigator.vibrate?.(pattern);
  } catch {
    /* non pris en charge */
  }
}
