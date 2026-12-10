import { useId } from 'react';
import { lighten, mix, shade } from '../../lib/color';
import { getAvatar, type AvatarDef } from './avatars';

const INK = '#1F2A2E';

interface AvatarProps {
  id?: string;
  size?: number;
  /** Fond circulaire teinté (désactiver pour un rendu détouré). */
  framed?: boolean;
  className?: string;
}

function Ears({ a, fur }: { a: AvatarDef; fur: string }) {
  const inner = lighten(a.color, 0.45);
  switch (a.ears) {
    case 'pointy':
      return (
        <g>
          <path d="M 34 52 L 26 14 L 54 38 Z" fill={fur} />
          <path d="M 37 46 L 32 24 L 49 39 Z" fill={inner} />
          <path d="M 86 52 L 94 14 L 66 38 Z" fill={fur} />
          <path d="M 83 46 L 88 24 L 71 39 Z" fill={inner} />
        </g>
      );
    case 'round':
      return (
        <g>
          <circle cx={34} cy={36} r={13} fill={fur} />
          <circle cx={34} cy={36} r={7} fill={inner} />
          <circle cx={86} cy={36} r={13} fill={fur} />
          <circle cx={86} cy={36} r={7} fill={inner} />
        </g>
      );
    case 'floppy':
      return (
        <g>
          <path d="M 38 44 C 22 44 14 66 20 86 C 26 92 34 84 36 70 Z" fill={shade(a.color, 0.15)} />
          <path d="M 82 44 C 98 44 106 66 100 86 C 94 92 86 84 84 70 Z" fill={shade(a.color, 0.15)} />
        </g>
      );
    case 'horns':
      return (
        <g fill={a.accent}>
          <path d="M 42 40 C 34 28 34 16 42 10 C 42 20 48 28 52 34 Z" />
          <path d="M 78 40 C 86 28 86 16 78 10 C 78 20 72 28 68 34 Z" />
        </g>
      );
    case 'antenna':
      return (
        <g>
          <path d="M 50 36 Q 44 22 36 16" stroke={shade(a.color, 0.3)} strokeWidth={3} fill="none" strokeLinecap="round" />
          <path d="M 70 36 Q 76 22 84 16" stroke={shade(a.color, 0.3)} strokeWidth={3} fill="none" strokeLinecap="round" />
          <circle cx={36} cy={16} r={5} fill={a.accent} />
          <circle cx={84} cy={16} r={5} fill={a.accent} />
        </g>
      );
    case 'leaf':
      return (
        <g>
          <path d="M 60 36 Q 60 26 62 20" stroke={a.accent} strokeWidth={3} fill="none" strokeLinecap="round" />
          <path d="M 62 22 C 70 10 86 12 88 16 C 82 26 70 28 62 22 Z" fill={a.accent} />
          <path d="M 62 22 C 54 12 42 14 40 18 C 46 26 56 26 62 22 Z" fill={lighten(a.accent, 0.25)} />
        </g>
      );
    case 'fins':
      return (
        <g fill={a.accent}>
          {[0, 1, 2].map((i) => (
            <g key={i}>
              <ellipse cx={26 - i * 2} cy={46 + i * 10} rx={10} ry={4} transform={`rotate(${-30 + i * 25} ${26 - i * 2} ${46 + i * 10})`} />
              <ellipse cx={94 + i * 2} cy={46 + i * 10} rx={10} ry={4} transform={`rotate(${30 - i * 25} ${94 + i * 2} ${46 + i * 10})`} />
            </g>
          ))}
        </g>
      );
    case 'tuft':
      return <path d="M 50 36 C 46 22 56 12 64 16 C 60 20 62 24 66 22 C 72 20 74 28 70 36 Z" fill={shade(a.color, 0.2)} />;
  }
}

