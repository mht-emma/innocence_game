import { useId } from 'react';
import './mascot.css';

/**
 * Innocence — mascotte officielle et maître du jeu.
 *
 * Illustration vectorielle « volumétrique » (décision D-A1) : dégradés de volume,
 * lumière de contour, contour de fourrure procédural, médaillon à spirale asymétrique.
 * Chaque expression correspond à une pose du cahier des charges (DESIGN_SYSTEM §4).
 */
export type MascotExpression =
  | 'malice' // M1/M2 — repos, regard malicieux, sourcil relevé
  | 'wink' // M3 — clin d'œil et doigt pointé
  | 'laugh' // M4 — rire, frotte les mains
  | 'victory' // M5 — saut, médaillon lumineux
  | 'surprise' // M6 — oreilles dressées, yeux écarquillés
  | 'smug' // M7 — bras croisés, amusée (joker / refus)
  | 'sleepy'; // M8 — impatiente / endormie

export interface MascotProps {
  expression?: MascotExpression;
  size?: number | string;
  /** Animation de repos (flottement). Coupée si les animations sont désactivées. */
  animated?: boolean;
  /** Masque l'ombre au sol (version détourée dans une carte). */
  grounded?: boolean;
  title?: string;
  className?: string;
}

const FUR = '#2EC4B6';
const FUR_LIGHT = '#8BEBDD';
const FUR_DEEP = '#0F7C78';
const FUR_DARKEST = '#0A5552';
const CREAM = '#F7EBD3';
const CREAM_SHADE = '#E3CFA8';
const INK = '#1F2A2E';
const IRIS = '#F2A93B';

/** Contour de fourrure : ellipse dont certains arcs portent de petites mèches. */
function furryEllipse(
  cx: number,
  cy: number,
  rx: number,
  ry: number,
  tufts: Array<[number, number]>,
  tuftSize = 6,
  steps = 72,
) {
  const pts: Array<[number, number]> = [];
  for (let i = 0; i < steps; i++) {
    const a = (i / steps) * Math.PI * 2;
    const deg = (a * 180) / Math.PI;
    const degAlt = deg - 360;
    const inTuft = tufts.some(([from, to]) => (deg >= from && deg <= to) || (degAlt >= from && degAlt <= to));
    const bump = inTuft ? (i % 3 === 0 ? tuftSize : 0) : 0;
    pts.push([cx + Math.cos(a) * (rx + bump), cy + Math.sin(a) * (ry + bump)]);
  }
  let d = `M ${pts[0][0].toFixed(1)} ${pts[0][1].toFixed(1)}`;
  for (let i = 0; i < pts.length; i++) {
    const p = pts[(i + 1) % pts.length];
    const n = pts[(i + 2) % pts.length];
    const mx = (p[0] + n[0]) / 2;
    const my = (p[1] + n[1]) / 2;
    d += ` Q ${p[0].toFixed(1)} ${p[1].toFixed(1)} ${mx.toFixed(1)} ${my.toFixed(1)}`;
  }
  return d + ' Z';
}

// Angles en degrés (0 = droite, 90 = bas). Mèches aux joues et sur le sommet du crâne.
const HEAD_PATH = furryEllipse(
  130,
  112,
  74,
  64,
  [
    [140, 205],
    [-25, 40],
    [255, 285],
  ],
  5,
);
const BODY_PATH = furryEllipse(
  130,
  202,
  54,
  48,
  [
    [150, 190],
    [-10, 30],
  ],
  4,
);

interface EyeSpec {
  cx: number;
  cy: number;
  /** Part de l'œil couverte par la paupière (0–1). */
  lid: number;
  /** Inclinaison de la paupière, en unités (positif = côté extérieur plus haut). */
  tilt: number;
  look: number;
  mode: 'open' | 'wink' | 'happy' | 'sleep' | 'wide';
  side: 'left' | 'right';
  clip: string;
}

