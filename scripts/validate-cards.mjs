// Vérifie la banque de cartes (supabase/seed/cards). Usage : node scripts/validate-cards.mjs
import { readFileSync, readdirSync } from 'node:fs';

const DIR = new URL('../supabase/seed/cards/', import.meta.url);
const EFFECTS = ['vote', 'flash', 'gift_joker', 'together', 'swap', 'double'];
const FORMATS = ['individual', 'collective', 'nomination'];
// Stock minimal pour 6 parties sans répétition (D-C1, étendu le 2026-12-10) : par partie et par niveau,
// 7 questions (dont 1 à 2 remplacées par des surprises), 3 défis, jusqu'à 2 surprises.
const MIN = { question: 42, challenge: 18, surprise: 12 };

const errors = [];
const ids = new Set();
const err = (id, msg) => errors.push(`${id} : ${msg}`);
let total = 0;

for (const file of readdirSync(DIR).filter((f) => f.endsWith('.json')).sort()) {
  const { level, cards } = JSON.parse(readFileSync(new URL(file, DIR), 'utf8'));
  const count = { question: 0, challenge: 0, surprise: 0, tiebreak: 0 };
  for (const c of cards) {
    total++;
    count[c.kind] = (count[c.kind] ?? 0) + 1;
    if (ids.has(c.id)) err(c.id, 'identifiant en double');
    ids.add(c.id);
    if (c.level !== level) err(c.id, `niveau ${c.level} dans le fichier du niveau ${level}`);
    const prefix = c.kind === 'tiebreak' ? /^TB-\d{3}$/ : new RegExp(`^L${level}-${{ question: 'Q', challenge: 'D', surprise: 'S' }[c.kind]}-\\d{3}$`);
    if (!prefix.test(c.id)) err(c.id, 'identifiant mal formé');
    if (!FORMATS.includes(c.format)) err(c.id, `format inconnu « ${c.format} »`);
    if (typeof c.personal !== 'boolean') err(c.id, 'champ personal manquant');
    if (!c.text || c.text.length < 15) err(c.id, 'texte trop court');
    if (c.text.length > 170) err(c.id, `texte trop long (${c.text.length} caractères, max 170)`);
    if (/'/.test(c.text)) err(c.id, 'apostrophe droite : utiliser ’');
    if (!/[.?!»]$/.test(c.text.trim())) err(c.id, 'ponctuation finale manquante');
    if (/[^\s\u00a0\u202f][?!;:]/.test(c.text)) err(c.id, "espace manquante avant ? ! : ; (typographie française)");
    if (c.kind === 'question' && c.points !== 2) err(c.id, 'une question vaut 2 points');
    if (c.kind === 'challenge' && c.points !== 3) err(c.id, 'un défi vaut 3 points');
    if (c.kind === 'surprise') {
      if (![2, 3].includes(c.points)) err(c.id, 'une surprise vaut 2 ou 3 points');
      if (!EFFECTS.includes(c.effect?.type)) err(c.id, `effet inconnu « ${c.effect?.type} »`);
    }
    if (c.kind === 'question' && c.format === 'nomination' && !c.text.startsWith('Désigne')) err(c.id, 'une nomination commence par « Désigne »');
    if (c.format === 'collective' && ['question', 'challenge'].includes(c.kind) && !c.text.startsWith('Tout le monde')) err(c.id, 'une carte collective commence par « Tout le monde »');
  }
  if (level > 0) for (const [k, min] of Object.entries(MIN)) if (count[k] < min) err(`Niveau ${level}`, `${count[k]} ${k}, minimum ${min}`);
  console.log(`Niveau ${level || 'départage'} : ${count.question} questions, ${count.challenge} défis, ${count.surprise} surprises${count.tiebreak ? `, ${count.tiebreak} départages` : ''}`);
}

console.log(`Total : ${total} cartes`);
if (errors.length) {
  console.error(`\n${errors.length} erreur(s) :\n- ${errors.join('\n- ')}`);
  process.exit(1);
}
console.log('Banque valide.');
