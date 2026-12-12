/** Badges (GAME_RULES §12). Les critères sont calculés par le serveur (private.evaluate_badges). */
export const BADGES: Record<string, { name: string; description: string }> = {
  eclair: { name: 'Éclair', description: '5 réponses en moins de 5 secondes.' },
  comedien: { name: 'Comédien', description: '3 défis réussis.' },
  esprit_equipe: { name: 'Esprit d’équipe', description: 'A joué toutes les cartes collectives.' },
  chanceux: { name: 'Chanceux', description: '2 cartes surprises tirées pour lui.' },
  petit_malin: { name: 'Petit malin', description: 'Ses jokers sur les défis et les niveaux les plus audacieux.' },
  perseverant: { name: 'Persévérant', description: 'Aucun temps écoulé au dernier niveau.' },
  audacieux: { name: 'Audacieux', description: 'Ni joker ni refus aux niveaux 4 et 5.' },
  stratege: { name: 'Stratège', description: 'Ses 2 jokers joués, et pourtant sur le podium.' },
  sans_faute: { name: 'Sans faute', description: 'Aucun temps écoulé de toute la partie.' },
  clown: { name: 'Clown officiel', description: 'Désigné par les autres comme le plus drôle.' },
  roi: { name: 'Roi ou reine du jeu', description: 'Meilleur score de la partie.' },
};

export const RARITY_LABEL: Record<string, string> = {
  common: 'Commun',
  rare: 'Rare',
  epic: 'Épique',
  legendary: 'Légendaire',
  honorary: 'Honorifique',
};
