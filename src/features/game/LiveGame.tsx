import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { LuCheck, LuDoorOpen, LuHand, LuRotateCcw, LuThumbsDown, LuThumbsUp } from 'react-icons/lu';
import { Avatar } from '../../components/avatars/Avatar';
import { Mascot, type MascotExpression } from '../../components/mascot/Mascot';
import { Button } from '../../components/ui/Button';
import { GameCard, JokerTokens, MascotSays, PlayerChip, TimerRing } from '../../components/ui/GameBits';
import { GameMenu } from '../../components/ui/Nav';
import { getLevel } from '../../lib/levels';
import { play, vibrate, type SoundName } from '../../lib/sound';
import { rememberSeen } from '../../lib/storage';
import { api, GameError, type GameTurn, type Outcome, type Snapshot, type SnapshotPlayer } from '../../lib/supabase/api';
import { de } from './GameView';

/**
 * Partie en ligne (Phase 5a). Tout l'état vient du serveur (snapshot) ; cet écran ne fait
 * qu'afficher et envoyer des intentions. Le chrono est calculé à partir de l'heure du serveur.
 */

const FORMAT_LABEL = { individual: 'Individuelle', collective: 'Collective', nomination: 'Avec nomination' } as const;

function useServerNow(offset: number, every = 200) {
  const [now, setNow] = useState(() => Date.now() + offset);
  useEffect(() => {
    setNow(Date.now() + offset);
    const id = window.setInterval(() => setNow(Date.now() + offset), every);
    return () => window.clearInterval(id);
  }, [offset, every]);
  return now;
}

interface Props {
  snapshot: Snapshot;
  roomId: string;
  clockOffset: number;
  reload: () => void;
  onQuit: () => void;
  onCloseRoom?: () => void;
}

export function LiveGame({ snapshot, roomId, clockOffset, reload, onQuit, onCloseRoom }: Props) {
  const game = snapshot.game!;
  const level = getLevel(game.turn?.level ?? game.level);
  const now = useServerNow(clockOffset);
  const [error, setError] = useState<string | null>(null);
  const flash = useResultFlash(snapshot);
  const you = snapshot.players.find((p) => p.id === snapshot.you);
  const isHost = !!you?.is_host;

  // La lueur suit le niveau
  useEffect(() => {
    const root = document.documentElement;
    root.style.setProperty('--level', level.color);
    root.style.setProperty('--level-on', level.onColor);
  }, [level.color, level.onColor]);

  const run = async (fn: () => Promise<unknown>) => {
    setError(null);
    try {
      await fn();
    } catch (e) {
      setError(e instanceof GameError ? e.message : 'Action impossible. Réessaie.');
      reload();
    }
  };

  const menu = <GameMenu onQuit={onQuit} onCloseRoom={isHost ? onCloseRoom : undefined} quitNote="Ta place reste réservée 2 minutes. Pendant ce temps, tes tours passent sans pénalité." />;

  if (snapshot.room.status === 'finished') return <LiveResults snapshot={snapshot} menu={menu} onQuit={onQuit} />;
  if (snapshot.room.status === 'level_transition') return <LiveLevelEnd snapshot={snapshot} menu={menu} onValidate={() => run(() => api.validateLevel(roomId))} error={error} />;

  const turn = game.turn;
  if (!turn) return null;
  const started = Date.parse(turn.started_at) <= now;
  if (!started && turn.index === 1) return <LiveLevelIntro levelId={turn.level} startsAt={Date.parse(turn.started_at)} now={now} menu={menu} />;

  return (
    <LiveTurn
      key={turn.id}
      snapshot={snapshot}
      turn={turn}
      now={now}
      started={started}
      roomId={roomId}
      reload={reload}
      run={run}
      error={error}
      flash={flash}
      menu={menu}
    />
  );
}

/* ─────────────── Intro de niveau ─────────────── */

