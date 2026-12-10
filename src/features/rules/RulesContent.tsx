import { LEVELS } from '../../lib/levels';
import { JokerTokens } from '../../components/ui/GameBits';

/** « Comment jouer » : règles résumées (source : docs/GAME_RULES.md). */
export function RulesContent() {
  return (
    <div className="rules">
      <section>
        <h3>Le principe</h3>
        <p>
          De 2 à 4 joueurs, chacun sur son téléphone. La partie traverse 5 niveaux de 10 cartes, de plus en plus audacieux. Questions, défis et cartes surprises : répondez,
          relevez, marquez des points.
        </p>
        <ol className="rules__levels">
          {LEVELS.map((l) => (
            <li key={l.id} style={{ ['--lv' as string]: l.color }}>
              <span className="tabular">{l.id}</span> {l.name}
            </li>
          ))}
        </ol>
      </section>

      <section>
        <h3>À qui de jouer ?</h3>
        <ul>
          <li>
            <strong>Carte individuelle</strong> : un joueur est désigné, à tour de rôle et au hasard, de façon équilibrée. Chez lui, la mascotte annonce « À toi de jouer ».
          </li>
          <li>
            <strong>Carte collective</strong> (« Tout le monde ») : chacun répond, puis valide de son côté.
          </li>
          <li>
            <strong>Nomination</strong> : le joueur désigné répond en nommant un autre joueur.
          </li>
          <li>
            <strong>Défi</strong> : le joueur désigné le relève, les autres confirment. Les défis ont deux fois plus de temps.
          </li>
        </ul>
      </section>

      <section>
        <h3>Comment répondre</h3>
        <p>À voix haute, ensemble ou par appel. Bientôt : en écrivant sur la carte (la réponse s’efface au tour suivant) ou dans le chat de la salle.</p>
      </section>

      <section>
        <h3>
          Jokers et refus <JokerTokens left={2} size="sm" />
        </h3>
        <ul>
          <li>Chaque joueur a 2 jokers, visibles par tous. Un joker passe n’importe quelle carte et la renvoie à un autre joueur.</li>
          <li>Une carte marquée personnelle peut toujours être refusée, gratuitement, sans aucune pénalité. Refuser n’est jamais perdre.</li>
        </ul>
      </section>

      <section>
        <h3>Les points</h3>
        <table className="rules__points">
          <tbody>
            <tr>
              <td>Question</td>
              <td className="tabular">+2</td>
            </tr>
            <tr>
              <td>Défi</td>
              <td className="tabular">+3</td>
            </tr>
            <tr>
              <td>Carte surprise</td>
              <td className="tabular">+2 ou +3</td>
            </tr>
            <tr>
              <td>Joker, refus ou temps écoulé</td>
              <td className="tabular">0</td>
            </tr>
          </tbody>
        </table>
        <p>Jamais de points négatifs. Des badges rapportent des bonus en fin de partie. En cas d’égalité, un mini-défi départage les ex æquo.</p>
      </section>

      <section>
        <h3>Vos secrets restent entre vous</h3>
        <p>Le jeu n’enregistre jamais vos réponses. La salle et son chat disparaissent quand la partie se termine.</p>
      </section>
    </div>
  );
}
