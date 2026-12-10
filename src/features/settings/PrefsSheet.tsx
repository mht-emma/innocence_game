import { LuDownload, LuShare } from 'react-icons/lu';
import { Button } from '../../components/ui/Button';
import { Sheet, Toggle } from '../../components/ui/Controls';
import { useInstall } from '../../lib/install';
import { applyMotionPref, prefs, useStore } from '../../lib/storage';

/** Préférences de l'appareil : sons, animations (F-29) et installation de l'application (D-P11). */
export function PrefsSheet({ open, onClose }: { open: boolean; onClose: () => void }) {
  const p = useStore(prefs);
  const { status, install } = useInstall();
  return (
    <Sheet open={open} title="Préférences" onClose={onClose}>
      <Toggle
        label="Animations"
        description="Mascotte animée, révélation des cartes, transitions."
        checked={p.motion}
        onChange={(motion) => {
          prefs.set({ motion });
          applyMotionPref(motion);
        }}
      />
      <Toggle label="Sons" description="Effets sonores et rire de la mascotte." checked={p.sound} onChange={(sound) => prefs.set({ sound })} />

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
    </Sheet>
  );
}