function Eyes({ a }: { a: AvatarDef }) {
  const pupil = (cx: number, cy: number, r: number) => (
    <g>
      <circle cx={cx} cy={cy} r={r} fill={INK} />
      <circle cx={cx - r * 0.35} cy={cy - r * 0.35} r={r * 0.32} fill="#fff" />
    </g>
  );
  switch (a.eyes) {
    case 'dot':
      return (
        <g>
          {pupil(48, 62, 4)}
          {pupil(72, 62, 4)}
        </g>
      );
    case 'cyclops':
      return (
        <g>
          <circle cx={60} cy={60} r={12} fill="#FFFDF7" />
          {pupil(61, 61, 6.5)}
        </g>
      );
    case 'sleepy':
      return (
        <g>
          {[48, 72].map((x) => (
            <g key={x}>
              <circle cx={x} cy={62} r={7} fill="#FFFDF7" />
              <circle cx={x} cy={64} r={4} fill={INK} />
              <path d={`M ${x - 8} 61 L ${x + 8} 61 L ${x + 8} 53 L ${x - 8} 53 Z`} fill={mix(a.color, '#ffffff', 0.05)} />
              <path d={`M ${x - 8} 61 L ${x + 8} 61`} stroke={INK} strokeWidth={2} strokeLinecap="round" />
            </g>
          ))}
        </g>
      );
    case 'sparkle':
      return (
        <g>
          {[48, 72].map((x) => (
            <g key={x}>
              <circle cx={x} cy={62} r={8} fill={INK} />
              <path d={`M ${x - 3} 56 l 1.2 2.6 l 2.6 1.2 l -2.6 1.2 l -1.2 2.6 l -1.2 -2.6 l -2.6 -1.2 l 2.6 -1.2 Z`} fill="#fff" />
              <circle cx={x + 3} cy={66} r={1.4} fill="#fff" />
            </g>
          ))}
        </g>
      );
    case 'glasses':
      return (
        <g>
          {pupil(48, 62, 4.5)}
          {pupil(72, 62, 4.5)}
          <circle cx={48} cy={62} r={10} fill="#ffffff" fillOpacity={0.18} stroke={INK} strokeWidth={2.4} />
          <circle cx={72} cy={62} r={10} fill="#ffffff" fillOpacity={0.18} stroke={INK} strokeWidth={2.4} />
          <path d="M 58 61 Q 60 58 62 61" stroke={INK} strokeWidth={2.4} fill="none" />
        </g>
      );
    default:
      return (
        <g>
          <circle cx={48} cy={62} r={7.5} fill="#FFFDF7" />
          <circle cx={72} cy={62} r={7.5} fill="#FFFDF7" />
          {pupil(49, 63, 4.6)}
          {pupil(73, 63, 4.6)}
        </g>
      );
  }
}

function Mouth({ a }: { a: AvatarDef }) {
  switch (a.mouth) {
    case 'grin':
      return (
        <g>
          <path d="M 50 76 Q 60 77 70 76 Q 68 88 60 88 Q 52 88 50 76 Z" fill="#3A1820" />
          <path d="M 53 77 L 67 77 L 66 80 L 54 80 Z" fill="#fff" />
        </g>
      );
    case 'cat':
      return <path d="M 52 77 Q 56 82 60 77 Q 64 82 68 77" stroke={INK} strokeWidth={2.4} fill="none" strokeLinecap="round" />;
    case 'o':
      return <ellipse cx={60} cy={80} rx={4} ry={5} fill="#3A1820" />;
    case 'tongue':
      return (
        <g>
          <path d="M 51 76 Q 60 84 69 76" stroke={INK} strokeWidth={2.4} fill="none" strokeLinecap="round" />
          <path d="M 57 79 Q 57 87 61 87 Q 65 87 64 79 Z" fill="#E86C7E" />
        </g>
      );
    case 'fang':
      return (
        <g>
          <path d="M 51 77 Q 60 83 70 75" stroke={INK} strokeWidth={2.4} fill="none" strokeLinecap="round" />
          <path d="M 63 79.5 L 66.5 78 L 65.5 82.5 Z" fill="#fff" />
        </g>
      );
    default:
      return <path d="M 51 76 Q 60 84 69 76" stroke={INK} strokeWidth={2.4} fill="none" strokeLinecap="round" />;
  }
}

