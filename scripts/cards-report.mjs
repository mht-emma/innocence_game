// Génère docs/CARTES.md (relecture de la banque par le PO). Usage : node scripts/cards-report.mjs
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';

const DIR = new URL('../supabase/seed/cards/', import.meta.url);
const FORMAT = { individual: 'Individuelle', collective: 'Collective', nomination: 'Nomination' };
const EFFECT = { vote: 'Vote', flash: 'Vérité éclair', gift_joker: 'Joker cadeau', together: 'Tous ensemble', swap: 'Échange de rôle', double: 'Double ou rien' };
const files = readdirSync(DIR).filter((f) => f.endsWith('.json')).sort((a, b) => (a.startsWith('tie') ? 1 : b.startsWith('tie') ? -1 : a.localeCompare(b)));

let md = `# Banque de cartes — relecture

> Généré automatiquement à partir de \`supabase/seed/cards/*.json\` (\`node scripts/cards-report.mjs\`). **Ne pas modifier ce fichier à la main** : modifier les JSON, puis relancer le script.
>
> Charte (D-C2) : jamais humiliant, aucun tiers absent visé, rien d'explicite. 🔒 = carte personnelle ou intime, refusable sans pénalité.
> Pour signaler une carte à changer, indiquer son identifiant (ex. \`L3-Q-007\`).

`;
const esc = (t) => t.replace(/\|/g, '\\|');
for (const f of files) {
  const { level, name, cards } = JSON.parse(readFileSync(new URL(f, DIR), 'utf8'));
  md += `## ${level ? `Niveau ${level} — ${name}` : 'Cartes de départage'}\n\n`;
  const groups = level ? [['question', 'Questions'], ['challenge', 'Défis'], ['surprise', 'Cartes surprises']] : [['tiebreak', 'Mini-défis de départage']];
  for (const [kind, title] of groups) {
    const list = cards.filter((c) => c.kind === kind);
    md += `### ${title} (${list.length})\n\n| ID | ${kind === 'surprise' ? 'Effet' : 'Format'} | Pts | | Texte |\n|---|---|---:|---|---|\n`;
    for (const c of list) md += `| \`${c.id}\` | ${kind === 'surprise' ? EFFECT[c.effect.type] : FORMAT[c.format]} | ${c.points || '—'} | ${c.personal ? '🔒' : ''} | ${esc(c.text)} |\n`;
    md += '\n';
  }
}
writeFileSync(new URL('../docs/CARTES.md', import.meta.url), md);
console.log('docs/CARTES.md généré.');
