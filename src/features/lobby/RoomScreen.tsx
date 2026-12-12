import { useEffect, useMemo, useState, type ReactNode } from 'react';
import { LuFlaskConical, LuRotateCcw } from 'react-icons/lu';
import { Mascot } from '../../components/mascot/Mascot';
import { Button } from '../../components/ui/Button';
import { Toggle } from '../../components/ui/Controls';
import { useBackGuard } from '../../components/ui/Nav';
import { getLevel } from '../../lib/levels';
import { useLiveRoom } from '../../lib/realtime/useLiveRoom';
import { navigate } from '../../lib/router';
import { play } from '../../lib/sound';
import { profile, seenCards, useStore } from '../../lib/storage';
import { api, ensureSession, GameError, type ServerSettings } from '../../lib/supabase/api';
import { isLive } from '../../lib/supabase/client';
import { useDemoGame } from '../game/demoEngine';
import { GameView } from '../game/GameView';
import { LiveGame } from '../game/LiveGame';
import { ResultsView } from '../results/ResultsView';
import { LobbyView, type LobbyPlayer, type LobbySettings } from './LobbyView';

/** Applique la couleur du niveau à la lueur ambiante. */
function useLevelGlow(levelId: number) {
  const level = getLevel(levelId);
  useEffect(() => {
    const root = document.documentElement;
    root.style.setProperty('--level', level.color);
    root.style.setProperty('--level-on', level.onColor);
    return () => {
      root.style.removeProperty('--level');
      root.style.removeProperty('--level-on');
    };
  }, [level.color, level.onColor]);
  return level;
}

/** Profil requis (pseudo, avatar, 18+) avant d'entrer dans une salle. */
function useProfileGate(next: string) {
  const me = useStore(profile);
  const ok = !!me.nickname && !!me.avatarId && me.ageConfirmed;
  useEffect(() => {
    if (!ok) navigate(next, { replace: true });
  }, [ok, next]);
  return ok ? me : null;
}

/* ═══════════════════════ Salle réelle (Supabase) ═══════════════════════ */

export function RoomScreen({ code }: { code: string }) {
  if (!isLive) return <DemoRoomScreen code={code} />;
  return <LiveRoomScreen code={code} />;
}

