# Cahier des charges fonctionnel — INNOCENCE

> Statut : **formalisation des décisions validées** par le Product Owner (document de mission).
> Les points marqués `⚠ D-xx` ont tous été arbitrés le 2026-12-09 (voir [`DECISIONS.md`](DECISIONS.md) §2).

## 1. Vision

Une expérience sociale **amusante, spontanée, parfois provocante, jamais malveillante**, pour un groupe privé de 2 à 4 personnes. Ce n'est pas un questionnaire : c'est un jeu vivant animé par une mascotte maître du jeu.

- **Mobile d'abord**, parfaitement utilisable sur ordinateur.
- Fonctionne **à distance** (chacun chez soi) et **en présentiel** (même pièce). ⚠ D-P6 : un appareil par joueur dans les deux cas ?
- Qualité d'un **produit commercialisé**.

## 2. Public et cadre

- Groupes privés d'amis ou de couples, 2 à 4 joueurs.
- ⚠ D-P1 : les niveaux 4 et 5 abordent l'intimité, donc une confirmation d'âge 18+ est recommandée.

## 3. Fonctionnalités

### 3.1 Identité sans compte
- **F-01** Aucun compte obligatoire. Chaque joueur choisit un **pseudo** et un **avatar** (personnage illustré ou 3D, jamais un emoji).
- **F-02** Le joueur **choisit** : jouer en **invité** (session anonyme, reconnue par son navigateur) ou utiliser un **compte facultatif** (lien magique par email), qui permet de retrouver son profil et de reprendre sa place depuis un autre appareil. Un invité peut passer en compte sans perdre sa place. (D-T2)

### 3.2 Salles
- **F-03** Un joueur crée une salle privée et en devient l'**hôte**.
- **F-04** La salle a un **code** court et un **lien d'invitation**.
- **F-05** De 2 à 4 joueurs par salle. Une salle pleine refuse les nouveaux arrivants.
- **F-06** ⚠ D-P7 : peut-on rejoindre une partie déjà commencée ? Proposition : non.

### 3.3 Salle d'attente (lobby)
- **F-07** Chaque joueur voit les participants (pseudo, avatar, statut) et peut se déclarer **prêt**.
- **F-08** L'hôte peut démarrer la partie (quand tous sont prêts et qu'il y a au moins 2 joueurs), expulser un joueur, fermer la salle et modifier les paramètres.
- **F-09** Paramètres modifiables avant la partie : durée du chronomètre (30 s par défaut). ⚠ D-P8 : liste complète des paramètres.

### 3.4 Hôte et connexion
- **F-10** Si l'hôte quitte la salle, son rôle passe automatiquement au joueur connecté **présent depuis le plus longtemps**.
- **F-11** Une déconnexion ne fait rien perdre : statut « déconnecté », **délai de grâce de 2 minutes**, score, jokers et état conservés, retour possible à sa place.
- **F-12** Au-delà de 2 minutes : statut « absent ». Il peut toujours revenir (proposition). ⚠ D-G9 : l'hôte déconnecté est-il remplacé dès le passage en « absent » ?

### 3.5 Chat de salle
- **F-13** Chat commun : texte, GIF, images, pseudo et avatar de l'expéditeur, temps réel, notification des nouveaux messages.
- **F-14** Aucun message privé.
- **F-15** Messages temporaires, supprimés à la fermeture de la salle. ⚠ D-S1 : durée de conservation.
- **F-16** Validation des fichiers (type, taille) et protection contre les contenus malveillants. ⚠ D-T4 : fournisseur de GIF.

### 3.6 Jeu
Règles complètes dans [`GAME_RULES.md`](GAME_RULES.md). En résumé :
- **F-17** 5 niveaux × 10 tours = 50 tours.
- **F-18** Par niveau : 7 questions et 3 défis, avec 1 à 2 cartes surprises qui remplacent des tours sans en ajouter.
- **F-19** Trois formats de question : individuelle, collective, avec nomination.
- **F-20** Désignation aléatoire mais équilibrée.
- **F-21** Chronomètre de 30 s par défaut, personnalisable. À expiration : 0 point, passage automatique, joker non consommé.
- **F-22** 2 jokers par joueur, publics et synchronisés. Le droit de refus reste acquis quand les jokers sont épuisés.
- **F-23** Points : question +2, défi +3, carte surprise +2/+3, aucun point négatif.
- **F-24** Badges automatiques, avec rareté et bonus.
- **F-25** Tous les joueurs valident la fin d'un niveau pour débloquer le suivant.
- **F-26** En cas d'égalité finale : mini-défi de départage, puis classement partagé.

### 3.7 Fin de partie
- **F-27** Écran final amusant et valorisant : classement, scores, badges, récapitulatif, mise en scène du gagnant.
- **F-28** **Rejouer** avec les mêmes joueurs : nouvelles cartes, nouvel ordre, scores, jokers, niveaux et badges remis à zéro.

### 3.8 Paramètres personnels
- **F-29** Désactivation des animations et des sons (préférence locale de l'appareil).
- **F-30** Respect de `prefers-reduced-motion`.

## 4. Confidentialité (exigence fondamentale)

- Les **réponses des joueurs ne sont jamais enregistrées**. Le jeu enregistre uniquement *qu'*un joueur a participé, utilisé un joker, refusé ou laissé expirer le temps, jamais *ce qu'*il a répondu.
- Seules les données temporaires nécessaires sont conservées : salle, joueurs, pseudos, avatars, connexion, niveau, tour, jokers, scores, validations, chat temporaire.
- Purge à la fin de la partie ou après inactivité. Voir [`SECURITY.md`](SECURITY.md).

## 5. Exigences non fonctionnelles

| Exigence | Cible |
|---|---|
| Latence de synchronisation entre joueurs | < 500 ms en conditions normales |
| Premier affichage sur mobile 4G | < 2,5 s (LCP) |
| Compatibilité | iOS Safari 16+, Chrome Android récent, navigateurs desktop récents |
| Accessibilité | Contrastes AA, cibles tactiles ≥ 44 px, mouvement réduit |
| Intégrité | Aucun joueur ne peut modifier un score, un joker ou l'état de la partie autrement que par les actions prévues |
| Langue | Français (⚠ D-P9 : internationalisation future ?) |

## 6. Hors périmètre (V1)

- Historique des parties, statistiques persistantes (le compte facultatif ne sert qu'à l'identité).
- Messages privés.
- Parties publiques ou matchmaking.
- Plus de 4 joueurs.
