import { useState } from 'react';
import { LuDownload, LuSettings2 } from 'react-icons/lu';
import { Mascot } from '../../components/mascot/Mascot';
import { Button, IconButton } from '../../components/ui/Button';
import { useInstall } from '../../lib/install';
import { navigate } from '../../lib/router';
import { PrefsSheet } from '../settings/PrefsSheet';

export function HomeScreen() {
  const [prefsOpen, setPrefsOpen] = useState(false);
  const { status } = useInstall();
  return (
    <main className="screen home">
      <div className="topbar">
        <span className="brand-mark" aria-hidden="true" />
        <IconButton label="Préférences" onClick={() => setPrefsOpen(true)}>
          <LuSettings2 />
        </IconButton>
      </div>

      <section className="home__stage">
        <div className="home__mascot">
          <Mascot expression="malice" size={250} />
        </div>
        <h1 className="home__title">Innocence</h1>
        <p className="home__quote">« Je ne suis pas là pour vous juger… juste pour découvrir vos secrets. »</p>
      </section>

      <section className="home__actions stack">
        <Button variant="turquoise" size="lg" block onClick={() => navigate('/profil?suite=creer')}>
          Créer une salle
        </Button>
        <Button variant="ghost" size="lg" block onClick={() => navigate('/rejoindre')}>
          Rejoindre avec un code
        </Button>
        <p className="home__fine muted">De 2 à 4 joueurs, réservé aux adultes. Chaque joueur sur son téléphone, ensemble ou à distance.</p>
        {(status === 'prompt' || status === 'ios') && (
          <button className="demo-link home__install" onClick={() => setPrefsOpen(true)}>
            <LuDownload aria-hidden="true" /> Installer l’application sur ce téléphone
          </button>
        )}
      </section>

      <PrefsSheet open={prefsOpen} onClose={() => setPrefsOpen(false)} />
    </main>
  );
}
