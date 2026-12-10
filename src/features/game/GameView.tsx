import { useEffect, useRef } from 'react';
import { LuCheck, LuHand, LuFlaskConical } from 'react-icons/lu';
import { Mascot, type MascotExpression } from '../../components/mascot/Mascot';
import { Button } from '../../components/ui/Button';
import { GameMenu } from '../../components/ui/Nav';
import { navigate } from '../../lib/router';
import { play, vibrate } from '../../lib/sound';
import { GameCard, JokerTokens, MascotSays, PlayerChip, TimerRing } from '../../components/ui/GameBits';
import type { Level } from '../../lib/levels';
import { FORMAT_LABEL, useCountdown, type useDemoGame } from './demoEngine';

type Game = ReturnType<typeof useDemoGame>;

/** « de Léa », mais « d’Inès » : élision devant une voyelle ou un h muet. */
export function de(name: string) {
  return /^[aeiouyhàâéèêëîïôûüAEIOUYHÀÂÉÈÊËÎÏÔÛÜ]/.test(name) ? `d’${name}` : `de ${name}`;
}

export function GameView({ state, dispatch, level }: { state: Game['state']; dispatch: Game['dispatch']; level: Level }) {
  if (state.phase === 'intro') return <LevelIntro level={level} onGo={() => dispatch({ type: 'beginLevel' })} />;
  if (state.phase === 'levelEnd') return <LevelEnd state={state} dispatch={dispatch} />;
  return <Turn state={state} dispatch={dispatch} level={level} />;
}

const quit = () => navigate('/');

function LevelIntro({ level, onGo }: { level: Level; onGo: () => void }) {
  const go = useRef(onGo);
  go.current = onGo;
  useEffect(() => {
    play('level');
    const laugh = level.id >= 3 ? setTimeout(() => play('giggle'), 1300) : undefined;
    const t = setTimeout(() => go.current(), 4600);
    return () => {
      clearTimeout(t);
      clearTimeout(laugh);
    };
  }, [level.id]);
  const expression: MascotExpression = level.id >= 4 ? 'laugh' : level.id === 3 ? 'wink' : 'malice';
  return (
    <main className="screen level-intro" key={level.id}>
      <div className="topbar topbar--end">
        <GameMenu onQuit={quit} />
      </div>
      <div className="level-intro__stage">
        <p className="level-intro__step tabular">Niveau {level.id} sur 5</p>
        <h1 className="level-intro__name">{level.name}</h1>
        <Mascot expression={expression} size={200} />
        <p className="level-intro__line">{level.intro}</p>
      </div>
      <Button variant="level" size="lg" block onClick={onGo}>
        Tirer la première carte
      </Button>
    </main>
  );
}

