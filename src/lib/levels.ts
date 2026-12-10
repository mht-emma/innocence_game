/** Les 5 niveaux du jeu (GAME_RULES §2). La couleur pilote la lueur ambiante et les cartes. */
export interface Level {
  id: 1 | 2 | 3 | 4 | 5;
  name: string;
  /** Réplique de la mascotte à l'ouverture du niveau. */
  intro: string;
  color: string;
  /** Couleur du texte posé sur la couleur du niveau. */
  onColor: string;
}

export const LEVELS: Level[] = [
  { id: 1, name: 'Innocence', intro: 'On commence gentiment. Profitez-en, ça ne durera pas.', color: '#2EC4B6', onColor: '#0B1D20' },
  { id: 2, name: 'Curiosité', intro: 'Vos petites habitudes m’intéressent beaucoup. Beaucoup trop.', color: '#F4B942', onColor: '#2A1C05' },
  { id: 3, name: 'Attraction', intro: 'Parlons de cœurs. Et de qui les fait battre.', color: '#FF7F6E', onColor: '#2E0D08' },
  { id: 4, name: 'Sans filtre', intro: 'Plus de détours. Vous pouvez toujours refuser… Héhéhé.', color: '#E84A7F', onColor: '#FFF4F7' },
  { id: 5, name: 'Zone rouge', intro: 'Dernier niveau. Je ne suis pas là pour juger… juste pour savoir.', color: '#C81D3A', onColor: '#FFF1F2' },
];

export function getLevel(id: number): Level {
  return LEVELS[Math.min(Math.max(id, 1), 5) - 1];
}