function LiveLevelIntro({ levelId, startsAt, now, menu }: { levelId: number; startsAt: number; now: number; menu: ReactNode }) {
  const level = getLevel(levelId);
  useEffect(() => {
    play('level');
    const t = levelId >= 3 ? window.setTimeout(() => play('giggle'), 1300) : undefined;
    return () => window.clearTimeout(t);
  }, [levelId]);
  const expression: MascotExpression = level.id >= 4 ? 'laugh' : level.id === 3 ? 'wink' : 'malice';
  return (
    <main className="screen level-intro" key={level.id}>
      <div className="topbar topbar--end">{menu}</div>
      <div className="level-intro__stage">
        <p className="level-intro__step tabular">Niveau {level.id} sur 5</p>
        <h1 className="level-intro__name">{level.name}</h1>
        <Mascot expression={expression} size={200} />
        <p className="level-intro__line">{level.intro}</p>
        <p className="muted tabular">Première carte dans {Math.max(0, Math.ceil((startsAt - now) / 1000))} s</p>
      </div>
    </main>
  );
}

/* ─────────────── Tour ─────────────── */

function LiveTurn({
  snapshot,
  turn,
  now,
  started,
  roomId,
  reload,
  run,
  error,
  flash,
  menu,
}: {
  snapshot: Snapshot;
  turn: GameTurn;
  now: number;
  started: boolean;
  roomId: string;
  reload: () => void;
  run: (fn: () => Promise<unknown>) => Promise<void>;
  error: string | null;
  flash: Flash | null;
  menu: ReactNode;
}) {
  const game = snapshot.game!;
  const level = getLevel(turn.level);
  const byId = (id: string | null) => snapshot.players.find((p) => p.id === id);
  const you = byId(snapshot.you)!;
  const mine = turn.results.find((r) => r.player_id === you.id);
  const myPending = mine?.outcome === 'pending' && turn.status === 'active';
  const target = byId(turn.designated);
  const claimed = turn.results.find((r) => r.outcome === 'claimed');
  const iAmClaimer = claimed?.player_id === you.id;
  const concerned = turn.results.some((r) => r.player_id === you.id);
  const [sending, setSending] = useState(false);

  const endsAt = turn.ends_at ? Date.parse(turn.ends_at) : null;
  const confirmEnds = turn.confirm_ends_at ? Date.parse(turn.confirm_ends_at) : null;
  const total = endsAt ? (endsAt - Date.parse(turn.started_at)) / 1000 : 0;
  const remaining = turn.status === 'confirming' && confirmEnds ? (confirmEnds - now) / 1000 : endsAt ? (endsAt - now) / 1000 : 0;

  // Texte reçu avant la révélation (caché par le serveur) : on recharge au moment de la révélation
  const askedText = useRef(false);
  useEffect(() => {
    if (started && !turn.text && !askedText.current) {
      askedText.current = true;
      reload();
    }
  }, [started, turn.text, reload]);

  // Révélation : son, « à toi », mémoire de la carte vue
  const revealed = useRef(false);
  useEffect(() => {
    if (!started || revealed.current) return;
    revealed.current = true;
    play('reveal');
    rememberSeen([turn.card_id]);
    if (myPending) {
      const t = window.setTimeout(() => {
        play('yourTurn');
        vibrate([70, 50, 110]);
      }, 450);
      return () => window.clearTimeout(t);
    }
  }, [started]); // eslint-disable-line react-hooks/exhaustive-deps

  // Joker reçu : nouveau signal
  const passedTo = useRef(turn.passed_from);
  useEffect(() => {
    if (turn.passed_from && passedTo.current !== turn.passed_from) {
      passedTo.current = turn.passed_from;
      if (turn.designated === you.id) {
        play('yourTurn');
        vibrate([70, 50, 110]);
      }
    }
  }, [turn.passed_from, turn.designated, you.id]);

  // Tic-tac des 5 dernières secondes
  const lastTick = useRef<number | null>(null);
  const sec = Math.ceil(remaining);
  useEffect(() => {
    if (!started || !(endsAt || confirmEnds) || sec > 5 || sec <= 0 || lastTick.current === sec) return;
    lastTick.current = sec;
    play('tick');
  }, [sec, started, endsAt, confirmEnds]);

  // Fin du chrono ou du vote : n'importe quel joueur prévient le serveur (qui vérifie l'heure).
  // Pas d'annulation au rafraîchissement de l'horloge ; nouvel essai toutes les 4 s si le tour reste bloqué.
  const expired = useRef<{ key: string; at: number } | null>(null);
  useEffect(() => {
    const deadline = turn.status === 'confirming' ? confirmEnds : endsAt;
    if (!deadline || now < deadline + 300) return;
    const key = `${turn.id}:${turn.status}:${deadline}`;
    const last = expired.current;
    if (last && last.key === key && Date.now() - last.at < 4000) return;
    expired.current = { key, at: Date.now() };
    window.setTimeout(() => {
      void api
        .resolveTimeout(roomId)
        .catch(() => undefined)
        .finally(() => reload());
    }, Math.random() * 500);
  }, [now, turn.id, turn.status, endsAt, confirmEnds, roomId, reload]);

  const act = (action: 'validate' | 'joker' | 'refuse') => {
    if (sending) return;
    setSending(true);
    void run(() => api.act(turn.id, action)).finally(() => setSending(false));
  };
  const vote = (approved: boolean) => {
    play(approved ? 'points' : 'pass');
    void run(() => api.vote(turn.id, approved));
  };

  const announce = !started
    ? 'Carte suivante…'
    : turn.status === 'confirming'
      ? iAmClaimer
        ? 'Les autres confirment ton défi…'
        : `${byId(claimed?.player_id ?? null)?.nickname ?? 'Un joueur'} a relevé le défi. Validé ?`
      : target
        ? target.id === you.id
          ? turn.passed_from
            ? `Joker de ${byId(turn.passed_from)?.nickname} : à toi !`
            : 'À toi de jouer.'
          : `Au tour ${de(target.nickname)}.`
        : turn.kind === 'surprise'
          ? 'Carte surprise ! Tout le monde participe.'
          : 'Tout le monde joue.';
  const expression: MascotExpression = turn.status === 'confirming' ? 'smug' : turn.kind === 'surprise' ? 'surprise' : myPending ? 'wink' : level.id >= 4 ? 'laugh' : 'malice';

  return (
    <main className="screen turn">
      <header className="turn__head">
        {menu}
        <div className="turn__title">
          <p className="turn__level">{level.name}</p>
          <p className="turn__count muted tabular">
            Carte {turn.index} sur {game.level_size}
          </p>
        </div>
        <TimerRing remaining={started ? Math.max(0, remaining) : total} total={turn.status === 'confirming' ? 12 : total} />
      </header>

      <ul className="turn__players" aria-label="Scores">
        {snapshot.players.map((p) => (
          <li key={p.id}>
            <PlayerChip
              compact
              nickname={p.nickname}
              avatarId={p.avatar_id}
              score={p.score}
              jokers={p.jokers_left}
              status={p.status}
              active={turn.results.some((r) => r.player_id === p.id && (r.outcome === 'pending' || r.outcome === 'claimed'))}
              you={p.id === you.id}
            />
          </li>
        ))}
      </ul>

      <section className="turn__table">
        <div className="turn__announce">
          <Mascot expression={expression} size={92} grounded={false} />
          <p className="turn__announce-text">{announce}</p>
        </div>
        {started && turn.text ? (
          <GameCard revealKey={turn.id} level={level} kind={turn.kind} format={FORMAT_LABEL[turn.format]} text={turn.text} points={turn.points} personal={turn.personal} />
        ) : (
          <div className="game-card game-card--back" aria-label="Carte face cachée" />
        )}
      </section>

      {flash && (
        <p key={flash.key} className={`flash flash--${flash.tone}`} role="status">
          {flash.text}
        </p>
      )}
      {error && (
        <p className="lobby__error" role="alert">
          {error}
        </p>
      )}

      <div className="turn__actions">
        {started && myPending ? (
          <>
            <Button variant="level" size="lg" block icon={<LuCheck />} disabled={sending} onClick={() => act('validate')}>
              {turn.kind === 'challenge' ? 'Défi relevé' : 'J’ai répondu'}
            </Button>
            <div className="turn__secondary">
              <Button variant="quiet" disabled={you.jokers_left === 0 || sending} onClick={() => act('joker')}>
                <span className="joker-btn">
                  Joker <JokerTokens left={you.jokers_left} size="sm" />
                </span>
              </Button>
              {turn.personal && (
                <Button variant="quiet" icon={<LuHand />} disabled={sending} onClick={() => act('refuse')}>
                  Je passe
                </Button>
              )}
            </div>
          </>
        ) : turn.status === 'confirming' && !iAmClaimer && you.status === 'connected' ? (
          turn.your_vote === null ? (
            <div className="turn__secondary">
              <Button variant="level" size="lg" icon={<LuThumbsUp />} onClick={() => vote(true)}>
                Validé
              </Button>
              <Button variant="quiet" size="lg" icon={<LuThumbsDown />} onClick={() => vote(false)}>
                Raté
              </Button>
            </div>
          ) : (
            <MascotSays expression="smug" size={64}>
              Vote enregistré. On attend les autres…
            </MascotSays>
          )
        ) : (
          <MascotSays expression={concerned ? 'smug' : 'sleepy'} size={64}>
            {!started ? 'La mascotte bat les cartes…' : concerned ? 'C’est noté. On attend les autres…' : target ? `${target.nickname} réfléchit…` : 'On attend les autres…'}
          </MascotSays>
        )}
      </div>
    </main>
  );
}