function LiveRoomScreen({ code }: { code: string }) {
  const me = useProfileGate(`/profil?suite=rejoindre&code=${code}`);
  const [ids, setIds] = useState<{ roomId: string; playerId: string } | null>(null);
  const [joinError, setJoinError] = useState<GameError | null>(null);
  const [attempt, setAttempt] = useState(0);

  // Entrer dans la salle (ou y revenir : le serveur reconnaît le joueur et lui rend sa place)
  useEffect(() => {
    if (!me) return;
    let cancelled = false;
    setJoinError(null);
    (async () => {
      try {
        await ensureSession();
        const r = await api.joinRoom(code, me.nickname, me.avatarId, me.ageConfirmed);
        if (!cancelled) setIds({ roomId: r.room_id, playerId: r.player_id });
      } catch (e) {
        if (!cancelled) setJoinError(e instanceof GameError ? e : new GameError('UNKNOWN', 'Impossible d’entrer dans la salle.'));
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [code, me, attempt]);

  if (!me) return null;
  if (joinError) {
    return (
      <EndScreen
        expression={joinError.code === 'NETWORK' ? 'sleepy' : 'surprise'}
        title="Impossible d’entrer"
        message={joinError.message}
        retry={joinError.code === 'NETWORK' || joinError.code === 'UNKNOWN' ? () => setAttempt((n) => n + 1) : undefined}
        extra={
          joinError.code === 'NICKNAME_TAKEN' ? (
            <Button variant="quiet" block onClick={() => navigate(`/profil?suite=rejoindre&code=${code}`)}>
              Changer de pseudo
            </Button>
          ) : undefined
        }
      />
    );
  }
  if (!ids) return <LoadingScreen text="Connexion à la salle…" />;
  return <LiveRoom roomId={ids.roomId} playerId={ids.playerId} />;
}

function LiveRoom({ roomId, playerId }: { roomId: string; playerId: string }) {
  useBackGuard();
  useLevelGlow(1);
  const { snapshot, online, connected, ended, clockOffset, reload, answers, sendAnswer } = useLiveRoom(roomId, playerId);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  // Paramètres en cours d'envoi : cumulés pour que deux réglages rapides ne s'écrasent pas
  const [draft, setDraft] = useState<LobbySettings | null>(null);
  const server = snapshot?.room.settings;
  useEffect(() => {
    if (draft && server && server.timer_seconds === draft.timer && server.max_level === draft.maxLevel && server.surprises === draft.surprises) setDraft(null);
  }, [server, draft]);

  const act = async (fn: () => Promise<unknown>) => {
    setBusy(true);
    setError(null);
    try {
      await fn();
    } catch (e) {
      setError(e instanceof GameError ? e.message : 'Action impossible. Réessaie.');
    } finally {
      setBusy(false);
    }
  };

  const players: LobbyPlayer[] = useMemo(() => {
    if (!snapshot) return [];
    return snapshot.players.map((p) => ({
      id: p.id,
      nickname: p.nickname,
      avatarId: p.avatar_id,
      isHost: p.is_host,
      ready: p.is_ready,
      // Presence donne un indicateur immédiat ; le serveur reste la référence pour l'absence
      status: p.status === 'connected' && connected && online.size > 0 && !online.has(p.id) && p.id !== snapshot.you ? 'disconnected' : p.status,
      isYou: p.id === snapshot.you,
    }));
  }, [snapshot, online, connected]);

  if (ended) return <EndScreen expression={ended.kind === 'kicked' ? 'smug' : 'sleepy'} title={ended.kind === 'kicked' ? 'Tu as été expulsé' : 'La salle est fermée'} message={ended.message} />;
  if (!snapshot) return <LoadingScreen text="Chargement de la salle…" />;

  const s = snapshot.room.settings;
  const settings: LobbySettings = draft ?? { timer: s.timer_seconds, maxLevel: s.max_level, surprises: s.surprises };
  const you = players.find((p) => p.isYou);

  if (snapshot.room.status !== 'lobby' && snapshot.game) {
    return (
      <LiveGame
        snapshot={snapshot}
        roomId={roomId}
        clockOffset={clockOffset}
        reload={reload}
        answers={answers}
        sendAnswer={sendAnswer}
        // En pleine partie, quitter ne libère pas la place : le joueur passe « déconnecté » puis « absent »
        onQuit={() => navigate('/')}
        onCloseRoom={() => act(async () => {
          await api.close(roomId);
          navigate('/');
        })}
      />
    );
  }

  return (
    <LobbyView
      code={snapshot.room.code}
      players={players}
      settings={settings}
      busy={busy}
      error={error}
      flag={
        <span className={`live-flag ${connected ? 'is-on' : ''}`}>
          <span className="dot" aria-hidden="true" />
          {connected ? 'En ligne' : 'Reconnexion…'}
        </span>
      }
      onToggleReady={() => act(() => api.setReady(roomId, !you?.ready))}
      onSettings={(patch) => {
        const merged = { ...settings, ...patch };
        setDraft(merged);
        const next: ServerSettings = { timer_seconds: merged.timer, max_level: merged.maxLevel, surprises: merged.surprises };
        void act(() => api.updateSettings(roomId, next)).then(() => undefined);
      }}
      onKick={(id) => act(() => api.kick(roomId, id))}
      onCloseRoom={() => act(async () => {
        await api.close(roomId);
        navigate('/');
      })}
      onQuit={() => act(async () => {
        await api.leave(roomId).catch(() => undefined);
        navigate('/');
      })}
      onStart={() => act(() => api.startGame(roomId, seenCards.get().ids))}
    />
  );
}

/* ═══════════════════════ Démo locale ═══════════════════════ */

export function DemoRoomScreen({ code = 'DEMO42' }: { code?: string }) {
  const me = useProfileGate('/profil?suite=demo');
  if (!me) return null;
  return <DemoRoom code={code} nickname={me.nickname} avatarId={me.avatarId} />;
}

function DemoRoom({ code, nickname, avatarId }: { code: string; nickname: string; avatarId: string }) {
  const { state, dispatch } = useDemoGame({ nickname, avatarId });
  useBackGuard();
  const level = useLevelGlow(state.phase === 'lobby' ? 1 : state.deck[state.cardIndex]?.level ?? 5);

  if (state.phase === 'lobby') {
    const s = state.settings;
    return (
      <LobbyView
        code={code}
        players={state.players.map((p) => ({ id: p.id, nickname: p.nickname, avatarId: p.avatarId, isHost: p.isHost, ready: p.ready, status: p.status, isYou: p.isYou }))}
        settings={{ timer: s.timer, maxLevel: s.maxLevel, surprises: s.surprises }}
        settingsSuffix={s.shortGame ? ', partie courte' : ', partie complète'}
        flag={
          <span className="demo-flag">
            <LuFlaskConical aria-hidden="true" /> Démo locale, joueurs simulés
          </span>
        }
        extraSettings={
          <Toggle label="Démo : partie courte" description="3 cartes par niveau au lieu de 10, pour tester vite." checked={s.shortGame} onChange={(shortGame) => dispatch({ type: 'settings', patch: { shortGame } })} />
        }
        onSettings={(patch) => dispatch({ type: 'settings', patch })}
        onToggleReady={() => dispatch({ type: 'toggleReady' })}
        onStart={() => dispatch({ type: 'start' })}
        onKick={(id) => dispatch({ type: 'kick', playerId: id })}
        onQuit={() => navigate('/')}
      />
    );
  }
  if (state.phase === 'finished') return <ResultsView state={state} onReplay={() => dispatch({ type: 'replay' })} onQuit={() => navigate('/')} />;
  return <GameView state={state} dispatch={dispatch} level={level} />;
}

/* ═══════════════════════ Écrans d'état ═══════════════════════ */

function LoadingScreen({ text }: { text: string }) {
  return (
    <main className="screen center-screen" aria-busy="true">
      <Mascot expression="sleepy" size={160} />
      <p className="muted">{text}</p>
    </main>
  );
}

function EndScreen({
  expression,
  title,
  message,
  retry,
  extra,
}: {
  expression: 'surprise' | 'sleepy' | 'smug' | 'wink';
  title: string;
  message: string;
  retry?: () => void;
  extra?: ReactNode;
}) {
  useEffect(() => play(expression === 'wink' ? 'boing' : 'pass'), [expression]);
  return (
    <main className="screen center-screen">
      <Mascot expression={expression} size={180} />
      <h1 className="page-title">{title}</h1>
      <p className="muted" style={{ maxWidth: '34ch' }}>
        {message}
      </p>
      <div className="stack" style={{ width: '100%' }}>
        {retry && (
          <Button variant="turquoise" size="lg" block icon={<LuRotateCcw />} onClick={retry}>
            Réessayer
          </Button>
        )}
        {extra}
        <Button variant={retry ? 'ghost' : 'turquoise'} size="lg" block onClick={() => navigate('/')}>
          Retour à l’accueil
        </Button>
      </div>
    </main>
  );
}
