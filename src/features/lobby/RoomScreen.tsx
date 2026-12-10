import { useEffect, useRef, useState } from 'react';
import { LuCopy, LuShare2, LuSlidersHorizontal, LuFlaskConical } from 'react-icons/lu';
import { Button } from '../../components/ui/Button';
import { GameMenu, useBackGuard } from '../../components/ui/Nav';
import { Segmented, Sheet, Toggle } from '../../components/ui/Controls';
import { MascotSays, PlayerChip } from '../../components/ui/GameBits';
import { getLevel } from '../../lib/levels';
import { navigate } from '../../lib/router';
import { profile, useStore } from '../../lib/storage';
import { useDemoGame, type Settings } from '../game/demoEngine';
import { GameView } from '../game/GameView';
import { ResultsView } from '../results/ResultsView';
import { play } from '../../lib/sound';

/**
 * Écran unique de la salle : lobby → partie → résultats, piloté par l'état (SCREENS_AND_FLOWS §1).
 * Phase 3 : branché sur le moteur de démonstration local.
 */
export function RoomScreen({ code }: { code: string }) {
  const me = useStore(profile);
  useEffect(() => {
    if (!me.nickname || !me.ageConfirmed) navigate(`/profil?suite=rejoindre&code=${code}`, { replace: true });
  }, [me.nickname, me.ageConfirmed, code]);
  if (!me.nickname || !me.ageConfirmed) return null;
  return <Room code={code} nickname={me.nickname} avatarId={me.avatarId} />;
}

function Room({ code, nickname, avatarId }: { code: string; nickname: string; avatarId: string }) {
  const { state, dispatch } = useDemoGame({ nickname, avatarId });
  useBackGuard();
  const levelId = state.phase === 'lobby' ? 1 : state.deck[state.cardIndex]?.level ?? 5;
  const level = getLevel(levelId);

  // La lueur ambiante prend la couleur du niveau
  useEffect(() => {
    const root = document.documentElement;
    root.style.setProperty('--level', level.color);
    root.style.setProperty('--level-on', level.onColor);
    return () => {
      root.style.removeProperty('--level');
      root.style.removeProperty('--level-on');
    };
  }, [level.color, level.onColor]);

  if (state.phase === 'lobby') return <Lobby code={code} state={state} dispatch={dispatch} />;
  if (state.phase === 'finished') return <ResultsView state={state} onReplay={() => dispatch({ type: 'replay' })} onQuit={() => navigate('/')} />;
  return <GameView state={state} dispatch={dispatch} level={level} />;
}

type Game = ReturnType<typeof useDemoGame>;

