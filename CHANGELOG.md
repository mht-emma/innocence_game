# Changelog

Format inspiré de [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/).

## [Non publié]

### Ajouté — 2026-12-12 · Phase 5b : règles complètes
- **Cartes surprises** : vote de la mascotte (chacun désigne un joueur), échange de rôle (choix du partenaire, les deux gagnent), double ou rien (×2 sur la prochaine réussite, indicateur visible), tous ensemble (points seulement si tout le monde joue le jeu).
- **Réponse écrite éphémère** : saisie facultative, affichée en direct sous la carte chez tous, effacée au tour suivant, jamais enregistrée.
- **Fin de partie** : vote du Clown officiel, badges calculés par le serveur avec bonus et révélation animée, total points + bonus, départage arbitré par les autres joueurs (sinon rang partagé), couronne du Roi ou de la Reine.
- **Rejouer ensemble** : retour en salle d'attente avec les mêmes joueurs, nouvelles cartes.
- Tests : 2e suite SQL (5b), parcours complet à 3 navigateurs avec chaque effet, départage et rejouer.

### Corrigé — 2026-12-12
- Échange de rôle : la règle « choisis d'abord un partenaire » était contournable (comparaison avec une valeur vide).
- Cartes surprises : libellé raccourci ; carte de départage sans « +0 ».


### Ajouté — 2026-12-10 (nuit) · Phase 5a : partie en ligne jouable
- **Moteur de jeu serveur** (migration 4) : tirage des cartes par le serveur (règles de composition, cartes déjà vues évitées), désignation équilibrée, chrono calculé par le serveur, valider / joker avec renvoi / refus, vote de confirmation des défis, points, fins de niveau à valider ensemble, fin de partie.
- **Partie en ligne** : intro de niveau, carte face cachée puis révélée en même temps sur tous les téléphones, signal « à toi » (son et vibration), votes, bulles de résultats, fin de niveau, podium et scores.
- Les chronos oubliés sont clos par la tâche planifiée, même si plus personne n'est connecté.
- Tests : 66 vérifications SQL de plus (127 au total), concurrence (4 validations et fin de chrono simultanées), partie complète à 3 navigateurs.

### Corrigé — 2026-12-10 (nuit)
- Défi collectif : le premier joueur qui validait bloquait les autres (le vote est désormais réservé aux défis individuels, D-G15).
- La fin du chrono n'était jamais signalée au serveur (délai annulé à chaque rafraîchissement de l'horloge).


### Ajouté — 2026-12-10 (nuit) · Phase 4 : multijoueur réel (salle d'attente)
- **Base Supabase** : tables `rooms`, `players`, `cards` (366 cartes), 9 fonctions RPC (créer, rejoindre, prêt, paramètres, expulser, quitter, fermer, signal de vie, état de la salle), canal temps réel privé par salle, maintenance planifiée (déconnectés, absents, transfert d'hôte, purge des salles et des invités abandonnés).
- **Sécurité** : aucun accès direct aux tables, joueur déduit de la session, fonctions internes inaccessibles, anti-abus.
- `supabase/INSTALL.sql` : installation en un seul collage, ré-exécutable ; guide `docs/INSTALL_SUPABASE.md`.
- **Frontend** : connexion invité automatique, option compte par email (lien de confirmation, place conservée), salle d'attente synchronisée en temps réel, statut en ligne, expulsion, fermeture de salle pour tous, écrans d'erreur clairs. Démo toujours disponible (`/demo`).
- **Tests** : 61 vérifications SQL, test de concurrence (6 candidats pour 1 place), parcours à 3 et 5 navigateurs sur une passerelle locale.

### Corrigé
- Deux réglages de partie modifiés très vite ne s'écrasent plus.


### Ajouté — 2026-12-10 (soir) · Navigation, sons, banque étendue
- **Navigation** : barre en bas (Accueil, Rejoindre, Comment jouer, Réglages) hors partie ; **menu de partie** toujours visible dans une salle (Reprendre, Comment jouer, Réglages, Quitter avec confirmation). Le bouton retour d'Android ou du navigateur ouvre la confirmation au lieu de quitter.
- Écran **Comment jouer** et page **Réglages** (sons, vibrations, animations, installation).
- **Sons** synthétisés : révélation de carte, « à toi de jouer », points, joker, refus, tic-tac des 5 dernières secondes, temps écoulé, intro et fin de niveau, badges, victoire, arrivée d'un joueur, rire provisoire de la mascotte (touche-la sur l'accueil). **Vibration** quand c'est ton tour (Android).
- **Banque portée à 360 cartes** (6 parties sans répétition) et **mémoire des cartes vues** sur l'appareil.

### Modifié — 2026-12-10 (soir)
- Démo : les joueurs simulés prennent 5 à 9 secondes pour répondre (rythme réaliste).


### Ajouté — 2026-12-10 · Banque de cartes et PWA
- **Banque de cartes v1** : 180 cartes (par niveau : 21 questions, 9 défis, 6 surprises) et 6 mini-défis de départage, de quoi jouer **3 parties complètes sans répétition**. Fichiers JSON dans `supabase/seed/cards/`.
- `scripts/validate-cards.mjs` : contrôle automatique des quantités, identifiants, barème, effets et typographie française. Il est exécuté avant chaque build, donc une carte mal formée bloque le déploiement.
- `docs/CARTES.md` : version lisible de la banque pour la relecture (générée par `npm run cards:report`).
- `src/lib/deck.ts` : tirage d'une partie conforme aux règles (7 questions et 3 défis par niveau, 1 à 2 surprises à la place de questions, jamais en premier ni consécutives, pas de répétition quand on rejoue).
- La démo pioche dans la vraie banque ; option « partie courte » (3 cartes par niveau) ; effets simulés : chrono de 10 s pour la vérité éclair, joker cadeau.
- **PWA** : manifeste, icônes à l'effigie de la mascotte, service worker, bouton « Installer l'application » (Android) et consigne pour iPhone.

### Modifié — 2026-12-10
- Décisions D-P10 (réponses à distance : orale, écrite éphémère, chat) et D-P11 (PWA) documentées dans les règles, la sécurité et le temps réel.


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