function Turn({ state, dispatch, level }: { state: Game['state']; dispatch: Game['dispatch']; level: Level }) {
  const t = state.turn;
  const remaining = useCountdown(t?.endsAt ?? null, () => dispatch({ type: 'timeout' }));
  const you0 = state.players.find((p) => p.isYou);
  const turnKey = t ? `${t.card.id}-${t.targetId}` : '';
  const mineNow = !!t && !!you0 && (t.targetId ? t.targetId === you0.id : true);

  // Sons : révélation de la carte, puis signal « à toi » (son + vibration)
  useEffect(() => {
    if (!turnKey) return;
    play('reveal');
    const id = mineNow ? setTimeout(() => {
      play('yourTurn');
      vibrate([70, 50, 110]);
    }, 450) : undefined;
    return () => clearTimeout(id);
  }, [turnKey]); // eslint-disable-line react-hooks/exhaustive-deps

  // Tic-tac des 5 dernières secondes
  const lastTick = useRef<number | null>(null);
  const sec = Math.ceil(remaining);
  useEffect(() => {
    if (!t?.endsAt || sec > 5 || sec <= 0 || lastTick.current === sec) return;
    lastTick.current = sec;
    play('tick');
  }, [sec, t?.endsAt]);

  // Sons des résultats d'action (points, joker, refus, temps écoulé)
  useEffect(() => {
    if (state.flash?.sfx) play(state.flash.sfx);
  }, [state.flash?.key]); // eslint-disable-line react-hooks/exhaustive-deps

  if (!t) return null;

  const you = state.players.find((p) => p.isYou)!;
  const target = t.targetId ? state.players.find((p) => p.id === t.targetId) : null;
  const yourTurn = t.targetId ? t.targetId === you.id : you.status === 'connected';
  const youActed = !!t.acted[you.id];
  const levelCards = state.deck.filter((c) => c.level === t.card.level);
  const pos = levelCards.findIndex((c) => c.id === t.card.id) + 1;
  const allDone = (t.targetId ? [t.targetId] : state.players.filter((p) => p.status === 'connected').map((p) => p.id)).every((id) => t.acted[id]);

  const announce = target
    ? target.isYou
      ? t.passedFromId
        ? 'Joker reçu : la carte est pour toi.'
        : 'À toi de jouer.'
      : `Au tour ${de(target.nickname)}.`
    : t.card.kind === 'surprise'
      ? 'Carte surprise ! Tout le monde participe.'
      : 'Tout le monde joue.';
  const expression: MascotExpression = t.card.kind === 'surprise' ? 'surprise' : target?.isYou ? 'wink' : level.id >= 4 ? 'laugh' : 'malice';

  return (
    <main className="screen turn">
      <header className="turn__head">
        <GameMenu onQuit={quit} />
        <div className="turn__title">
          <p className="turn__level">{level.name}</p>
          <p className="turn__count muted tabular">
            Carte {pos} sur {levelCards.length}
          </p>
        </div>
        <TimerRing remaining={t.endsAt ? remaining : allDone ? 0 : t.totalSeconds} total={t.totalSeconds} />
      </header>

      <ul className="turn__players" aria-label="Scores">
        {state.players.map((p) => (
          <li key={p.id}>
            <PlayerChip compact nickname={p.nickname} avatarId={p.avatarId} score={p.score} jokers={p.jokers} status={p.status} active={t.targetId ? p.id === t.targetId : !t.acted[p.id]} you={p.isYou} />
          </li>
        ))}
      </ul>

      <section className="turn__table">
        <div className="turn__announce">
          <Mascot expression={expression} size={92} grounded={false} />
          <p className="turn__announce-text">{announce}</p>
        </div>
        <GameCard revealKey={`${t.card.id}-${t.targetId}`} level={level} kind={t.card.kind} format={FORMAT_LABEL[t.card.format]} text={t.card.text} points={t.card.points} personal={t.card.personal} />
      </section>

      {state.flash && (
        <p key={state.flash.key} className={`flash flash--${state.flash.tone}`} role="status">
          {state.flash.text}
        </p>
      )}

      <div className="turn__actions">
        {yourTurn && !youActed && !allDone ? (
          <>
            <Button variant="level" size="lg" block icon={<LuCheck />} onClick={() => dispatch({ type: 'act', playerId: you.id, outcome: 'success' })}>
              {t.card.kind === 'challenge' ? 'Défi relevé' : 'J’ai répondu'}
            </Button>
            <div className="turn__secondary">
              <Button variant="quiet" disabled={you.jokers === 0} onClick={() => dispatch({ type: 'act', playerId: you.id, outcome: 'joker' })}>
                <span className="joker-btn">
                  Joker <JokerTokens left={you.jokers} size="sm" />
                </span>
              </Button>
              {t.card.personal && (
                <Button variant="quiet" icon={<LuHand />} onClick={() => dispatch({ type: 'act', playerId: you.id, outcome: 'refusal' })}>
                  Je passe
                </Button>
              )}
            </div>
          </>
        ) : (
          <MascotSays expression={allDone ? 'smug' : 'sleepy'} size={64}>
            {allDone ? 'Carte suivante…' : target ? `${target.nickname} réfléchit…` : 'On attend les autres…'}
          </MascotSays>
        )}
        <button className="demo-link" onClick={() => dispatch({ type: 'finish' })}>
          <LuFlaskConical aria-hidden="true" /> Démo : aller à l’écran final
        </button>
      </div>
    </main>
  );
}

function LevelEnd({ state, dispatch }: { state: Game['state']; dispatch: Game['dispatch'] }) {
  useEffect(() => play('levelEnd'), []);
  const you = state.players.find((p) => p.isYou)!;
  const ranked = [...state.players].sort((a, b) => b.score - a.score);
  const youReady = state.levelReady.includes(you.id);
  return (
    <main className="screen level-end">
      <div className="topbar">
        <h1 className="page-title">Niveau terminé</h1>
        <GameMenu onQuit={quit} />
      </div>
      <MascotSays expression="laugh">La température monte. Tout le monde suit ?</MascotSays>
      <ol className="level-end__ranking">
        {ranked.map((p) => (
          <li key={p.id}>
            <PlayerChip nickname={p.nickname} avatarId={p.avatarId} score={p.score} jokers={p.jokers} ready={state.levelReady.includes(p.id)} status={p.status} you={p.isYou} />
          </li>
        ))}
      </ol>
      <div className="lobby__footer">
        <Button variant="level" size="lg" block disabled={youReady} onClick={() => dispatch({ type: 'levelReady', playerId: you.id })}>
          {youReady ? 'En attente des autres joueurs' : 'Je suis prêt pour la suite'}
        </Button>
        <p className="muted level-end__note">Le niveau suivant se débloque quand tous les joueurs connectés sont prêts.</p>
      </div>
    </main>
  );
}
