import { LuRotateCcw, LuDoorOpen } from 'react-icons/lu';
import { Avatar } from '../../components/avatars/Avatar';
import { Mascot } from '../../components/mascot/Mascot';
import { useEffect } from 'react';
import { Button } from '../../components/ui/Button';
import { GameMenu } from '../../components/ui/Nav';
import { play } from '../../lib/sound';
import type { useDemoGame } from '../game/demoEngine';

type Game = ReturnType<typeof useDemoGame>;

interface BadgePreview {
  name: string;
  rarity: 'Commun' | 'Rare' | 'Épique' | 'Honorifique';
  bonus: number;
  holderIds: string[];
}

/** Aperçu des badges : les vrais critères (GAME_RULES §12) seront calculés côté serveur en Phase 5. */
function previewBadges(players: Game['state']['players']): BadgePreview[] {
  const max = Math.max(...players.map((p) => p.score));
  const out: BadgePreview[] = [];
  const bold = players.filter((p) => p.jokers === 2);
  if (bold.length) out.push({ name: 'Audacieux', rarity: 'Épique', bonus: 5, holderIds: bold.map((p) => p.id) });
  const strategist = players.filter((p) => p.jokers === 0);
  if (strategist.length) out.push({ name: 'Stratège', rarity: 'Épique', bonus: 5, holderIds: strategist.map((p) => p.id) });
  out.push({ name: 'Roi ou reine du jeu', rarity: 'Honorifique', bonus: 0, holderIds: players.filter((p) => p.score === max).map((p) => p.id) });
  return out;
}

export function ResultsView({ state, onReplay, onQuit }: { state: Game['state']; onReplay: () => void; onQuit: () => void }) {
  const badges = previewBadges(state.players);
  const bonusOf = (id: string) => badges.filter((b) => b.holderIds.includes(id)).reduce((s, b) => s + b.bonus, 0);
  const ranked = [...state.players].map((p) => ({ ...p, total: p.score + bonusOf(p.id) })).sort((a, b) => b.total - a.total);
  // Rang partagé en cas d'égalité persistante (V-11)
  const ranks = ranked.map((p) => ranked.findIndex((q) => q.total === p.total) + 1);
  const winners = ranked.filter((p) => p.total === ranked[0].total);
  const you = state.players.find((p) => p.isYou)!;
  const podiumOrder = [ranked[1], ranked[0], ranked[2]].filter(Boolean);

  useEffect(() => {
    play('victory');
    const a = setTimeout(() => play('giggle'), 1200);
    const b = setTimeout(() => play('badge'), 2000);
    return () => {
      clearTimeout(a);
      clearTimeout(b);
    };
  }, []);

  return (
    <main className="screen results">
      <div className="topbar topbar--end">
        <GameMenu onQuit={onQuit} quitNote="La partie est terminée. Tu peux quitter la salle sans risque." />
      </div>
      <section className="results__hero">
        <Mascot expression="victory" size={170} />
        <h1 className="results__title">{winners.length > 1 ? 'Égalité au sommet' : `${winners[0].nickname} remporte la partie`}</h1>
        <p className="muted">{winners.length > 1 ? 'Un mini-défi de départage sera proposé dans la version finale.' : winners[0].isYou ? 'Héhéhé… je savais que tu cachais bien ton jeu.' : `Héhéhé… ${winners[0].nickname} cachait bien son jeu.`}</p>
      </section>

      <section className="podium" aria-label="Podium">
        {podiumOrder.map((p) => {
          const rank = ranks[ranked.indexOf(p)];
          return (
            <div key={p.id} className={`podium__step podium__step--${rank}`}>
              <Avatar id={p.avatarId} size={rank === 1 ? 84 : 64} />
              <span className="podium__name">{p.nickname}</span>
              <span className="podium__block">
                <span className="podium__rank tabular">{rank}</span>
                <span className="podium__pts tabular">{p.total} pts</span>
              </span>
            </div>
          );
        })}
      </section>

      <section className="stack">
        <h2 className="section-title">Scores</h2>
        <ol className="final-scores">
          {ranked.map((p, i) => (
            <li key={p.id} className={p.isYou ? 'is-you' : ''}>
              <span className="final-scores__rank tabular">{ranks[i]}</span>
              <Avatar id={p.avatarId} size={36} />
              <span className="final-scores__name">
                {p.nickname}
                {p.isYou && <span className="muted"> (toi)</span>}
              </span>
              <span className="final-scores__detail muted tabular">
                {p.score} + {p.total - p.score} bonus
              </span>
              <span className="final-scores__total tabular">{p.total}</span>
            </li>
          ))}
        </ol>
      </section>

      <section className="stack">
        <h2 className="section-title">Badges</h2>
        <ul className="badges">
          {badges.map((b) => (
            <li key={b.name} className={`badge badge--${b.rarity === 'Honorifique' ? 'legend' : b.rarity === 'Épique' ? 'epic' : 'common'}`}>
              <span className="badge__medal" aria-hidden="true" />
              <span className="badge__body">
                <span className="badge__name">{b.name}</span>
                <span className="badge__meta">
                  {b.rarity}
                  {b.bonus ? `, +${b.bonus} points` : ', sans bonus'}
                </span>
              </span>
              <span className="badge__holders">
                {b.holderIds.map((id) => {
                  const p = state.players.find((x) => x.id === id)!;
                  return <Avatar key={id} id={p.avatarId} size={30} />;
                })}
              </span>
            </li>
          ))}
        </ul>
      </section>

      <div className="lobby__footer stack">
        {you.isHost && (
          <Button variant="turquoise" size="lg" block icon={<LuRotateCcw />} onClick={onReplay}>
            Rejouer ensemble
          </Button>
        )}
        <Button variant="ghost" size="lg" block icon={<LuDoorOpen />} onClick={onQuit}>
          Quitter la salle
        </Button>
      </div>
    </main>
  );
}