function Eye({ cx, cy, lid, tilt, look, mode, side, clip }: EyeSpec) {
  if (mode === 'wink' || mode === 'happy') {
    // Œil fermé souriant : arc vers le haut
    return (
      <path
        d={`M ${cx - 13} ${cy + 3} Q ${cx} ${cy - 11} ${cx + 13} ${cy + 3}`}
        fill="none"
        stroke={INK}
        strokeWidth={4.2}
        strokeLinecap="round"
      />
    );
  }
  if (mode === 'sleep') {
    return (
      <path
        d={`M ${cx - 12} ${cy + 1} Q ${cx} ${cy + 8} ${cx + 12} ${cy + 1}`}
        fill="none"
        stroke={INK}
        strokeWidth={3.6}
        strokeLinecap="round"
      />
    );
  }
  const ry = mode === 'wide' ? 19 : 16;
  const rx = mode === 'wide' ? 16 : 15;
  const irisR = mode === 'wide' ? 8.5 : 10;
  const outer = side === 'left' ? -1 : 1;
  const lidY = cy - ry + lid * ry * 2;
  return (
    <g>
      <clipPath id={clip}>
        <ellipse cx={cx} cy={cy} rx={rx} ry={ry} />
      </clipPath>
      <ellipse cx={cx} cy={cy} rx={rx} ry={ry} fill="#FFFDF7" />
      <g clipPath={`url(#${clip})`}>
        <circle cx={cx + look} cy={cy + 2} r={irisR} fill={IRIS} />
        <circle cx={cx + look} cy={cy + 2} r={irisR} fill="url(#mascot-iris-shade)" />
        <circle cx={cx + look} cy={cy + 2} r={irisR * 0.48} fill={INK} />
        <circle cx={cx + look - 3} cy={cy - 2} r={2.6} fill="#fff" />
        <circle cx={cx + look + 3.5} cy={cy + 5} r={1.2} fill="#fff" opacity={0.8} />
        {lid > 0 && (
          <>
            <path
              d={`M ${cx - rx - 2} ${lidY - tilt * -outer} L ${cx + rx + 2} ${lidY - tilt * outer} L ${cx + rx + 2} ${cy - ry - 4} L ${cx - rx - 2} ${cy - ry - 4} Z`}
              fill={FUR}
            />
            <path
              d={`M ${cx - rx - 2} ${lidY - tilt * -outer} L ${cx + rx + 2} ${lidY - tilt * outer}`}
              stroke={INK}
              strokeWidth={3.4}
              strokeLinecap="round"
            />
          </>
        )}
      </g>
      <ellipse cx={cx} cy={cy} rx={rx} ry={ry} fill="none" stroke={INK} strokeWidth={1.6} opacity={0.35} />
    </g>
  );
}

const POSES: Record<
  MascotExpression,
  {
    left: Omit<EyeSpec, 'cx' | 'cy' | 'side' | 'clip'>;
    right: Omit<EyeSpec, 'cx' | 'cy' | 'side' | 'clip'>;
    browL: string;
    browR: string;
    ears: [number, number];
    tilt: number;
  }
