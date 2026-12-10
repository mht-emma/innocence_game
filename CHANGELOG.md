# Changelog

Format inspiré de [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/).

## [Non publié]

### Ajouté — 2026-12-10 · Phases 2 et 3
- **Design system v1** : palette « table de nuit » avec une couleur par niveau, typographies auto-hébergées (Gelasio, DM Sans), jetons CSS, page de référence `/design`.
- **Mascotte Innocence** en SVG volumétrique, avec 7 expressions animées et le médaillon à spirale asymétrique.
- **12 avatars** originaux (créatures du même univers).
- **Projet frontend** Vite + React + TypeScript : mini-routeur, composants UI (bouton pressable, carte de jeu, chronomètre circulaire, jetons de joker, joueur, feuille modale…).
- **Écrans** : accueil, rejoindre, profil (18+, invité ou compte, pseudo, avatar), salle d'attente (code, invitation, places, prêt, paramètres de l'hôte), intro de niveau, tour de jeu, fin de niveau, écran final (podium, scores, badges, rejouer), préférences, 404.
- **Moteur de démonstration local** (provisoire) avec joueurs simulés et règles validées, pour juger l'expérience avant le backend.
- `vercel.json` : réécriture SPA et en-têtes de sécurité.

### Modifié — 2026-12-09
- Arbitrages du PO intégrés dans toutes les spécifications : joker = renvoi de la carte, validation des défis par les autres joueurs, surprise à la place d'une question, badge Roi/Reine honorifique, 18+ et niveau maximal, **choix invité ou compte**.
- Choix techniques signalés : CSS natif, animations CSS, react-icons (Lucide + Phosphor), mini-routeur (D-T6 à D-T9).

### Corrigé — 2026-12-10
- La bulle de résultat du tour précédent restait affichée sur la carte suivante.
- L'écran final n'affichait pas le 4e joueur : la liste complète des scores a été ajoutée.
- Élision des prénoms (« au tour d'Inès »), libellés trop longs sur petit écran.


### Ajouté — 2026-12-09 · Phases 0 et 1
- Rapport d'audit de l'infrastructure (`docs/AUDIT_PHASE0.md`).
- Documentation fondatrice : README, PLAN, FICHIERS, CHANGELOG.
- Spécifications : produit, règles du jeu, architecture technique, schéma de base de données, temps réel, design system, écrans et parcours, sécurité, plan de test.
- Registre des décisions (`docs/DECISIONS.md`) : 18 décisions validées formalisées, 33 décisions ouvertes, dont 9 bloquantes, et 2 contradictions relevées dans le mandat (joker/refus, badge Roi/Reine).
- `.gitignore` et `.env.example`.

Aucun code applicatif à ce stade (conformément au mandat).
