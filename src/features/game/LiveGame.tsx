import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { LuCheck, LuCrown, LuDoorOpen, LuHand, LuRotateCcw, LuSend, LuThumbsDown, LuThumbsUp, LuUsers } from 'react-icons/lu';
import { Avatar } from '../../components/avatars/Avatar';
import { Mascot, type MascotExpression } from '../../components/mascot/Mascot';
import { Button } from '../../components/ui/Button';
import { GameCard, JokerTokens, MascotSays, PlayerChip, TimerRing } from '../../components/ui/GameBits';
import { GameMenu } from '../../components/ui/Nav';
import { BADGES, RARITY_LABEL } from '../../lib/badges';
import { getLevel } from '../../lib/levels';
import { play, vibrate, type SoundName } from '../../lib/sound';
import { rememberSeen } from '../../lib/storage';
import type { LiveAnswer } from '../../lib/realtime/useLiveRoom';
import { api, GameError, type GameTurn, type Outcome, type Snapshot, type SnapshotPlayer } from '../../lib/supabase/api';
import { de } from './GameView';

/**
 * Partie en ligne (Phases 5a et 5b). Tout l'état vient du serveur (snapshot) ; cet écran ne fait
 * qu'afficher et envoyer des intentions. Le chrono est calculé à partir de l'heure du serveur.
 */

const FORMAT_LABEL = { individual: 'Individuelle', collective: 'Collective', nomination: 'Avec nomination' } as const;
const EFFECT_LABEL: Record<string, string> = {
  vote: 'Vote de la mascotte',
  swap: 'Échange de rôle',
  double: 'Double ou rien',
  together: 'Tous ensemble',
  flash: 'Vérité éclair',
  gift_joker: 'Joker cadeau',
};

function useServerNow(offset: number, every = 200) {
  const [now, setNow] = useState(() => Date.now() + offset);
  useEffect(() => {
    setNow(Date.now() + offset);
    const id = window.setInterval(() => setNow(Date.now() + offset), every);
    return () => window.clearInterval(id);
  }, [offset, every]);
  return now;
}

/** À l'échéance, n'importe quel joueur prévient le serveur (qui vérifie l'heure) ; nouvel essai toutes les 4 s. */
function useDeadline(deadline: number | null, now: number, key: string, roomId: string, reload: () => void) {
  const fired = useRef<{ key: string; at: number } | null>(null);
  useEffect(() => {
    if (!deadline || now < deadline + 300) return;
    const k = `${key}:${deadline}`;
    const last = fired.current;
    if (last && last.key === k && Date.now() - last.at < 4000) return;
    fired.current = { key: k, at: Date.now() };
    window.setTimeout(() => {
      void api
        .resolveTimeout(roomId)
        .catch(() => undefined)
        .finally(() => reload());
    }, Math.random() * 500);
  }, [deadline, now, key, roomId, reload]);
}

interface Props {
  snapshot: Snapshot;
  roomId: string;
  clockOffset: number;
  reload: () => void;
  onQuit: () => void;
  onCloseRoom?: () => void;
  answers: LiveAnswer[];
  sendAnswer: (turnId: string, text: string) => void;
}

