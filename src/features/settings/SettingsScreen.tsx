import { Link } from '../../lib/router';
import { PrefsPanel } from './PrefsSheet';

export function SettingsScreen() {
  return (
    <main className="screen screen--nav">
      <h1 className="page-title">Réglages</h1>
      <PrefsPanel />
      <p className="muted settings__design">
        Curieux de l’envers du décor ? <Link to="/design">Voir le design system</Link>
      </p>
    </main>
  );
}