> = {
  malice: {
    left: { lid: 0.42, tilt: 3, look: 4, mode: 'open' },
    right: { lid: 0.3, tilt: -2, look: 4, mode: 'open' },
    browL: 'M 88 88 Q 103 82 118 89',
    browR: 'M 142 82 Q 158 66 174 78',
    ears: [10, -4],
    tilt: -5,
  },
  wink: {
    left: { lid: 0, tilt: 0, look: 0, mode: 'wink' },
    right: { lid: 0.18, tilt: -1, look: 3, mode: 'open' },
    browL: 'M 88 92 Q 103 90 118 94',
    browR: 'M 142 80 Q 158 66 174 76',
    ears: [6, -8],
    tilt: -7,
  },
  laugh: {
    left: { lid: 0, tilt: 0, look: 0, mode: 'happy' },
    right: { lid: 0, tilt: 0, look: 0, mode: 'happy' },
    browL: 'M 88 86 Q 103 76 118 84',
    browR: 'M 142 84 Q 157 76 172 86',
    ears: [-6, 6],
    tilt: 3,
  },
  victory: {
    left: { lid: 0, tilt: 0, look: 0, mode: 'happy' },
    right: { lid: 0, tilt: 0, look: 0, mode: 'happy' },
    browL: 'M 88 82 Q 103 72 118 80',
    browR: 'M 142 80 Q 157 72 172 82',
    ears: [8, -8],
    tilt: 0,
  },
  surprise: {
    left: { lid: 0, tilt: 0, look: 0, mode: 'wide' },
    right: { lid: 0, tilt: 0, look: 0, mode: 'wide' },
    browL: 'M 86 80 Q 103 66 118 78',
    browR: 'M 142 78 Q 157 66 174 80',
    ears: [16, -16],
    tilt: 0,
  },
  smug: {
    left: { lid: 0.5, tilt: 2, look: -5, mode: 'open' },
    right: { lid: 0.5, tilt: -3, look: -5, mode: 'open' },
    browL: 'M 88 86 Q 103 82 118 88',
    browR: 'M 142 80 Q 158 68 174 80',
    ears: [12, 2],
    tilt: 6,
  },
  sleepy: {
    left: { lid: 0, tilt: 0, look: 0, mode: 'sleep' },
    right: { lid: 0, tilt: 0, look: 0, mode: 'sleep' },
    browL: 'M 88 92 Q 103 90 118 92',
    browR: 'M 142 92 Q 157 90 172 92',
    ears: [-22, 22],
    tilt: 8,
  },
};

function Mouth({ expression }: { expression: MascotExpression }) {
  switch (expression) {
    case 'laugh':
    case 'victory':
      return (
        <g>
          <path d="M 110 148 Q 130 146 150 146 Q 148 172 130 172 Q 112 172 110 148 Z" fill="#3A1820" />
          <path d="M 118 164 Q 130 156 142 164 Q 138 171 130 171 Q 122 171 118 164 Z" fill="#E86C7E" />
          <path d="M 138 147 L 142 147 L 140 153 Z" fill="#fff" />
        </g>
      );
    case 'surprise':
      return <ellipse cx={130} cy={156} rx={7} ry={9} fill="#3A1820" />;
    case 'sleepy':
      return <path d="M 122 155 Q 130 158 138 155" fill="none" stroke={INK} strokeWidth={3} strokeLinecap="round" />;
    case 'smug':
      return (
        <g>
          <path d="M 114 154 Q 128 158 148 146" fill="none" stroke={INK} strokeWidth={3.4} strokeLinecap="round" />
          <path d="M 147 145 Q 151 145 150 149" fill="none" stroke={INK} strokeWidth={2.4} strokeLinecap="round" />
        </g>
      );
    default:
      // Sourire espiègle asymétrique, petite canine
      return (
        <g>
          <path d="M 112 150 Q 128 162 150 146" fill="none" stroke={INK} strokeWidth={3.6} strokeLinecap="round" />
          <path d="M 139 153.5 L 144 151 L 142.5 157 Z" fill="#fff" stroke={INK} strokeWidth={0.8} strokeLinejoin="round" />
          <path d="M 149 145 Q 153 144 153 149" fill="none" stroke={INK} strokeWidth={2.4} strokeLinecap="round" />
        </g>
      );
  }
}