function Lobby({ code, state, dispatch }: { code: string; state: Game['state']; dispatch: Game['dispatch'] }) {
  const [settingsOpen, setSettingsOpen] = useState(false);
  // Son d'arrivée d'un joueur
  const count = useRef(state.players.length);
  useEffect(() => {
    if (state.players.length > count.current) play('join');
    count.current = state.players.length;
  }, [state.players.length]);
  const [copied, setCopied] = useState(false);
  const you = state.players.find((p) => p.isYou)!;
  const allReady = state.players.length >= 2 && state.players.every((p) => p.ready);
  const link = `${window.location.origin}/salle/${code}`;
  const empty = 4 - state.players.length;

  const copy = async () => {
    try {
      await navigator.clipboard.writeText(link);
      setCopied(true);
      setTimeout(() => setCopied(false), 1800);
    } catch {
      /* presse-papiers indisponible */
    }
  };
  const share = async () => {
    if (navigator.share) {
      try {
        await navigator.share({ title: 'Innocence', text: 'Rejoins ma salle sur Innocence', url: link });
      } catch {
        /* partage annulé */
      }
    } else copy();
  };

  const s = state.settings;
  const settingsSummary = `${s.timer ? `${s.timer} s par carte` : 'Sans chrono'}, jusqu’au niveau ${s.maxLevel}${s.surprises ? ', surprises activées' : ''}${s.shortGame ? ', partie courte' : ', partie complète'}`;

  return (
    <main className="screen lobby">
      <div className="topbar">
        <span className="demo-flag">
          <LuFlaskConical aria-hidden="true" /> Démo locale, joueurs simulés
        </span>
        <GameMenu onQuit={() => navigate('/')} quitNote="Tu quittes la salle d’attente. Tu pourras revenir avec le code tant que la partie n’a pas commencé." />
      </div>

      <section className="invite">
        <p className="invite__label">Code de la salle</p>
        <p className="invite__code tabular" aria-label={code.split('').join(' ')}>
          {code.split('').map((c, i) => (
            <span key={i}>{c}</span>
          ))}
        </p>
        <div className="invite__actions">
          <Button variant="quiet" icon={<LuCopy />} onClick={copy}>
            {copied ? 'Lien copié' : 'Copier le lien'}
          </Button>
          <Button variant="quiet" icon={<LuShare2 />} onClick={share}>
            Inviter
          </Button>
        </div>
      </section>

      <section className="seats" aria-label="Joueurs">
        <div className="seats__head">
          <h2 className="section-title">Autour de la table</h2>
          <span className="muted tabular">{state.players.length} / 4</span>
        </div>
        <ul className="seats__list">
          {state.players.map((p) => (
            <li key={p.id}>
              <PlayerChip nickname={p.nickname} avatarId={p.avatarId} isHost={p.isHost} ready={p.ready} status={p.status} you={p.isYou} />
            </li>
          ))}
          {Array.from({ length: empty }, (_, i) => (
            <li key={`empty-${i}`} className="seat-empty">
              <span className="seat-empty__ring" aria-hidden="true" />
              Place libre
            </li>
          ))}
        </ul>
      </section>

      {you.isHost && (
        <button className="host-settings" onClick={() => setSettingsOpen(true)}>
          <LuSlidersHorizontal aria-hidden="true" />
          <span>
            <span className="host-settings__title">Paramètres de la partie</span>
            <span className="host-settings__summary">{settingsSummary}</span>
          </span>
        </button>
      )}

      <div className="lobby__footer stack">
        {!allReady && state.players.length >= 2 && you.ready && <MascotSays expression="sleepy" size={72}>On attend les retardataires…</MascotSays>}
        <Button variant={you.ready ? 'ghost' : 'paper'} size="lg" block onClick={() => {
            play(you.ready ? 'pass' : 'points');
            dispatch({ type: 'toggleReady' });
          }}>
          {you.ready ? 'Je ne suis plus prêt' : 'Je suis prêt'}
        </Button>
        {you.isHost && (
          <Button variant="turquoise" size="lg" block disabled={!allReady} onClick={() => dispatch({ type: 'start' })}>
            {allReady ? 'Lancer la partie' : state.players.length < 2 ? 'En attente d’un joueur' : 'En attente des joueurs'}
          </Button>
        )}
      </div>

      <Sheet open={settingsOpen} title="Paramètres de la partie" onClose={() => setSettingsOpen(false)}>
        <Segmented<number>
          label="Temps par carte"
          value={s.timer}
          onChange={(timer) => dispatch({ type: 'settings', patch: { timer } })}
          options={[15, 30, 45, 60, 90].map((v) => ({ value: v, label: `${v} s` })).concat({ value: 0, label: 'Sans' })}
        />
        <p className="muted" style={{ fontSize: 'var(--fs-sm)', marginTop: 'calc(var(--s-3) * -1)' }}>
          Les défis ont le double de temps.
        </p>
        <Segmented<Settings['maxLevel']>
          label="Jusqu’où aller ?"
          value={s.maxLevel}
          onChange={(maxLevel) => dispatch({ type: 'settings', patch: { maxLevel } })}
          options={[
            { value: 3, label: 'Attraction' },
            { value: 4, label: 'Sans filtre' },
            { value: 5, label: 'Zone rouge' },
          ]}
        />
        <Toggle label="Cartes surprises" description="Une ou deux par niveau, à la place d’une question." checked={s.surprises} onChange={(surprises) => dispatch({ type: 'settings', patch: { surprises } })} />
        <Toggle label="Démo : partie courte" description="3 cartes par niveau au lieu de 10, pour tester vite." checked={s.shortGame} onChange={(shortGame) => dispatch({ type: 'settings', patch: { shortGame } })} />
        <Button variant="turquoise" block onClick={() => setSettingsOpen(false)}>
          Enregistrer
        </Button>
      </Sheet>
    </main>
  );
}