/* ─────────────── Résultats des actions (bulle + son) ─────────────── */

interface Flash {
  key: number;
  text: string;
  tone: 'good' | 'neutral';
}

const OUTCOME: Partial<Record<Outcome, { sfx: SoundName; text: (n: string, pts: number) => string; tone: 'good' | 'neutral' }>> = {
  success: { sfx: 'points', text: (n, pts) => `+${pts} pour ${n}`, tone: 'good' },
  joker: { sfx: 'joker', text: (n) => `${n} joue un joker`, tone: 'neutral' },
  refusal: { sfx: 'pass', text: (n) => `${n} passe son tour. Aucun souci.`, tone: 'neutral' },
  timeout: { sfx: 'timeout', text: (n) => `Temps écoulé pour ${n}. Jokers conservés.`, tone: 'neutral' },
  rejected: { sfx: 'pass', text: (n) => `Défi de ${n} non validé par les autres`, tone: 'neutral' },
  claimed: { sfx: 'boing', text: (n) => `${n} a relevé le défi !`, tone: 'neutral' },
};

function useResultFlash(snapshot: Snapshot): Flash | null {
  const seen = useRef<Set<string> | null>(null);
  const [flash, setFlash] = useState<Flash | null>(null);
  const game = snapshot.game;
  const all = useMemo(() => {
    const list: Array<{ key: string; player: SnapshotPlayer | undefined; outcome: Outcome; points: number }> = [];
    const add = (turnId: string, results: Array<{ player_id: string; outcome: Outcome; points: number }> | null | undefined) =>
      (results ?? []).forEach((r) => list.push({ key: `${turnId}:${r.player_id}:${r.outcome}`, player: snapshot.players.find((p) => p.id === r.player_id), outcome: r.outcome, points: r.points }));
    if (game?.last) add(game.last.id, game.last.results);
    if (game?.turn) add(game.turn.id, game.turn.results);
    return list;
  }, [game, snapshot.players]);

  useEffect(() => {
    // Premier affichage : on n'annonce pas les résultats passés
    if (!seen.current) {
      seen.current = new Set(all.map((r) => r.key));
      return;
    }
    const fresh = all.filter((r) => r.outcome !== 'pending' && !seen.current!.has(r.key));
    fresh.forEach((r) => seen.current!.add(r.key));
    const last = fresh[fresh.length - 1];
    const o = last && OUTCOME[last.outcome];
    if (last && o) {
      play(o.sfx);
      setFlash({ key: Date.now(), text: fresh.length > 1 && last.outcome === 'success' ? `+${last.points} pour ${fresh.filter((f) => f.outcome === 'success').map((f) => f.player?.nickname).join(', ')}` : o.text(last.player?.nickname ?? 'Un joueur', last.points), tone: o.tone });
    }
  }, [all]);

  // La bulle disparaît après quelques secondes
  useEffect(() => {
    if (!flash) return;
    const t = window.setTimeout(() => setFlash(null), 3200);
    return () => window.clearTimeout(t);
  }, [flash]);
  return flash;
}