function Arms({ expression }: { expression: MascotExpression }) {
  const paw = (cx: number, cy: number, r = 13, key?: string) => (
    <g key={key}>
      <circle cx={cx} cy={cy} r={r} fill="url(#mascot-fur)" />
      <circle cx={cx} cy={cy} r={r} fill="none" stroke={FUR_DEEP} strokeWidth={1.2} opacity={0.5} />
      <path d={`M ${cx - 4} ${cy + r - 5} l 0 -4 M ${cx + 2} ${cy + r - 4} l 0 -4`} stroke={FUR_DEEP} strokeWidth={1.6} strokeLinecap="round" />
    </g>
  );
  const arm = (d: string, key: string) => (
    <path key={key} d={d} fill="none" stroke="url(#mascot-fur)" strokeWidth={18} strokeLinecap="round" />
  );
  switch (expression) {
    case 'wink':
      return (
        <g>
          {paw(84, 214, 12)}
          {arm('M 176 196 Q 198 184 210 166', 'a')}
          <g className="mascot__point">
            {paw(212, 162, 12)}
            <path d="M 216 152 Q 226 136 232 128" stroke="url(#mascot-fur)" strokeWidth={8} strokeLinecap="round" fill="none" />
            <circle cx={232} cy={128} r={4} fill={FUR_LIGHT} />
          </g>
        </g>
      );
    case 'laugh':
      return (
        <g className="mascot__rub">
          {paw(118, 226, 12)}
          {paw(142, 224, 12)}
        </g>
      );
    case 'victory':
      return (
        <g>
          {arm('M 88 186 Q 72 164 66 142', 'l')}
          {arm('M 172 186 Q 188 164 194 142', 'r')}
          {paw(64, 138, 12)}
          {paw(196, 138, 12)}
        </g>
      );
    case 'surprise':
      return (
        <g>
          {paw(80, 170, 12)}
          {paw(180, 170, 12)}
        </g>
      );
    case 'smug':
      // Bras croisés
      return (
        <g>
          <rect x={90} y={206} width={62} height={20} rx={10} fill="url(#mascot-fur)" transform="rotate(14 121 216)" />
          <rect x={108} y={206} width={62} height={20} rx={10} fill="url(#mascot-fur)" transform="rotate(-14 139 216)" />
          <rect x={108} y={206} width={62} height={20} rx={10} fill="none" stroke={FUR_DEEP} strokeWidth={1.2} opacity={0.55} transform="rotate(-14 139 216)" />
        </g>
      );
    default:
      return (
        <g>
          {paw(80, 214, 12)}
          {paw(180, 214, 12)}
        </g>
      );
  }
}

/** Médaillon ancien : spirale asymétrique traversée par une étincelle. */
export function Medallion({ cx = 130, cy = 196, r = 15, glow = false }: { cx?: number; cy?: number; r?: number; glow?: boolean }) {
  const s = r / 15;
  return (
    <g transform={`translate(${cx} ${cy}) scale(${s})`}>
      {glow && <circle r={30} fill="url(#mascot-glow)" className="mascot__glow" />}
      <circle r={15} fill="url(#mascot-gold)" />
      <circle r={15} fill="none" stroke="#6E4A1C" strokeWidth={1.6} />
      <circle r={11.5} fill="none" stroke="#8E6224" strokeWidth={0.9} opacity={0.8} />
      {/* spirale asymétrique : s'enroule plus serré d'un côté */}
      <path
        d="M 0.6 0.4 C 2.2 -0.4 2.4 2.2 0.4 2.8 C -2.6 3.6 -4.2 0 -2.6 -2.6 C -0.6 -5.6 5 -5 6.2 -0.8 C 7.2 3 4.6 7.4 -0.4 7.6"
        fill="none"
        stroke="#5B3B14"
        strokeWidth={1.5}
        strokeLinecap="round"
      />
      {/* étincelle qui traverse la spirale */}
      <path d="M 5.6 -8.4 L 6.6 -5.4 L 9.6 -4.4 L 6.6 -3.4 L 5.6 -0.4 L 4.6 -3.4 L 1.6 -4.4 L 4.6 -5.4 Z" fill="#FFF6D8" />
      <path d="M 3 -1.8 L -3.6 4.8" stroke="#FFF6D8" strokeWidth={0.9} strokeLinecap="round" opacity={0.9} />
      <ellipse cx={-5} cy={-7} rx={5} ry={2.6} fill="#fff" opacity={0.35} transform="rotate(-30 -5 -7)" />
    </g>
  );
}

