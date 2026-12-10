import { useEffect, useState, type ReactNode } from 'react';
import { LuBookOpen, LuDoorClosed, LuDoorOpen, LuHouse, LuKeyRound, LuMenu, LuPlay, LuSettings2 } from 'react-icons/lu';
import { Link, useLocation } from '../../lib/router';
import { RulesContent } from '../../features/rules/RulesContent';
import { PrefsPanel } from '../../features/settings/PrefsSheet';
import { Button, IconButton } from './Button';
import { Sheet } from './Controls';

const TABS: Array<{ to: string; label: string; icon: ReactNode }> = [
  { to: '/', label: 'Accueil', icon: <LuHouse /> },
  { to: '/rejoindre', label: 'Rejoindre', icon: <LuKeyRound /> },
  { to: '/regles', label: 'Comment jouer', icon: <LuBookOpen /> },
  { to: '/reglages', label: 'Réglages', icon: <LuSettings2 /> },
];

/** Barre de navigation du bas, sur les écrans hors partie. */
export function BottomNav() {
  const { pathname } = useLocation();
  return (
    <nav className="bottom-nav" aria-label="Navigation principale">
      {TABS.map((t) => (
        <Link key={t.to} to={t.to} className={`bottom-nav__item ${pathname === t.to ? 'is-on' : ''}`}>
          <span className="bottom-nav__icon" aria-hidden="true">
            {t.icon}
          </span>
          <span className="bottom-nav__label">{t.label}</span>
        </Link>
      ))}
    </nav>
  );
}

const BACK_EVENT = 'innocence:back';

/**
 * À appeler une fois par salle : intercepte le bouton « retour » et le transforme en demande
 * de confirmation (affichée par le GameMenu monté à ce moment-là).
 */
export function useBackGuard() {
  useEffect(() => {
    window.history.pushState({ innocenceGuard: true }, '', window.location.href);
    const onPop = () => {
      window.history.pushState({ innocenceGuard: true }, '', window.location.href);
      window.dispatchEvent(new Event(BACK_EVENT));
    };
    window.addEventListener('popstate', onPop);
    return () => window.removeEventListener('popstate', onPop);
  }, []);
}

/**
 * Menu de partie : toujours accessible dans une salle (lobby, jeu, fin).
 * Évite qu'un joueur soit bloqué, en particulier dans l'application installée,
 * où il n'y a pas de bouton « retour » du navigateur.
 */
export function GameMenu({ onQuit, quitNote, onCloseRoom }: { onQuit: () => void; quitNote?: string; onCloseRoom?: () => void }) {
  const [open, setOpen] = useState(false);
  const [view, setView] = useState<'menu' | 'rules' | 'prefs' | 'quit' | 'close'>('menu');

  // Le bouton « retour » (Android, navigateur) ouvre la confirmation au lieu de quitter brutalement
  useEffect(() => {
    const onBack = () => {
      setView('quit');
      setOpen(true);
    };
    window.addEventListener(BACK_EVENT, onBack);
    return () => window.removeEventListener(BACK_EVENT, onBack);
  }, []);

  const close = () => {
    setOpen(false);
    setView('menu');
  };
  const titles = { menu: 'Menu', rules: 'Comment jouer', prefs: 'Réglages', quit: 'Quitter la salle ?', close: 'Fermer la salle pour tous ?' };

  return (
    <>
      <IconButton
        label="Menu de la partie"
        onClick={() => {
          setView('menu');
          setOpen(true);
        }}
      >
        <LuMenu />
      </IconButton>
      <Sheet open={open} title={titles[view]} onClose={close}>
        {view === 'menu' && (
          <div className="menu-list">
            <button className="menu-list__item" onClick={close}>
              <LuPlay aria-hidden="true" /> Reprendre
            </button>
            <button className="menu-list__item" onClick={() => setView('rules')}>
              <LuBookOpen aria-hidden="true" /> Comment jouer
            </button>
            <button className="menu-list__item" onClick={() => setView('prefs')}>
              <LuSettings2 aria-hidden="true" /> Réglages
            </button>
            <button className="menu-list__item menu-list__item--danger" onClick={() => setView('quit')}>
              <LuDoorOpen aria-hidden="true" /> Quitter la salle
            </button>
            {onCloseRoom && (
              <button className="menu-list__item menu-list__item--danger" onClick={() => setView('close')}>
                <LuDoorClosed aria-hidden="true" /> Fermer la salle pour tous
              </button>
            )}
          </div>
        )}
        {view === 'rules' && (
          <>
            <RulesContent />
            <Button variant="quiet" block onClick={() => setView('menu')}>
              Retour au menu
            </Button>
          </>
        )}
        {view === 'prefs' && (
          <>
            <PrefsPanel />
            <Button variant="quiet" block onClick={() => setView('menu')}>
              Retour au menu
            </Button>
          </>
        )}
        {view === 'close' && (
          <>
            <p className="muted">Tous les joueurs seront renvoyés à l’accueil, et la salle sera supprimée avec tout son contenu.</p>
            <div className="stack">
              <Button variant="turquoise" block onClick={close}>
                Annuler
              </Button>
              <Button
                variant="ghost"
                block
                icon={<LuDoorClosed />}
                onClick={() => {
                  close();
                  onCloseRoom?.();
                }}
              >
                Fermer la salle
              </Button>
            </div>
          </>
        )}
        {view === 'quit' && (
          <>
            <p className="muted">{quitNote ?? 'Ta place reste réservée 2 minutes. Tu pourras revenir avec le code de la salle.'}</p>
            <div className="stack">
              <Button variant="turquoise" block onClick={close}>
                Rester
              </Button>
              <Button
                variant="ghost"
                block
                icon={<LuDoorOpen />}
                onClick={() => {
                  close();
                  onQuit();
                }}
              >
                Quitter
              </Button>
            </div>
          </>
        )}
      </Sheet>
    </>
  );
}