export function LiveGame({ snapshot, roomId, clockOffset, reload, onQuit, onCloseRoom, answers, sendAnswer }: Props) {
  const game = snapshot.game!;
  const level = getLevel(game.turn?.level ?? game.level);
  const now = useServerNow(clockOffset);
  const [error, setError] = useState<string | null>(null);
  const flash = useResultFlash(snapshot);
  const you = snapshot.players.find((p) => p.id === snapshot.you);
  const isHost = !!you?.is_host;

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
  const status = snapshot.room.status;
  const final = game.final;

  if ((status === 'finished' || status === 'tiebreak') && final) {
    if (status === 'tiebreak' && final.tiebreak) return <LiveTiebreak snapshot={snapshot} now={now} roomId={roomId} reload={reload} run={run} error={error} menu={menu} />;
    if (!final.results_ready) return <LiveClownVote snapshot={snapshot} now={now} roomId={roomId} reload={reload} run={run} error={error} menu={menu} />;
    return <LiveResults snapshot={snapshot} menu={menu} onQuit={onQuit} onReplay={isHost ? () => run(() => api.replay(roomId)) : undefined} error={error} />;
  }
  if (status === 'level_transition') return <LiveLevelEnd snapshot={snapshot} menu={menu} onValidate={() => run(() => api.validateLevel(roomId))} error={error} />;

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
      answers={answers.filter((a) => a.turnId === turn.id && turn.results.some((r) => r.player_id === a.playerId))}
      sendAnswer={(text) => sendAnswer(turn.id, text)}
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

/* ─────────────── Choix d'un joueur (vote, échange, clown, départage) ─────────────── */

function PlayerPicker({ players, onPick, selected, disabled }: { players: SnapshotPlayer[]; onPick: (id: string) => void; selected?: string | null; disabled?: boolean }) {
  return (
    <div className="picker" role="group">
      {players.map((p) => (
        <button key={p.id} className={`picker__item ${selected === p.id ? 'is-on' : ''}`} disabled={disabled} aria-pressed={selected === p.id} onClick={() => onPick(p.id)}>
          <Avatar id={p.avatar_id} size={52} />
          <span className="picker__name">{p.nickname}</span>
        </button>
      ))}
    </div>
  );
}

/* ─────────────── Réponse écrite éphémère (D-P10) ─────────────── */

function AnswerBox({ onSend, mine }: { onSend: (text: string) => void; mine: string | undefined }) {
  const [text, setText] = useState(mine ?? '');
  const [open, setOpen] = useState(false);
  if (!open && !mine) {
    return (
      <button className="answer-open" onClick={() => setOpen(true)}>
        Écrire ma réponse <span className="muted">(facultatif)</span>
      </button>
    );
  }
  return (
    <form
      className="answer-box"
      onSubmit={(e) => {
        e.preventDefault();
        onSend(text.trim());
        play('tap');
      }}
    >
      <input className="field__input answer-box__input" value={text} maxLength={280} onChange={(e) => setText(e.target.value)} placeholder="Ta réponse, visible par tous" autoFocus aria-label="Ta réponse" />
      <button className="icon-btn answer-box__send" type="submit" aria-label="Envoyer" disabled={!text.trim()}>
        <LuSend />
      </button>
      <p className="answer-box__note">Elle s’affiche chez tout le monde et disparaît au tour suivant. Rien n’est enregistré.</p>
    </form>
  );
}

function Answers({ answers, players }: { answers: LiveAnswer[]; players: SnapshotPlayer[] }) {
  if (!answers.length) return null;
  return (
    <ul className="answers" aria-label="Réponses écrites">
      {answers.map((a) => {
        const p = players.find((x) => x.id === a.playerId);
        return (
          <li key={a.playerId} className="answers__item">
            {p && <Avatar id={p.avatar_id} size={32} />}
            <p>
              <strong>{p?.nickname}</strong> {a.text}
            </p>
          </li>
        );
      })}
    </ul>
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
  answers,
  sendAnswer,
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
  answers: LiveAnswer[];
  sendAnswer: (text: string) => void;
}) {
  const game = snapshot.game!;
  const level = getLevel(turn.level);
  const byId = (id: string | null) => snapshot.players.find((p) => p.id === id);
  const you = byId(snapshot.you)!;
  const others = snapshot.players.filter((p) => p.id !== you.id && p.status !== 'absent');
  const mine = turn.results.find((r) => r.player_id === you.id);
  const myPending = mine?.outcome === 'pending' && turn.status === 'active';
  const target = byId(turn.designated);
  const partner = byId(turn.partner);
  const claimed = turn.results.find((r) => r.outcome === 'claimed');
  const iAmClaimer = claimed?.player_id === you.id;
  const concerned = turn.results.some((r) => r.player_id === you.id);
  const effect = turn.effect;
  const [sending, setSending] = useState(false);

  const endsAt = turn.ends_at ? Date.parse(turn.ends_at) : null;
  const confirmEnds = turn.confirm_ends_at ? Date.parse(turn.confirm_ends_at) : null;
  const total = endsAt ? Math.max(1, (endsAt - Date.parse(turn.started_at)) / 1000) : 0;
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

  // La carte arrive chez quelqu'un d'autre (joker, échange) : nouveau signal pour lui
  const signaled = useRef(`${turn.designated}:${turn.partner}`);
  useEffect(() => {
    const k = `${turn.designated}:${turn.partner}`;
    if (signaled.current === k) return;
    signaled.current = k;
    if ((turn.passed_from && turn.designated === you.id) || turn.partner === you.id) {
      play('yourTurn');
      vibrate([70, 50, 110]);
    }
  }, [turn.designated, turn.partner, turn.passed_from, you.id]);

  // Tic-tac des 5 dernières secondes
  const lastTick = useRef<number | null>(null);
  const sec = Math.ceil(remaining);
  useEffect(() => {
    if (!started || !(endsAt || confirmEnds) || sec > 5 || sec <= 0 || lastTick.current === sec) return;
    lastTick.current = sec;
    play('tick');
  }, [sec, started, endsAt, confirmEnds]);

  useDeadline(turn.status === 'confirming' ? confirmEnds : endsAt, now, `${turn.id}:${turn.status}`, roomId, reload);

  const act = (action: 'validate' | 'joker' | 'refuse' | 'vote' | 'choose', targetId?: string) => {
    if (sending) return;
    setSending(true);
    void run(() => api.act(turn.id, action, targetId)).finally(() => setSending(false));
  };
  const vote = (approved: boolean) => {
    play(approved ? 'points' : 'pass');
    void run(() => api.vote(turn.id, approved));
  };

  const iMustChoose = effect === 'swap' && myPending && !turn.partner && turn.designated === you.id;
  const iAmPartner = effect === 'swap' && turn.partner === you.id && myPending;

  const announce = !started
    ? 'Carte suivante…'
    : turn.status === 'confirming'
      ? iAmClaimer
        ? 'Les autres confirment ton défi…'
        : `${byId(claimed?.player_id ?? null)?.nickname ?? 'Un joueur'} a relevé le défi. Validé ?`
      : effect === 'vote'
        ? 'Vote de la mascotte ! Tout le monde désigne quelqu’un.'
        : effect === 'together'
          ? 'Tous ensemble ! Si tout le monde joue le jeu, chacun gagne.'
          : effect === 'swap' && partner && target
            ? partner.id === you.id
              ? `${target.nickname} te pose sa question !`
              : `${target.nickname} pose sa question ${partner.id === target.id ? '' : 'à ' + partner.nickname}.`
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
  const validateLabel = effect === 'together' ? 'Je joue le jeu' : effect === 'double' ? 'J’accepte le défi du double' : turn.kind === 'challenge' ? 'Défi relevé' : 'J’ai répondu';
  const myAnswer = answers.find((a) => a.playerId === you.id)?.text;
  const canWrite = started && concerned && turn.status === 'active' && effect !== 'vote' && !iMustChoose && (myPending || mine?.outcome === 'success' || mine?.outcome === 'joined');

  return (
    <main className="screen turn">
      <header className="turn__head">
        {menu}
        <div className="turn__title">
          <p className="turn__level">{level.name}</p>
          <p className="turn__count muted tabular">
            Carte {turn.index} sur {game.level_size}
            {game.your_double && <span className="double-badge">×2 sur ta prochaine réussite</span>}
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
          <GameCard
            revealKey={turn.id}
            level={level}
            kind={turn.kind}
            format={effect ? EFFECT_LABEL[effect] ?? FORMAT_LABEL[turn.format] : FORMAT_LABEL[turn.format]}
            text={turn.text}
            points={turn.points}
            personal={turn.personal}
          />
        ) : (
          <div className="game-card game-card--back" aria-label="Carte face cachée" />
        )}
        <Answers answers={answers} players={snapshot.players} />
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
        {canWrite && <AnswerBox mine={myAnswer} onSend={sendAnswer} />}

        {started && myPending && effect === 'vote' ? (
          <>
            <p className="picker__title">Qui désignes-tu ?</p>
            <PlayerPicker players={others} disabled={sending} onPick={(id) => act('vote', id)} />
          </>
        ) : started && iMustChoose ? (
          <>
            <p className="picker__title">À qui poses-tu ta question ?</p>
            <PlayerPicker players={others.filter((p) => p.status === 'connected')} disabled={sending} onPick={(id) => act('choose', id)} />
            <Button variant="quiet" disabled={you.jokers_left === 0 || sending} onClick={() => act('joker')}>
              <span className="joker-btn">
                Joker <JokerTokens left={you.jokers_left} size="sm" />
              </span>
            </Button>
          </>
        ) : started && iAmPartner ? (
          <div className="turn__secondary">
            <Button variant="level" size="lg" icon={<LuCheck />} disabled={sending} onClick={() => act('validate')}>
              J’ai répondu
            </Button>
            <Button variant="quiet" size="lg" icon={<LuHand />} disabled={sending} onClick={() => act('refuse')}>
              Je passe
            </Button>
          </div>
        ) : started && myPending ? (
          <>
            <Button variant="level" size="lg" block icon={effect === 'together' ? <LuUsers /> : <LuCheck />} disabled={sending} onClick={() => act('validate')}>
              {validateLabel}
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
            {!started
              ? 'La mascotte bat les cartes…'
              : effect === 'vote' && mine?.outcome === 'voted'
                ? `A voté ! ${turn.votes} vote${turn.votes > 1 ? 's' : ''} sur ${turn.results.length}.`
                : effect === 'together' && mine?.outcome === 'joined'
                  ? 'Tu joues le jeu. On attend les autres…'
                  : concerned
                    ? 'C’est noté. On attend les autres…'
                    : partner
                      ? `${partner.nickname} réfléchit…`
                      : target
                        ? `${target.nickname} réfléchit…`
                        : 'On attend les autres…'}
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
  joined: { sfx: 'join', text: (n) => `${n} joue le jeu`, tone: 'neutral' },
  voted: { sfx: 'tap', text: (n) => `${n} a voté`, tone: 'neutral' },
};

function useResultFlash(snapshot: Snapshot): Flash | null {
  const seen = useRef<Set<string> | null>(null);
  const [flash, setFlash] = useState<Flash | null>(null);
  const game = snapshot.game;
  const all = useMemo(() => {
    const list: Array<{ key: string; player: SnapshotPlayer | undefined; outcome: Outcome; points: number }> = [];
    const add = (turnId: string, results: Array<{ player_id: string; outcome: Outcome; points: number }> | null | undefined) =>
      (results ?? []).forEach((r) =>
        list.push({ key: `${turnId}:${r.player_id}:${r.outcome}:${r.points}`, player: snapshot.players.find((p) => p.id === r.player_id), outcome: r.outcome, points: r.points }),
      );
    if (game?.last) add(game.last.id, game.last.results);
    if (game?.turn) add(game.turn.id, game.turn.results);
    return list;
  }, [game, snapshot.players]);

  useEffect(() => {
    if (!seen.current) {
      seen.current = new Set(all.map((r) => r.key));
      return;
    }
    const fresh = all.filter((r) => r.outcome !== 'pending' && !seen.current!.has(r.key));
    fresh.forEach((r) => seen.current!.add(r.key));
    const winners = fresh.filter((f) => f.outcome === 'success' && f.points > 0);
    if (winners.length > 1) {
      play('points');
      setFlash({ key: Date.now(), text: winners.map((w) => `+${w.points} ${w.player?.nickname}`).join(' · '), tone: 'good' });
      return;
    }
    const last = winners[0] ?? fresh[fresh.length - 1];
    const o = last && OUTCOME[last.outcome];
    if (last && o && !(last.outcome === 'success' && last.points === 0)) {
      play(o.sfx);
      setFlash({ key: Date.now(), text: o.text(last.player?.nickname ?? 'Un joueur', last.points), tone: o.tone });
    }
  }, [all]);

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

/* ─────────────── Vote du « Clown officiel » (juste avant le verdict) ─────────────── */

interface FinalProps {
  snapshot: Snapshot;
  now: number;
  roomId: string;
  reload: () => void;
  run: (fn: () => Promise<unknown>) => Promise<void>;
  error: string | null;
  menu: ReactNode;
}

function LiveClownVote({ snapshot, now, roomId, reload, run, error, menu }: FinalProps) {
  const final = snapshot.game!.final!;
  const ends = final.vote_ends_at ? Date.parse(final.vote_ends_at) : null;
  useDeadline(ends, now, 'clown', roomId, reload);
  useEffect(() => {
    play('levelEnd');
    const t = window.setTimeout(() => play('giggle'), 900);
    return () => window.clearTimeout(t);
  }, []);
  const others = snapshot.players.filter((p) => p.id !== snapshot.you);
  const connected = snapshot.players.filter((p) => p.status === 'connected').length;
  return (
    <main className="screen final-vote">
      <div className="topbar">
        <h1 className="page-title">Avant le verdict…</h1>
        {menu}
      </div>
      <MascotSays expression="laugh">Une dernière question, et pas des moindres : qui vous a le plus fait rire ?</MascotSays>
      <p className="picker__title">Désigne le Clown officiel (+3 points)</p>
      <PlayerPicker
        players={others}
        selected={final.your_clown_vote}
        onPick={(id) => {
          play('tap');
          void run(() => api.finalVote(roomId, 'clown', id));
        }}
      />
      {error && (
        <p className="lobby__error" role="alert">
          {error}
        </p>
      )}
      <p className="muted final-vote__status tabular">
        {final.your_clown_vote ? 'Vote enregistré. Tu peux encore changer d’avis. ' : ''}
        {final.clown_votes} vote{final.clown_votes > 1 ? 's' : ''} sur {connected}
        {ends ? `, résultat dans ${Math.max(0, Math.ceil((ends - now) / 1000))} s` : ''}
      </p>
    </main>
  );
}

/* ─────────────── Départage ─────────────── */

function LiveTiebreak({ snapshot, now, roomId, reload, run, error, menu }: FinalProps) {
  const tb = snapshot.game!.final!.tiebreak!;
  const ends = Date.parse(tb.ends_at);
  useDeadline(ends, now, 'tiebreak', roomId, reload);
  useEffect(() => play('boing'), []);
  const tied = snapshot.players.filter((p) => tb.tied.includes(p.id));
  const iAmTied = tb.tied.includes(snapshot.you);
  const level = getLevel(5);
  return (
    <main className="screen turn tiebreak">
      <div className="topbar">
        <h1 className="page-title">Égalité !</h1>
        {menu}
      </div>
      <MascotSays expression="surprise">{tied.map((p) => p.nickname).join(' et ')} sont à égalité. Mini-défi de départage !</MascotSays>
      <GameCard revealKey="tiebreak" level={level} kind="challenge" format="Mini-défi" text={tb.text} points={0} levelLabel="Départage" />
      {error && (
        <p className="lobby__error" role="alert">
          {error}
        </p>
      )}
      <div className="turn__actions">
        {iAmTied ? (
          <MascotSays expression="wink" size={64}>
            À toi de briller : les autres joueurs arbitrent.
          </MascotSays>
        ) : (
          <>
            <p className="picker__title">Qui remporte le départage ?</p>
            <PlayerPicker
              players={tied}
              selected={tb.your_vote}
              onPick={(id) => {
                play('tap');
                void run(() => api.finalVote(roomId, 'tiebreak', id));
              }}
            />
          </>
        )}
        <p className="muted final-vote__status tabular">Fin du départage dans {Math.max(0, Math.ceil((ends - now) / 1000))} s. Sans vainqueur, le rang est partagé.</p>
      </div>
    </main>
  );
}

/* ─────────────── Écran final ─────────────── */

function LiveResults({ snapshot, menu, onQuit, onReplay, error }: { snapshot: Snapshot; menu: ReactNode; onQuit: () => void; onReplay?: () => void; error: string | null }) {
  const final = snapshot.game!.final!;
  const winnerId = final.tiebreak?.winner ?? null;
  const rows = snapshot.players
    .map((p) => ({ ...p, ...(final.totals.find((t) => t.player_id === p.id) ?? { base: p.score, bonus: 0, total: p.score }) }))
    .sort((a, b) => b.total - a.total || (a.id === winnerId ? -1 : b.id === winnerId ? 1 : 0));
  // Rang : partagé en cas d'égalité, sauf si un départage a désigné un vainqueur
  const ranks = rows.map((r) => {
    const better = rows.filter((o) => o.total > r.total).length;
    const tiedAbove = winnerId && r.id !== winnerId && rows.some((o) => o.id === winnerId && o.total === r.total) ? 1 : 0;
    return better + tiedAbove + 1;
  });
  const crowned = final.badges.filter((b) => b.code === 'roi').map((b) => b.player_id);
  const kings = rows.filter((r) => crowned.includes(r.id));
  const you = snapshot.players.find((p) => p.id === snapshot.you);
  const podium = [rows[1], rows[0], rows[2]].filter(Boolean);
  const badgeList = final.badges.filter((b) => b.code !== 'roi');

  useEffect(() => {
    play('victory');
    const a = window.setTimeout(() => play('giggle'), 1200);
    const b = window.setTimeout(() => play('badge'), 2200);
    return () => {
      window.clearTimeout(a);
      window.clearTimeout(b);
    };
  }, []);

  return (
    <main className="screen results">
      <div className="topbar topbar--end">{menu}</div>
      <section className="results__hero">
        <Mascot expression="victory" size={170} />
        <h1 className="results__title">
          {kings.length > 1 ? `${kings.map((k) => k.nickname).join(' et ')} règnent ensemble` : `${kings[0]?.nickname ?? rows[0]?.nickname} remporte la partie`}
        </h1>
        <p className="muted">
          {kings.length > 1
            ? 'Égalité parfaite : la couronne est partagée.'
            : kings[0]?.id === you?.id
              ? 'Héhéhé… je savais que tu cachais bien ton jeu.'
              : `Héhéhé… ${kings[0]?.nickname ?? rows[0]?.nickname} cachait bien son jeu.`}
        </p>
      </section>

      <section className="podium" aria-label="Podium">
        {podium.map((p) => {
          const rank = ranks[rows.indexOf(p)];
          return (
            <div key={p.id} className={`podium__step podium__step--${Math.min(rank, 3)}`}>
              <span className="podium__avatar">
                <Avatar id={p.avatar_id} size={rank === 1 ? 84 : 64} />
                {crowned.includes(p.id) && (
                  <span className="podium__crown" aria-label="Roi ou reine du jeu">
                    <LuCrown />
                  </span>
                )}
              </span>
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
          {rows.map((p, i) => (
            <li key={p.id} className={p.id === you?.id ? 'is-you' : ''}>
              <span className="final-scores__rank tabular">{ranks[i]}</span>
              <Avatar id={p.avatar_id} size={36} />
              <span className="final-scores__name">
                {p.nickname}
                {p.id === you?.id && <span className="muted"> (toi)</span>}
              </span>
              <span className="final-scores__detail muted tabular">
                {p.base} + {p.bonus} bonus
              </span>
              <span className="final-scores__total tabular">{p.total}</span>
            </li>
          ))}
        </ol>
      </section>

      <section className="stack">
        <h2 className="section-title">Badges</h2>
        {badgeList.length === 0 ? (
          <p className="muted">Aucun badge cette fois. La prochaine partie sera la bonne.</p>
        ) : (
          <ul className="badges">
            {badgeList.map((b, i) => {
              const def = BADGES[b.code];
              const p = snapshot.players.find((x) => x.id === b.player_id);
              return (
                <li key={`${b.player_id}-${b.code}`} className={`badge badge--${b.rarity} badge--reveal`} style={{ animationDelay: `${0.4 + i * 0.18}s` }}>
                  <span className="badge__medal" aria-hidden="true" />
                  <span className="badge__body">
                    <span className="badge__name">
                      {def?.name ?? b.code} <span className="muted">pour {p?.nickname}</span>
                    </span>
                    <span className="badge__meta">
                      {def?.description} {RARITY_LABEL[b.rarity]}
                      {b.bonus ? `, +${b.bonus} points.` : '.'}
                    </span>
                  </span>
                  {p && <Avatar id={p.avatar_id} size={30} />}
                </li>
              );
            })}
          </ul>
        )}
      </section>

      {error && (
        <p className="lobby__error" role="alert">
          {error}
        </p>
      )}
      <div className="lobby__footer stack">
        {onReplay ? (
          <Button variant="turquoise" size="lg" block icon={<LuRotateCcw />} onClick={onReplay}>
            Rejouer ensemble
          </Button>
        ) : (
          <p className="muted lobby__wait">L’hôte peut relancer une partie avec les mêmes joueurs.</p>
        )}
        <Button variant="ghost" size="lg" block icon={<LuDoorOpen />} onClick={onQuit}>
          Quitter la salle
        </Button>
      </div>
    </main>
  );
}