export function Mascot({
  expression = 'malice',
  size = 220,
  animated = true,
  grounded = true,
  title = 'Innocence, la mascotte du jeu',
  className = '',
}: MascotProps) {
  const uid = useId().replace(/[^a-zA-Z0-9]/g, '');
  const pose = POSES[expression];
  const [earL, earR] = pose.ears;
  const victory = expression === 'victory';

  return (
    <svg
      viewBox="0 -34 260 314"
      width={size}
      height={typeof size === 'number' ? (size * 314) / 260 : undefined}
      role="img"
      aria-label={title}
      className={`mascot mascot--${expression} ${animated ? 'mascot--animated' : ''} ${className}`}
    >
      <defs>
        <radialGradient id="mascot-fur" cx="0.35" cy="0.3" r="0.85">
          <stop offset="0" stopColor={FUR_LIGHT} />
          <stop offset="0.45" stopColor={FUR} />
          <stop offset="1" stopColor={FUR_DEEP} />
        </radialGradient>
        <radialGradient id="mascot-body" cx="0.4" cy="0.25" r="0.9">
          <stop offset="0" stopColor="#5ED8CB" />
          <stop offset="0.55" stopColor={FUR} />
          <stop offset="1" stopColor={FUR_DARKEST} />
        </radialGradient>
        <radialGradient id="mascot-cream" cx="0.4" cy="0.3" r="0.8">
          <stop offset="0" stopColor="#FFF8EA" />
          <stop offset="0.7" stopColor={CREAM} />
          <stop offset="1" stopColor={CREAM_SHADE} />
        </radialGradient>
        <linearGradient id="mascot-ear-inner" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#F9C9B4" />
          <stop offset="1" stopColor="#EFA48F" />
        </linearGradient>
        <radialGradient id="mascot-gold" cx="0.35" cy="0.3" r="0.8">
          <stop offset="0" stopColor="#FFE9A8" />
          <stop offset="0.55" stopColor="#D4A24C" />
          <stop offset="1" stopColor="#8E6224" />
        </radialGradient>
        <radialGradient id="mascot-glow">
          <stop offset="0" stopColor="#FFE9A8" stopOpacity="0.9" />
          <stop offset="1" stopColor="#FFE9A8" stopOpacity="0" />
        </radialGradient>
        <radialGradient id="mascot-iris-shade" cx="0.5" cy="0.2" r="0.7">
          <stop offset="0.5" stopColor="#000" stopOpacity="0" />
          <stop offset="1" stopColor="#7A3D06" stopOpacity="0.55" />
        </radialGradient>
        <linearGradient id={`rim-${uid}`} x1="0" y1="0" x2="1" y2="0.3">
          <stop offset="0.55" stopColor="#CFFFF7" stopOpacity="0" />
          <stop offset="1" stopColor="#CFFFF7" stopOpacity="0.9" />
        </linearGradient>
        <filter id={`soft-${uid}`} x="-20%" y="-20%" width="140%" height="140%">
          <feGaussianBlur stdDeviation="6" />
        </filter>
      </defs>

      {grounded && <ellipse cx={130} cy={266} rx={64} ry={9} fill="#04161A" opacity={0.35} className="mascot__shadow" />}

      <g className="mascot__float">
        <g transform={`rotate(${pose.tilt} 130 250)`}>
          {/* Queue en spirale, rappel du médaillon */}
          <path
            d="M 176 232 C 214 236 236 212 226 190 C 218 172 196 178 200 194 C 203 204 214 202 214 196"
            fill="none"
            stroke="url(#mascot-body)"
            strokeWidth={9}
            strokeLinecap="round"
          />
          <circle cx={214} cy={194} r={6} fill={CREAM} />

          {/* Oreilles */}
          <g className="mascot__ear mascot__ear--left" transform={`rotate(${earL} 92 84)`}>
            <path d="M 96 76 C 66 46 34 16 12 4 C 16 32 34 74 74 106 Z" fill="url(#mascot-fur)" />
            <path d="M 90 80 C 66 56 42 32 26 22 C 30 42 44 72 74 96 Z" fill="url(#mascot-ear-inner)" />
            <path d="M 12 4 C 18 10 22 16 24 22" stroke={CREAM} strokeWidth={3} strokeLinecap="round" fill="none" />
          </g>
          <g className="mascot__ear mascot__ear--right" transform={`rotate(${earR} 168 84)`}>
            <path d="M 164 76 C 194 46 226 16 248 4 C 244 32 226 74 186 106 Z" fill="url(#mascot-fur)" />
            <path d="M 170 80 C 194 56 218 32 234 22 C 230 42 216 72 186 96 Z" fill="url(#mascot-ear-inner)" />
            <path d="M 248 4 C 242 10 238 16 236 22" stroke={CREAM} strokeWidth={3} strokeLinecap="round" fill="none" />
          </g>

          {/* Corps */}
          <path d={BODY_PATH} fill="url(#mascot-body)" />
          <ellipse cx={130} cy={214} rx={33} ry={28} fill="url(#mascot-cream)" />
          <ellipse cx={108} cy={246} rx={17} ry={10} fill={FUR_DEEP} />
          <ellipse cx={152} cy={246} rx={17} ry={10} fill={FUR_DEEP} />
          <ellipse cx={104} cy={243} rx={7} ry={3} fill={FUR} opacity={0.6} />
          <ellipse cx={148} cy={243} rx={7} ry={3} fill={FUR} opacity={0.6} />

          {/* Ombre portée de la tête sur le corps */}
          <ellipse cx={130} cy={172} rx={50} ry={12} fill={FUR_DARKEST} opacity={0.45} filter={`url(#soft-${uid})`} />

          {/* Cordon + médaillon */}
          <path d="M 104 168 Q 116 188 130 186 Q 144 188 156 168" fill="none" stroke="#6B4A2A" strokeWidth={2.2} />

          {/* Tête */}
          <g className="mascot__head">
            <path d={HEAD_PATH} fill="url(#mascot-fur)" />
            <path d={HEAD_PATH} fill="none" stroke={`url(#rim-${uid})`} strokeWidth={3.5} />
            {/* Mèches de fourrure */}
            <path d="M 118 52 Q 124 36 136 44 Q 132 50 140 52" fill="none" stroke={FUR_LIGHT} strokeWidth={3} strokeLinecap="round" />
            <path d="M 96 66 Q 100 60 106 62 M 154 62 Q 160 58 164 64" fill="none" stroke={FUR_LIGHT} strokeWidth={2} strokeLinecap="round" opacity={0.7} />
            {/* Marques de peau fantastique sur le front */}
            <circle cx={122} cy={70} r={3} fill={FUR_DEEP} opacity={0.7} />
            <circle cx={130} cy={66} r={3.6} fill={FUR_DEEP} opacity={0.7} />
            <circle cx={138} cy={70} r={3} fill={FUR_DEEP} opacity={0.7} />
            {/* Masque crème */}
            <path
              d="M 82 128 Q 86 100 106 98 Q 120 98 130 108 Q 140 98 154 98 Q 174 100 178 128 Q 178 166 130 172 Q 82 166 82 128 Z"
              fill="url(#mascot-cream)"
            />
            {/* Joues */}
            <ellipse cx={94} cy={142} rx={10} ry={6} fill="#F08A8A" opacity={0.35} />
            <ellipse cx={166} cy={142} rx={10} ry={6} fill="#F08A8A" opacity={0.35} />

            <Eye cx={106} cy={118} side="left" clip={`eyeL-${uid}`} {...pose.left} />
            <Eye cx={154} cy={118} side="right" clip={`eyeR-${uid}`} {...pose.right} />

            <path d={pose.browL} fill="none" stroke={FUR_DARKEST} strokeWidth={5} strokeLinecap="round" />
            <path d={pose.browR} fill="none" stroke={FUR_DARKEST} strokeWidth={5} strokeLinecap="round" />

            {/* Nez */}
            <path d="M 123 134 Q 130 130 137 134 Q 136 141 130 142 Q 124 141 123 134 Z" fill={INK} />
            <ellipse cx={128} cy={134.5} rx={2.4} ry={1.2} fill="#fff" opacity={0.6} />

            <Mouth expression={expression} />
          </g>

          <Medallion cx={130} cy={194} r={victory ? 17 : 15} glow={victory} />
          <Arms expression={expression} />

          {expression === 'sleepy' && (
            <g className="mascot__zzz" fill={CREAM} fontFamily="var(--font-display, serif)" fontStyle="italic">
              <text x={196} y={70} fontSize={22}>z</text>
              <text x={212} y={50} fontSize={16}>z</text>
            </g>
          )}
        </g>
      </g>
    </svg>
  );
}
