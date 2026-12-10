# Écrans et parcours — INNOCENCE

> Statut : **inventaire fonctionnel**. Les maquettes seront produites en Phase 2.

## 1. Plan des routes

| Route | Écran |
|---|---|
| `/` | Accueil |
| `/r/:code` | Lien d'invitation : rejoindre directement la salle |
| `/room/:code` | Salle d'attente, puis partie, puis écran final (un seul écran à états, piloté par `rooms.status`) |
| `/regles` | Comment jouer |
| `/reglages` | Réglages (sons, vibrations, animations, installation) |
| `/design` | Référence du design system |
| `*` | Page 404 avec la mascotte |

**Navigation (D-P12)** : barre en bas sur `/`, `/rejoindre`, `/regles`, `/reglages`. Dans une salle : bouton menu en haut (Reprendre, Comment jouer, Réglages, Quitter avec confirmation) ; le bouton retour ouvre la confirmation.

💡 Un seul écran `/room/:code` qui change d'état évite les navigations, et donc les pertes d'abonnement, entre lobby et partie.

## 2. Inventaire des écrans

| # | Écran | Contenu principal |
|---|---|---|
| E1 | Accueil | Mascotte (M9), phrase signature, « Créer une salle », « Rejoindre avec un code » |
| E2 | Confirmation d'âge (D-P1) | « J'ai 18 ans ou plus », rappel du droit de refus |
| E3 | Profil | Pseudo + choix de l'avatar (carrousel) |
| E4 | Rejoindre | Saisie du code (6 caractères, auto-majuscules) |
| E5 | Salle d'attente | Code + bouton de partage du lien, joueurs (avatar, pseudo, prêt, statut), bouton « Prêt », paramètres (hôte), « Démarrer » (hôte), menu hôte (expulser, fermer), chat |
| E6 | Paramètres de partie (hôte) | Chronomètre, niveau maximal, surprises (D-P8) |
| E7 | Intro de niveau | Nom et couleur du niveau, réplique de la mascotte |
| E8 | Tour de jeu | En-tête (niveau, tour x/10, scores compacts), carte, chronomètre, joueur désigné, actions (Valider / Joker / Refuser), jokers de chacun, accès au chat |
| E9 | Confirmation de défi | Vote des autres joueurs (D-G2) |
| E10 | Carte surprise | Révélation spéciale (M6), effet expliqué |
| E11 | Badge débloqué | Toast ou plein écran selon la rareté |
| E12 | Fin de niveau | Récapitulatif, points du niveau, badges, bouton « Je suis prêt pour la suite » (statut de chacun) |
| E13 | Départage | Carte de départage, vote |
| E14 | Écran final | Podium, gagnant mis en scène (M5), scores, badges, récap (cartes jouées, jokers, moments forts), « Rejouer » (hôte), « Quitter » |
| E15 | Chat | Tiroir (mobile) / panneau latéral (desktop) : messages, GIF, image, notifications |
| E16 | Préférences | Sons, animations |
| E17 | États d'erreur | Salle introuvable, salle pleine, partie commencée, expulsé, salle fermée, connexion perdue (bandeau « Reconnexion… ») |

## 3. Parcours principaux

### P1 — Créer une partie
E1 → E2 → E3 → **E5** (hôte) → partage du lien → attend que tous soient prêts → E6 (facultatif) → « Démarrer » → E7.

### P2 — Rejoindre par lien
Lien `/r/CODE` → E2 → E3 → E5. Si le navigateur est déjà membre de la salle : reprise directe, sans repasser par E3.

### P3 — Un tour individuel
E8 : la mascotte désigne Léa (M3) → la carte se retourne → chronomètre →
- Léa clique **Valider** → +2, animation → tour suivant
- Léa clique **Joker** → jeton consommé (visible par tous) → 0 → tour suivant
- Léa clique **Refuser** → 0, aucune pénalité, message bienveillant de la mascotte (M7)
- Le temps s'écoule → 0, joker conservé

### P4 — Un défi
E8 → le joueur réalise le défi (oral, geste, chat) → « Défi relevé » → E9 (votes) → +3 ou 0.

### P5 — Fin de niveau
Tour 10 résolu → E12 → chaque joueur connecté valide → E7 du niveau suivant.

### P6 — Déconnexion et retour
Perte de réseau → bandeau « Reconnexion… » chez le joueur ; chez les autres, l'avatar passe en « déconnecté ». Retour < 2 min → reprise à l'écran courant. Retour > 2 min → statut « absent » entre-temps, puis reprise.

### P7 — Départ de l'hôte
L'hôte quitte → la couronne passe au joueur suivant → message de la mascotte dans le chat → le nouvel hôte voit apparaître les contrôles d'hôte.

### P8 — Rejouer
E14 → l'hôte clique « Rejouer » → tous reviennent à E5 (scores à 0, jokers à 2), puis nouveau démarrage.

## 4. Adaptation mobile / desktop

| Élément | Mobile (≤ 768 px) | Desktop |
|---|---|---|
| Carte | Plein écran, actions en bas (zone du pouce) | Centrée, scores à gauche |
| Chat | Tiroir avec pastille | Colonne à droite, toujours visible |
| Scores | Bandeau compact en haut | Panneau latéral détaillé |
| Mascotte | Détourée, réduite | Plus présente, en version complète aux moments clés |
