import { useEffect } from 'react';
import { Mascot } from '../components/mascot/Mascot';
import { Button } from '../components/ui/Button';
import { BottomNav } from '../components/ui/Nav';
import { DesignScreen } from '../features/design/DesignScreen';
import { HomeScreen } from '../features/home/HomeScreen';
import { DemoRoomScreen, RoomScreen } from '../features/lobby/RoomScreen';
import { JoinScreen } from '../features/profile/JoinScreen';
import { ProfileScreen } from '../features/profile/ProfileScreen';
import { RulesScreen } from '../features/rules/RulesScreen';
import { SettingsScreen } from '../features/settings/SettingsScreen';
import { matchPath, navigate, useLocation } from '../lib/router';
import { unlockAudioOnFirstGesture } from '../lib/sound';
import { applyMotionPref, prefs } from '../lib/storage';

/** Écrans hors partie : barre de navigation en bas. */
const NAV_ROUTES = ['/', '/rejoindre', '/regles', '/reglages'];

export function App() {
  const { pathname } = useLocation();

  useEffect(() => {
    applyMotionPref(prefs.get().motion);
    unlockAudioOnFirstGesture();
  }, []);

  let screen;
  const room = matchPath('/salle/:code', pathname);
  if (pathname === '/') screen = <HomeScreen />;
  else if (pathname === '/rejoindre') screen = <JoinScreen />;
  else if (pathname === '/profil') screen = <ProfileScreen />;
  else if (pathname === '/regles') screen = <RulesScreen />;
  else if (pathname === '/reglages') screen = <SettingsScreen />;
  else if (pathname === '/design') screen = <DesignScreen />;
  else if (pathname === '/demo') screen = <DemoRoomScreen />;
  else if (room) screen = <RoomScreen key={room.code} code={room.code.toUpperCase()} />;
  else screen = <NotFound />;

  return (
    <div className="app-shell">
      {screen}
      {NAV_ROUTES.includes(pathname) && <BottomNav />}
    </div>
  );
}

function NotFound() {
  return (
    <main className="screen not-found">
      <Mascot expression="surprise" size={200} />
      <h1 className="page-title">Cette page n’existe pas</h1>
      <p className="muted">Le lien est peut-être incomplet. Vérifie-le, ou repars de l’accueil.</p>
      <Button variant="turquoise" size="lg" block onClick={() => navigate('/')}>
        Retour à l’accueil
      </Button>
    </main>
  );
}
