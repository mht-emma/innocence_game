import { useEffect, useRef, useState, type ReactNode } from 'react';
import { LuCopy, LuShare2, LuSlidersHorizontal, LuUserX } from 'react-icons/lu';
import { Button } from '../../components/ui/Button';
import { Segmented, Sheet, Toggle } from '../../components/ui/Controls';
import { MascotSays, PlayerChip, type PresenceStatus } from '../../components/ui/GameBits';
import { GameMenu } from '../../components/ui/Nav';
import { play } from '../../lib/sound';

/** Salle d'attente (E5), partagée par la démo et le vrai multijoueur. */
export interface LobbyPlayer {
  id: string;
  nickname: string;
  avatarId: string;
  isHost: boolean;
  ready: boolean;
  status: PresenceStatus;
  isYou: boolean;
}

export interface LobbySettings {
  timer: number;
  maxLevel: 3 | 4 | 5;
  surprises: boolean;
}

interface Props {
  code: string;
  players: LobbyPlayer[];
  settings: LobbySettings;
  onSettings: (patch: Partial<LobbySettings>) => void;
  onToggleReady: () => void;
  onStart: () => void;
  onQuit: () => void;
  onKick?: (playerId: string) => void;
  onCloseRoom?: () => void;
  /** Raison pour laquelle le lancement est indisponible même si tout le monde est prêt. */
  startUnavailable?: string;
  flag?: ReactNode;
  extraSettings?: ReactNode;
  settingsSuffix?: string;
  error?: string | null;
  busy?: boolean;
}

export function LobbyView(props: Props) {
  const { code, players, settings: s, flag, error, busy } = props;
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [kickTarget, setKickTarget] = useState<LobbyPlayer | null>(null);
  const [copied, setCopied] = useState(false);
  const you = players.find((p) => p.isYou);

  // Son d'arrivée d'un joueur
  const count = useRef(players.length);
  useEffect(() => {
    if (players.length > count.current) play('join');
    count.current = players.length;
  }, [players.length]);

  if (!you) return null;
  const active = players.filter((p) => p.status !== 'absent');
  const allReady = active.length >= 2 && active.every((p) => p.ready);
  const link = `${window.location.origin}/salle/${code}`;
  const empty = Math.max(0, 4 - players.length);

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
    } else void copy();
  };

  const summary = `${s.timer ? `${s.timer} s par carte` : 'Sans chrono'}, jusqu’au niveau ${s.maxLevel}${s.surprises ? ', surprises activées' : ''}${props.settingsSuffix ?? ''}`;
  const startLabel = !allReady ? (active.length < 2 ? 'En attente d’un joueur' : 'En attente des joueurs') : props.startUnavailable ? props.startUnavailable : 'Lancer la partie';

  return (
    <main className="screen lobby">
      <div className="topbar">
        {flag ?? <span />}
        <GameMenu
          onQuit={props.onQuit}
          onCloseRoom={you.isHost ? props.onCloseRoom : undefined}
          quitNote="Tu quittes la salle d’attente. Tu pourras revenir avec le code tant que la partie n’a pas commencé."
        />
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

      {error && (
        <p className="lobby__error" role="alert">
          {error}
        </p>
      )}

      <section className="seats" aria-label="Joueurs">
        <div className="seats__head">
          <h2 className="section-title">Autour de la table</h2>
          <span className="muted tabular">{players.length} / 4</span>
        </div>
        <ul className="seats__list">
          {players.map((p) => (
            <li key={p.id} className="seat">
              <PlayerChip nickname={p.nickname} avatarId={p.avatarId} isHost={p.isHost} ready={p.ready} status={p.status} you={p.isYou} />
              {you.isHost && !p.isYou && props.onKick && (
                <button className="seat__kick" aria-label={`Expulser ${p.nickname}`} title={`Expulser ${p.nickname}`} onClick={() => setKickTarget(p)}>
                  <LuUserX />
                </button>
              )}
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
            <span className="host-settings__summary">{summary}</span>
          </span>
        </button>
      )}

      <div className="lobby__footer stack">
        {!allReady && active.length >= 2 && you.ready && (
          <MascotSays expression="sleepy" size={72}>
            On attend les retardataires…
          </MascotSays>
        )}
        <Button
          variant={you.ready ? 'ghost' : 'paper'}
          size="lg"
          block
          disabled={busy}
          onClick={() => {
            play(you.ready ? 'pass' : 'points');
            props.onToggleReady();
          }}
        >
          {you.ready ? 'Je ne suis plus prêt' : 'Je suis prêt'}
        </Button>
        {you.isHost ? (
          <Button variant="turquoise" size="lg" block disabled={!allReady || !!props.startUnavailable || busy} onClick={props.onStart}>
            {startLabel}
          </Button>
        ) : (
          <p className="muted lobby__wait">L’hôte lance la partie quand tout le monde est prêt.</p>
        )}
      </div>

      <Sheet open={settingsOpen} title="Paramètres de la partie" onClose={() => setSettingsOpen(false)}>
        <Segmented<number>
          label="Temps par carte"
          value={s.timer}
          onChange={(timer) => props.onSettings({ timer })}
          options={[15, 30, 45, 60, 90].map((v) => ({ value: v, label: `${v} s` })).concat({ value: 0, label: 'Sans' })}
        />
        <p className="muted" style={{ fontSize: 'var(--fs-sm)', marginTop: 'calc(var(--s-3) * -1)' }}>
          Les défis ont le double de temps.
        </p>
        <Segmented<LobbySettings['maxLevel']>
          label="Jusqu’où aller ?"
          value={s.maxLevel}
          onChange={(maxLevel) => props.onSettings({ maxLevel })}
          options={[
            { value: 3, label: 'Attraction' },
            { value: 4, label: 'Sans filtre' },
            { value: 5, label: 'Zone rouge' },
          ]}
        />
        <Toggle label="Cartes surprises" description="Une ou deux par niveau, à la place d’une question." checked={s.surprises} onChange={(surprises) => props.onSettings({ surprises })} />
        {props.extraSettings}
        <Button variant="turquoise" block onClick={() => setSettingsOpen(false)}>
          Terminé
        </Button>
      </Sheet>

      <Sheet open={!!kickTarget} title={`Expulser ${kickTarget?.nickname ?? ''} ?`} onClose={() => setKickTarget(null)}>
        <p className="muted">Ce joueur quittera la salle et ne pourra pas revenir dans cette partie.</p>
        <div className="stack">
          <Button variant="turquoise" block onClick={() => setKickTarget(null)}>
            Annuler
          </Button>
          <Button
            variant="ghost"
            block
            icon={<LuUserX />}
            onClick={() => {
              if (kickTarget) props.onKick?.(kickTarget.id);
              setKickTarget(null);
            }}
          >
            Expulser
          </Button>
        </div>
      </Sheet>
    </main>
  );
}