/* ─────────────── Fin de niveau ─────────────── */

function LiveLevelEnd({ snapshot, menu, onValidate, error }: { snapshot: Snapshot; menu: ReactNode; onValidate: () => void; error: string | null }) {
  useEffect(() => play('levelEnd'), []);
  const game = snapshot.game!;
  const ranked = [...snapshot.players].sort((a, b) => b.score - a.score);
  const validated = new Set(game.level_validated);
  const youOk = validated.has(snapshot.you);
  const next = getLevel(game.level + 1);
  return (
    <main className="screen level-end">
      <div className="topbar">
        <h1 className="page-title">Niveau {game.level} terminé</h1>
        {menu}
      </div>
      <MascotSays expression="laugh">Prochain arrêt : {next.name}. Tout le monde suit ?</MascotSays>
      <ol className="level-end__ranking">
        {ranked.map((p) => (
          <li key={p.id}>
            <PlayerChip nickname={p.nickname} avatarId={p.avatar_id} score={p.score} jokers={p.jokers_left} ready={validated.has(p.id)} status={p.status} you={p.id === snapshot.you} />
          </li>
        ))}
      </ol>
      {error && (
        <p className="lobby__error" role="alert">
          {error}
        </p>
      )}
      <div className="lobby__footer">
        <Button variant="level" size="lg" block disabled={youOk} onClick={onValidate}>
          {youOk ? 'En attente des autres joueurs' : 'Je suis prêt pour la suite'}
        </Button>
        <p className="muted level-end__note">Le niveau suivant démarre quand tous les joueurs connectés sont prêts.</p>
      </div>
    </main>
  );
}

