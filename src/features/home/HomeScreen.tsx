import { LuDownload } from 'react-icons/lu';
import { Mascot } from '../../components/mascot/Mascot';
import { Button } from '../../components/ui/Button';
import { useInstall } from '../../lib/install';
import { isLive } from '../../lib/supabase/client';
import { LuFlaskConical } from 'react-icons/lu';
import { navigate } from '../../lib/router';
import { play } from '../../lib/sound';

export function HomeScreen() {
  const { status } = useInstall();
  return (
    <main className="screen screen--nav home">
      <div className="topbar">
        <span className="brand-mark" aria-hidden="true" />
      </div>

      <section className="home__stage">
        <button className="home__mascot" aria-label="Chatouiller la mascotte" onClick={() => play('giggle')}>
          <Mascot expression="malice" size={250} />
        </button>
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
        {isLive && (
          <button className="demo-link" onClick={() => navigate('/profil?suite=demo')}>
            <LuFlaskConical aria-hidden="true" /> Essayer seul en démo, avec des joueurs simulés
          </button>
        )}
        <p className="home__fine muted">De 2 à 4 joueurs, réservé aux adultes. Chaque joueur sur son téléphone, ensemble ou à distance.</p>
        {(status === 'prompt' || status === 'ios') && (
          <button className="demo-link home__install" onClick={() => navigate('/reglages')}>
            <LuDownload aria-hidden="true" /> Installer l’application sur ce téléphone
          </button>
        )}
      </section>

    </main>
  );
}
