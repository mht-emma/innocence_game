import { LuArrowLeft, LuCheck } from 'react-icons/lu';
import { Avatar } from '../../components/avatars/Avatar';
import { AVATARS } from '../../components/avatars/avatars';
import { Mascot, type MascotExpression } from '../../components/mascot/Mascot';
import { Button, IconButton } from '../../components/ui/Button';
import { GameCard, JokerTokens, PlayerChip, TimerRing } from '../../components/ui/GameBits';
import { LEVELS } from '../../lib/levels';
import { navigate } from '../../lib/router';

const SWATCHES = [
  { name: 'Encre de nuit', hex: '#0F2629', role: 'Fond de la table' },
  { name: 'Encre 700', hex: '#163539', role: 'Surfaces' },
  { name: 'Brume', hex: '#A9C2C0', role: 'Texte secondaire' },
  { name: 'Papier médaillon', hex: '#F7EBD3', role: 'Cartes, boutons' },
  { name: 'Turquoise Innocence', hex: '#2EC4B6', role: 'Marque, action principale' },
  { name: 'Or ancien', hex: '#D4A24C', role: 'Jokers, badges, hôte' },
];

const EXPRESSIONS: Array<{ id: MascotExpression; label: string }> = [
  { id: 'malice', label: 'Malice (repos)' },
  { id: 'wink', label: 'Clin d’œil' },
  { id: 'laugh', label: 'Rire' },
  { id: 'victory', label: 'Victoire' },
  { id: 'surprise', label: 'Surprise' },
  { id: 'smug', label: 'Amusée' },
  { id: 'sleepy', label: 'Impatiente' },
];

/** Référence vivante du design system (Phase 2) : ce que le PO valide est ce que le code affiche. */
export function DesignScreen() {
  return (
    <main className="screen screen--wide design">
      <div className="topbar">
        <IconButton label="Retour" onClick={() => navigate('/')}>
          <LuArrowLeft />
        </IconButton>
      </div>
      <header className="design__intro">
        <h1 className="page-title">Design system</h1>
        <p className="muted">Playful premium, éditorial moderne. Une table de jeu, la nuit ; la lueur prend la couleur du niveau.</p>
      </header>

      <section className="design__section">
        <h2 className="section-title">Couleurs de base</h2>
        <div className="swatches">
          {SWATCHES.map((s) => (
            <figure key={s.hex} className="swatch">
              <span className="swatch__chip" style={{ background: s.hex }} />
              <figcaption>
                <strong>{s.name}</strong>
                <span className="muted tabular">{s.hex}</span>
                <span className="muted">{s.role}</span>
              </figcaption>
            </figure>
          ))}
        </div>
        <h3 className="design__sub">La température des niveaux</h3>
        <div className="level-ramp">
          {LEVELS.map((l) => (
            <span key={l.id} className="level-ramp__step" style={{ background: l.color, color: l.onColor }}>
              <span className="tabular">{l.id}</span>
              {l.name}
            </span>
          ))}
        </div>
      </section>

      <section className="design__section">
        <h2 className="section-title">Typographie</h2>
        <div className="type-specimen">
          <p className="type-specimen__display">Gelasio, pour les titres et les cartes</p>
          <p className="type-specimen__display type-specimen__display--italic">La mascotte parle en italique.</p>
          <p className="type-specimen__ui">DM Sans pour l’interface : lisible sur petit écran, chiffres tabulaires pour les scores 0123456789.</p>
        </div>
      </section>

      <section className="design__section">
        <h2 className="section-title">Mascotte</h2>
        <div className="mascot-grid">
          {EXPRESSIONS.map((e) => (
            <figure key={e.id}>
              <Mascot expression={e.id} size={150} />
              <figcaption className="muted">{e.label}</figcaption>
            </figure>
          ))}
        </div>
      </section>

      <section className="design__section">
        <h2 className="section-title">Avatars</h2>
        <div className="avatar-grid">
          {AVATARS.map((a) => (
            <figure key={a.id}>
              <Avatar id={a.id} size={84} />
              <figcaption>{a.name}</figcaption>
            </figure>
          ))}
        </div>
      </section>

      <section className="design__section">
        <h2 className="section-title">Cartes</h2>
        <div className="card-grid">
          <GameCard level={LEVELS[0]} kind="question" format="Individuelle" text="Quel est le surnom le plus gênant qu’on t’ait donné ?" points={2} />
          <GameCard level={LEVELS[2]} kind="challenge" format="Individuelle" text="Fais un compliment sincère à chaque joueur." points={3} />
          <GameCard level={LEVELS[4]} kind="surprise" format="Collective" text="Le vote de la mascotte : qui cache le mieux son jeu ?" points={3} personal />
        </div>
      </section>

      <section className="design__section">
        <h2 className="section-title">Composants</h2>
        <div className="component-row">
          <Button variant="turquoise">Créer une salle</Button>
          <Button variant="paper" icon={<LuCheck />}>
            J’ai répondu
          </Button>
          <Button variant="quiet">Joker</Button>
          <Button variant="ghost">Rejoindre</Button>
          <Button variant="turquoise" disabled>
            Indisponible
          </Button>
        </div>
        <div className="component-row">
          <TimerRing remaining={22} total={30} />
          <TimerRing remaining={4} total={30} />
          <JokerTokens left={2} />
          <JokerTokens left={1} />
        </div>
        <div className="component-row component-row--players">
          <PlayerChip nickname="Léa" avatarId="grenadine" isHost ready />
          <PlayerChip nickname="Yanis" avatarId="orage" ready={false} />
          <PlayerChip nickname="Inès" avatarId="figue" status="disconnected" />
          <PlayerChip nickname="Sam" avatarId="praline" score={14} jokers={1} active />
        </div>
      </section>
    </main>
  );
}
