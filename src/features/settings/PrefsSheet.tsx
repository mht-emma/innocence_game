import { Sheet, Toggle } from '../../components/ui/Controls';
import { applyMotionPref, prefs, useStore } from '../../lib/storage';

/** Préférences de l'appareil : sons et animations (F-29). */
export function PrefsSheet({ open, onClose }: { open: boolean; onClose: () => void }) {
  const p = useStore(prefs);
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
      <p className="muted" style={{ fontSize: 'var(--fs-sm)' }}>
        Ces réglages restent sur cet appareil.
      </p>
    </Sheet>
  );
}