/* ─────────────── Écran final (badges et « Rejouer » en Phase 5b) ─────────────── */

function LiveResults({ snapshot, menu, onQuit }: { snapshot: Snapshot; menu: ReactNode; onQuit: () => void }) {
  useEffect(() => {
    play('victory');
    const t = window.setTimeout(() => play('giggle'), 1200);
    return () => window.clearTimeout(t);
  }, []);
  const ranked = [...snapshot.players].sort((a, b) => b.score - a.score);
  const ranks = ranked.map((p) => ranked.findIndex((q) => q.score === p.score) + 1);
  const winners = ranked.filter((p) => p.score === ranked[0]?.score);
  const you = snapshot.players.find((p) => p.id === snapshot.you);
  const podium = [ranked[1], ranked[0], ranked[2]].filter(Boolean);
  return (
    <main className="screen results">
      <div className="topbar topbar--end">{menu}</div>
      <section className="results__hero">
        <Mascot expression="victory" size={170} />
        <h1 className="results__title">{winners.length > 1 ? 'Égalité au sommet' : `${winners[0]?.nickname} remporte la partie`}</h1>
        <p className="muted">
          {winners.length > 1 ? 'Le mini-défi de départage arrive bientôt.' : winners[0]?.id === you?.id ? 'Héhéhé… je savais que tu cachais bien ton jeu.' : `Héhéhé… ${winners[0]?.nickname} cachait bien son jeu.`}
        </p>
      </section>
      <section className="podium" aria-label="Podium">
        {podium.map((p) => {
          const rank = ranks[ranked.indexOf(p)];
          return (
            <div key={p.id} className={`podium__step podium__step--${rank}`}>
              <Avatar id={p.avatar_id} size={rank === 1 ? 84 : 64} />
              <span className="podium__name">{p.nickname}</span>
              <span className="podium__block">
                <span className="podium__rank tabular">{rank}</span>
                <span className="podium__pts tabular">{p.score} pts</span>
              </span>
            </div>
          );
        })}
      </section>
      <section className="stack">
        <h2 className="section-title">Scores</h2>
        <ol className="final-scores">
          {ranked.map((p, i) => (
            <li key={p.id} className={p.id === you?.id ? 'is-you' : ''}>
              <span className="final-scores__rank tabular">{ranks[i]}</span>
              <Avatar id={p.avatar_id} size={36} />
              <span className="final-scores__name">
                {p.nickname}
                {p.id === you?.id && <span className="muted"> (toi)</span>}
              </span>
              <span className="final-scores__total tabular">{p.score}</span>
            </li>
          ))}
        </ol>
      </section>
      <div className="lobby__footer stack">
        <Button variant="turquoise" size="lg" block icon={<LuRotateCcw />} disabled>
          Rejouer : bientôt disponible
        </Button>
        <Button variant="ghost" size="lg" block icon={<LuDoorOpen />} onClick={onQuit}>
          Quitter la salle
        </Button>
      </div>
    </main>
  );
}
