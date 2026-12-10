import { LuDownload, LuShare } from 'react-icons/lu';
import { Button } from '../../components/ui/Button';
import { Sheet, Toggle } from '../../components/ui/Controls';
import { useInstall } from '../../lib/install';
import { play } from '../../lib/sound';
import { applyMotionPref, prefs, useStore } from '../../lib/storage';

/** Réglages de l'appareil : sons, vibrations, animations (F-29) et installation (D-P11). */
export function PrefsPanel() {
  const p = useStore(prefs);
  const { status, install } = useInstall();
  return (
    <div className="stack prefs">
      <Toggle
        label="Sons"
        description="Effets sonores et rire de la mascotte."
        checked={p.sound}
        onChange={(sound) => {
          prefs.set({ sound });
          if (sound) play('giggle');
        }}
      />
      <Toggle label="Vibrations" description="Le téléphone vibre quand c’est ton tour (Android)." checked={p.haptics} onChange={(haptics) => prefs.set({ haptics })} />
      <Toggle
        label="Animations"
        description="Mascotte animée, révélation des cartes, transitions."
        checked={p.motion}
        onChange={(motion) => {
          prefs.set({ motion });
          applyMotionPref(motion);
        }}
      />

      {status !== 'installed' && status !== 'unavailable' && (
        <div className="install-box">
          <p className="toggle__label">Installer Innocence</p>
          {status === 'prompt' ? (
            <>
              <p className="toggle__desc">Ajoute le jeu à ton écran d’accueil : il s’ouvre en plein écran, comme une application.</p>
              <Button variant="turquoise" icon={<LuDownload />} onClick={install}>
                Installer l’application
              </Button>
            </>
          ) : (
            <p className="toggle__desc">
              Sur iPhone : touche <LuShare aria-label="Partager" className="inline-icon" /> dans Safari, puis « Sur l’écran d’accueil ».
            </p>
          )}
        </div>
      )}
      {status === 'installed' && <p className="muted install-ok">L’application est installée sur cet appareil.</p>}

      <p className="muted" style={{ fontSize: 'var(--fs-sm)' }}>
        Ces réglages restent sur cet appareil.
      </p>
    </div>
  );
}

export function PrefsSheet({ open, onClose }: { open: boolean; onClose: () => void }) {
  return (
    <Sheet open={open} title="Réglages" onClose={onClose}>
      <PrefsPanel />
    </Sheet>
  );
}
