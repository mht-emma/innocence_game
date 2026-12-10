/**
 * Banque de cartes et tirage d'une partie (GAME_RULES §2).
 *
 * ⚠ En Phase 5, le tirage est fait par le serveur (`start_game`) et la banque n'est plus
 * envoyée au navigateur (les clients ne doivent pas pouvoir lire les cartes à venir).
 * Ce module sert de spécification exécutable de l'algorithme, et à la démo locale.
 */
import level1 from '../../supabase/seed/cards/level-1.json';
import level2 from '../../supabase/seed/cards/level-2.json';
import level3 from '../../supabase/seed/cards/level-3.json';
import level4 from '../../supabase/seed/cards/level-4.json';
import level5 from '../../supabase/seed/cards/level-5.json';

export type CardKind = 'question' | 'challenge' | 'surprise';
export type Format = 'individual' | 'collective' | 'nomination';
export type EffectType = 'vote' | 'flash' | 'gift_joker' | 'together' | 'swap' | 'double';

export interface Card {
  id: string;
  level: 1 | 2 | 3 | 4 | 5;
  kind: CardKind;
  format: Format;
  personal: boolean;
  points: number;
  text: string;
  effect?: { type: EffectType; seconds?: number };
}

export const BANK: Card[] = [level1, level2, level3, level4, level5].flatMap((l) => l.cards as Card[]);

export interface DeckOptions {
  maxLevel: 3 | 4 | 5;
  surprises: boolean;
  /** 10 en jeu réel. Moins en démo pour aller vite. */
  cardsPerLevel?: number;
  /** Cartes déjà vues dans la salle (rejouer sans répétition tant que la banque le permet). */
  exclude?: ReadonlySet<string>;
  random?: () => number;
}

function shuffle<T>(arr: T[], random: () => number): T[] {
  const a = [...arr];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

/** Tire n cartes, en privilégiant celles qui n'ont pas encore été vues. */
function pick(pool: Card[], n: number, exclude: ReadonlySet<string>, random: () => number) {
  const fresh = shuffle(pool.filter((c) => !exclude.has(c.id)), random);
  const seen = shuffle(pool.filter((c) => exclude.has(c.id)), random);
  return [...fresh, ...seen].slice(0, n);
}

/**
 * Compose une partie : par niveau, 7 questions et 3 défis (proportions conservées si la partie est
 * raccourcie). 1 à 2 cartes surprises remplacent des questions (D-G5) : jamais en premier tour,
 * jamais deux de suite. Le total par niveau ne change pas.
 */
export function buildGameDeck(bank: Card[], opts: DeckOptions): Card[] {
  const { maxLevel, surprises, cardsPerLevel = 10, exclude = new Set(), random = Math.random } = opts;
  const deck: Card[] = [];
  for (let level = 1; level <= maxLevel; level++) {
    const cards = bank.filter((c) => c.level === level);
    const nChallenges = Math.max(1, Math.round(cardsPerLevel * 0.3));
    const nQuestionSlots = cardsPerLevel - nChallenges;
    const wanted = surprises ? 1 + (random() < 0.5 ? 1 : 0) : 0;

    // Positions des surprises : pas la première, et jamais adjacentes entre elles.
    const positions: number[] = [];
    for (const p of shuffle(
      Array.from({ length: cardsPerLevel - 1 }, (_, i) => i + 1),
      random,
    )) {
      if (positions.length === wanted) break;
      if (positions.every((q) => Math.abs(q - p) > 1)) positions.push(p);
    }
    positions.sort((a, b) => a - b);
    const nSurprises = Math.min(positions.length, nQuestionSlots);

    const base = shuffle(
      [
        ...pick(cards.filter((c) => c.kind === 'question'), nQuestionSlots - nSurprises, exclude, random),
        ...pick(cards.filter((c) => c.kind === 'challenge'), nChallenges, exclude, random),
      ],
      random,
    );
    const surpriseCards = pick(cards.filter((c) => c.kind === 'surprise'), nSurprises, exclude, random);
    const total = base.length + surpriseCards.length;

    const levelDeck: Card[] = [];
    let b = 0;
    let s = 0;
    for (let i = 0; i < total; i++) {
      if (positions[s] === i) levelDeck.push(surpriseCards[s++]);
      else levelDeck.push(base[b++]);
    }
    deck.push(...levelDeck);
  }
  return deck;
}