function Extra({ a }: { a: AvatarDef }) {
  switch (a.extra) {
    case 'freckles':
      return (
        <g fill={shade(a.color, 0.35)} opacity={0.6}>
          {[[40, 72], [44, 75], [37, 76], [80, 72], [76, 75], [83, 76]].map(([x, y]) => (
            <circle key={`${x}-${y}`} cx={x} cy={y} r={1.3} />
          ))}
        </g>
      );
    case 'scarf':
      return (
        <g>
          <path d="M 34 94 Q 60 104 86 94 L 88 102 Q 60 114 32 102 Z" fill={a.accent} />
          <path d="M 70 102 L 76 120 L 66 120 L 64 104 Z" fill={shade(a.accent, 0.15)} />
        </g>
      );
    case 'flower':
      return (
        <g transform="translate(82 40)">
          {[0, 72, 144, 216, 288].map((r) => (
            <ellipse key={r} cx={0} cy={-6} rx={4} ry={6} fill="#FFF3E6" transform={`rotate(${r})`} />
          ))}
          <circle r={4} fill={a.accent} />
        </g>
      );
    case 'bow':
      return (
        <g transform="translate(78 34)">
          <path d="M 0 0 L -12 -7 L -12 7 Z" fill={a.accent} />
          <path d="M 0 0 L 12 -7 L 12 7 Z" fill={a.accent} />
          <circle r={3.5} fill={shade(a.accent, 0.2)} />
        </g>
      );
    case 'beanie':
      return (
        <g>
          <path d="M 32 46 C 32 22 88 22 88 46 Z" fill={a.accent} />
          <rect x={30} y={42} width={60} height={9} rx={4.5} fill={shade(a.accent, 0.2)} />
          <circle cx={60} cy={22} r={6} fill="#FFF3E6" />
        </g>
      );
    case 'stripe':
      return <path d="M 56 36 Q 60 34 64 36 L 62 50 Q 60 52 58 50 Z" fill={a.accent} />;
    case 'spots':
      return (
        <g fill={a.accent} opacity={0.75}>
          <circle cx={42} cy={46} r={3} />
          <circle cx={50} cy={42} r={2} />
          <circle cx={80} cy={48} r={2.6} />
        </g>
      );
    default:
      return null;
  }
}

/** Avatar de joueur : buste de créature dans un médaillon teinté. */
export function Avatar({ id, size = 64, framed = true, className = '' }: AvatarProps) {
  const a = getAvatar(id);
  const uid = `${a.id}-${useId().replace(/[^a-zA-Z0-9]/g, '')}`;
  const fur = `url(#av-fur-${uid})`;
  return (
    <svg viewBox="0 0 120 120" width={size} height={size} role="img" aria-label={`Avatar ${a.name}`} className={`avatar ${className}`}>
      <defs>
        <radialGradient id={`av-fur-${uid}`} cx="0.35" cy="0.3" r="0.85">
          <stop offset="0" stopColor={lighten(a.color, 0.35)} />
          <stop offset="0.5" stopColor={a.color} />
          <stop offset="1" stopColor={shade(a.color, 0.35)} />
        </radialGradient>
        <radialGradient id={`av-bg-${uid}`} cx="0.5" cy="0.35" r="0.75">
          <stop offset="0" stopColor={mix(a.color, '#0F2629', 0.45)} />
          <stop offset="1" stopColor={mix(a.color, '#0F2629', 0.8)} />
        </radialGradient>
        <clipPath id={`av-clip-${uid}`}>
          <circle cx={60} cy={60} r={58} />
        </clipPath>
      </defs>
      {framed && <circle cx={60} cy={60} r={58} fill={`url(#av-bg-${uid})`} />}
      <g clipPath={framed ? `url(#av-clip-${uid})` : undefined}>
        <Ears a={a} fur={fur} />
        {/* Épaules */}
        <ellipse cx={60} cy={122} rx={40} ry={30} fill={fur} />
        <ellipse cx={60} cy={124} rx={22} ry={18} fill={a.belly} />
        {/* Tête */}
        <ellipse cx={60} cy={64} rx={30} ry={28} fill={fur} />
        <ellipse cx={60} cy={76} rx={17} ry={11} fill={a.belly} opacity={0.9} />
        <ellipse cx={40} cy={73} rx={5} ry={3} fill="#F08A8A" opacity={0.35} />
        <ellipse cx={80} cy={73} rx={5} ry={3} fill="#F08A8A" opacity={0.35} />
        <Extra a={a} />
        <Eyes a={a} />
        <path d="M 57 70 Q 60 68 63 70 Q 62 73 60 73 Q 58 73 57 70 Z" fill={INK} />
        <Mouth a={a} />
      </g>
      {framed && <circle cx={60} cy={60} r={57} fill="none" stroke={lighten(a.color, 0.2)} strokeOpacity={0.5} strokeWidth={2} />}
    </svg>
  );
}
