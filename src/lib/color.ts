/** Petits utilitaires de couleur pour les illustrations (ombrage des avatars). */

function clamp(n: number) {
  return Math.max(0, Math.min(255, Math.round(n)));
}

function parse(hex: string): [number, number, number] {
  const h = hex.replace('#', '');
  const v = h.length === 3 ? h.split('').map((c) => c + c).join('') : h;
  return [parseInt(v.slice(0, 2), 16), parseInt(v.slice(2, 4), 16), parseInt(v.slice(4, 6), 16)];
}

function toHex([r, g, b]: [number, number, number]) {
  return '#' + [r, g, b].map((n) => clamp(n).toString(16).padStart(2, '0')).join('');
}

/** Mélange deux couleurs. t = 0 → a, t = 1 → b. */
export function mix(a: string, b: string, t: number) {
  const ca = parse(a);
  const cb = parse(b);
  return toHex([ca[0] + (cb[0] - ca[0]) * t, ca[1] + (cb[1] - ca[1]) * t, ca[2] + (cb[2] - ca[2]) * t]);
}

/** Éclaircit vers une lumière chaude. */
export const lighten = (c: string, t: number) => mix(c, '#fff8ea', t);
/** Assombrit vers l'encre de nuit (ombres colorées plutôt que grises). */
export const shade = (c: string, t: number) => mix(c, '#0b1d22', t);
