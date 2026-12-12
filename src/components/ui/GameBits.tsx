import type { ReactNode } from 'react';
import { LuCrown, LuWifiOff } from 'react-icons/lu';
import { Avatar } from '../avatars/Avatar';
import { Mascot, type MascotExpression } from '../mascot/Mascot';
import type { Level } from '../../lib/levels';

/* ——— Carte de jeu ——— */
export type CardKind = 'question' | 'challenge' | 'surprise';
const KIND_LABEL: Record<CardKind, string> = { question: 'Question', challenge: 'Défi', surprise: 'Surprise' };

export function GameCard({
  level,
  kind,
  format,
  text,
  points,
  personal,
  footer,
  revealKey,
  levelLabel,
}: {
  level: Level;
  kind: CardKind;
  format?: string;
  text: string;
  points: number;
  personal?: boolean;
  footer?: ReactNode;
  /** Change à chaque nouvelle carte pour rejouer l'animation de révélation. */
  revealKey?: string | number;
  /** Remplace le nom du niveau en bas de carte (ex. « Départage »). */
  levelLabel?: string;
}) {
  return (
    <article key={revealKey} className={`game-card game-card--${kind}`} style={{ ['--card-level' as string]: level.color }}>
      <header className="game-card__head">
        <span className="game-card__kind">{KIND_LABEL[kind]}</span>
        {format && <span className="game-card__format">{format}</span>}
        {points > 0 && <span className="game-card__points tabular">+{points}</span>}
      </header>
      <p className="game-card__text">{text}</p>
      {personal && <p className="game-card__personal">Carte personnelle : tu peux la refuser librement.</p>}
      {footer && <div className="game-card__foot">{footer}</div>}
      <span className="game-card__level">{levelLabel ?? level.name}</span>
    </article>
  );
}

/* ——— Chronomètre circulaire ——— */
export function TimerRing({ remaining, total, size = 64 }: { remaining: number; total: number; size?: number }) {
  const r = 26;
  const c = 2 * Math.PI * r;
  const ratio = total > 0 ? Math.max(0, Math.min(1, remaining / total)) : 1;
  const urgent = remaining <= 5 && total > 0;
  return (
    <div className={`timer ${urgent ? 'timer--urgent' : ''}`} style={{ width: size, height: size }} role="timer" aria-label={`${Math.ceil(remaining)} secondes restantes`}>
      <svg viewBox="0 0 64 64" width={size} height={size}>
        <circle cx={32} cy={32} r={r} className="timer__track" />
        <circle cx={32} cy={32} r={r} className="timer__fill" strokeDasharray={c} strokeDashoffset={c * (1 - ratio)} transform="rotate(-90 32 32)" />
      </svg>
      <span className="timer__value tabular">{total > 0 ? Math.ceil(remaining) : '∞'}</span>
    </div>
  );
}

/* ——— Jetons de joker (visibles par tous) ——— */
export function JokerTokens({ left, total = 2, size = 'md' }: { left: number; total?: number; size?: 'sm' | 'md' }) {
  return (
    <span className={`jokers jokers--${size}`} aria-label={`${left} joker${left > 1 ? 's' : ''} sur ${total}`}>
      {Array.from({ length: total }, (_, i) => (
        <span key={i} className={`joker ${i < left ? 'is-full' : 'is-spent'}`} aria-hidden="true">
          <svg viewBox="-8 -8 16 16">
            <circle r={7} />
            <path d="M 2.6 -4.2 L 3.1 -2.7 L 4.6 -2.2 L 3.1 -1.7 L 2.6 -0.2 L 2.1 -1.7 L 0.6 -2.2 L 2.1 -2.7 Z" />
          </svg>
        </span>
      ))}
    </span>
  );
}

/* ——— Joueur ——— */
export type PresenceStatus = 'connected' | 'disconnected' | 'absent';

export function PlayerChip({
  nickname,
  avatarId,
  isHost,
  ready,
  status = 'connected',
  jokers,
  score,
  active,
  you,
  compact,
}: {
  nickname: string;
  avatarId: string;
  isHost?: boolean;
  ready?: boolean;
  status?: PresenceStatus;
  jokers?: number;
  score?: number;
  active?: boolean;
  you?: boolean;
  compact?: boolean;
}) {
  const statusLabel = status === 'connected' ? (ready === undefined ? 'Connecté' : ready ? 'Prêt' : 'Pas encore prêt') : status === 'disconnected' ? 'Déconnecté' : 'Absent';
  return (
    <div className={`player ${active ? 'is-active' : ''} ${status !== 'connected' ? 'is-away' : ''} ${compact ? 'player--compact' : ''}`}>
      <span className="player__avatar">
        <Avatar id={avatarId} size={compact ? 40 : 52} />
        {isHost && (
          <span className="player__crown" title="Hôte de la salle">
            <LuCrown aria-label="Hôte" />
          </span>
        )}
        {status !== 'connected' && (
          <span className="player__away" title={statusLabel}>
            <LuWifiOff aria-hidden="true" />
          </span>
        )}
      </span>
      <span className="player__body">
        <span className="player__name">
          {nickname}
          {you && <span className="player__you"> (toi)</span>}
        </span>
        {!compact && (
          <span className={`player__status ${ready ? 'is-ready' : ''} status--${status}`}>
            <span className="dot" aria-hidden="true" />
            {statusLabel}
          </span>
        )}
      </span>
      {(jokers !== undefined || score !== undefined) && (
        <span className="player__meta">
          {score !== undefined && <span className="player__score tabular">{score}</span>}
          {jokers !== undefined && <JokerTokens left={jokers} size="sm" />}
        </span>
      )}
    </div>
  );
}

/* ——— Mascotte qui parle ——— */
export function MascotSays({ expression = 'malice', children, size = 96 }: { expression?: MascotExpression; children: ReactNode; size?: number }) {
  return (
    <div className="mascot-says">
      <Mascot expression={expression} size={size} grounded={false} />
      <p className="mascot-says__bubble">{children}</p>
    </div>
  );
}
