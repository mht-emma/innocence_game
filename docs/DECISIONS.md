# Registre des décisions — INNOCENCE

Ce registre trace toutes les décisions : validées, ouvertes, et contradictions relevées.

Statuts : 🟢 Validée · 🟡 Ouverte · 🔵 Décision technique du Lead Developer (signalée, révisable)

> **Arbitrage du 9 décembre 2026 (Product Owner) :** validation des recommandations sur D-P1, D-G1, D-G2, D-G5, D-G7, D-C1 et D-T1. D-T2 est **modifiée** : chaque joueur choisit de jouer anonymement ou avec un compte. D-A1 : Claude crée les assets ou propose une alternative réaliste. Pour toutes les autres décisions ouvertes, délégation au Lead Developer (« fais ce qui te semble bon ») : ses recommandations sont donc adoptées.

---

## 1. Décisions validées issues du document de mission

| ID | Décision |
|---|---|
| V-01 | 2 à 4 joueurs, pas de compte **obligatoire**, pseudo + avatar |
| V-02 | Salle privée avec code et lien ; hôte qui démarre, expulse, ferme et règle les paramètres |
| V-03 | Transfert d'hôte au joueur connecté présent depuis le plus longtemps |
| V-04 | Délai de grâce de 2 min à la déconnexion ; score, jokers et état conservés |
| V-05 | Chat commun (texte, GIF, images), pas de messages privés, messages temporaires |
| V-06 | 5 niveaux × 10 tours ; 7 questions + 3 défis ; 1–2 surprises qui remplacent des tours |
| V-07 | 3 formats de question ; désignation aléatoire équilibrée |
| V-08 | Chronomètre de 30 s par défaut, personnalisable ; expiration = 0 point, joker non consommé |
| V-09 | 2 jokers publics ; droit de refus permanent sans pénalité |
| V-10 | Barème : +2 question, +3 défi, +2/+3 surprise, 0 sinon ; aucun point négatif |
| V-11 | Égalité : mini-défi, puis classement partagé |
| V-12 | Badges uniques par joueur et par partie ; raretés +2/+3/+5/+8 ; ex æquo, tous reçoivent le badge |
| V-13 | Rejouer avec remise à zéro complète |
| V-14 | Les réponses ne sont jamais enregistrées ; données temporaires uniquement |
| V-15 | Direction artistique « Playful Premium + Editorial Moderne » |
| V-16 | Concept de la mascotte Innocence |
| V-17 | Icônes Lucide ou Phosphor ; avatars illustrés, pas d'emoji |
| V-18 | Outils : GitHub (`innocence_game`), Supabase, Vercel |

## 2. Décisions arbitrées le 9 décembre 2026

### 2.1 Produit
| ID | Statut | Décision retenue |
|---|---|---|
| D-P1 | 🟢 | Confirmation « J'ai 18 ans ou plus » obligatoire pour chaque joueur. L'hôte peut fixer le **niveau maximal** (3, 4 ou 5). Le droit de refus est rappelé avant les niveaux 4 et 5. |
| D-P6 | 🟢 | Un appareil par joueur, en présentiel comme à distance (V1). |
| D-P7 | 🟢 | Pas d'entrée en cours de partie ; seuls les joueurs inscrits peuvent revenir. |
| D-P8 | 🟢 | Paramètres de l'hôte : chronomètre (15/30/45/60/90 s ou désactivé), niveau maximal (3/4/5), cartes surprises oui/non. |
| D-P9 | 🟢 | Français en V1 ; textes centralisés pour une traduction future. |
| D-P10 | 🟢 (2026-12-10) | **Réponses à distance : A + B + C.** (A) réponse orale, en présentiel ou par un appel à côté (WhatsApp, etc.) ; (B) **réponse écrite éphémère** facultative : le joueur concerné tape sa réponse, elle s'affiche en direct sur la carte de tous les joueurs et disparaît au tour suivant, **sans jamais être enregistrée** (diffusion temps réel uniquement) ; (C) chat de salle (Phase 6). Pas d'appel vocal ou vidéo intégré en V1. |
| D-P12 | 🟢 (2026-12-10) | **Navigation** : barre en bas sur les écrans hors partie (Accueil, Rejoindre, Comment jouer, Réglages) ; dans une salle, pas de barre (pour éviter les sorties accidentelles) mais un **menu toujours visible** (Reprendre, Comment jouer, Réglages, Quitter avec confirmation). Le bouton retour d'Android ou du navigateur ouvre la confirmation au lieu de quitter. |
| D-P11 | 🟢 (2026-12-10) | **PWA** : application installable sur l'écran d'accueil (manifest, icônes, service worker). Pas de mode hors ligne pour le jeu, qui demande une connexion. |

### 2.2 Règles du jeu
| ID | Statut | Décision retenue |
|---|---|---|
| D-G1 | 🟢 | **Joker** : passe **n'importe quelle** carte et la **renvoie** à un autre joueur, qui peut gagner les points. **Refus** : gratuit, illimité, réservé aux cartes marquées personnelles ou intimes, sans renvoi. |
| D-G2 | 🟢 | Défi : le joueur déclare « Défi relevé », les autres confirment à la majorité ; sans réponse dans le délai de confirmation, le défi est accordé. |
| D-G3 | 🟢 | Question collective : +2 à chaque joueur qui valide. |
| D-G4 | 🟢 | Question avec nomination : +2 au joueur désigné uniquement. |
| D-G5 | 🟢 | Une carte surprise remplace une **question**. |
| D-G6 | 🟢 | Catalogue de cartes surprises de GAME_RULES §9 adopté (ajustable avec la banque de cartes). |
| D-G7 | 🟢 | « Roi/Reine du jeu » : badge **honorifique**, sans bonus, attribué après le classement. |
| D-G8 | 🟢 | Fin de niveau : seuls les joueurs connectés valident. |
| D-G9 | 🟢 | Hôte : transfert immédiat s'il quitte, après 2 min s'il est déconnecté. |
| D-G10 | 🟢 | Départage : carte de départage, puis vote des autres joueurs ; sinon rang partagé. |
| D-G11 | 🟢 | Chronomètre des défis = 2 × la durée de base. |
| D-G12 | 🟢 | Un joueur expulsé ne peut pas revenir dans la même salle. |
| D-G13 | 🟢 | Nomination forcée à 2 joueurs, conservée. |
| D-G15 | 🟢 (2026-12-10, Phase 5a) | **Défi collectif** : relevé tous ensemble, **sans vote** de confirmation ; chacun valide sa participation (+3). Le vote ne concerne que les défis individuels. |
| D-G16 | 🔵 (2026-12-10) | **Rythme** : 4,5 s d'intro avant la 1re carte d'un niveau, 1,5 s entre deux cartes ; vote de confirmation d'un défi : 12 s ; dépouillement anticipé dès que la majorité est acquise. Quitter en pleine partie ne libère pas la place : le joueur passe « déconnecté » puis « absent », ses tours sont clos sans pénalité. |
| D-G17 | 🔵 (2026-12-12, Phase 5b) | **Précisions des effets surprises** (GAME_RULES §9) : le partenaire d'un échange de rôle peut toujours passer (la question est libre) ; « double ou rien » rapporte ses points tout de suite et double la prochaine réussite ; « tous ensemble » n'attribue rien si un seul participant se défile. **Vote du Clown** avant le verdict (25 s) pour que son bonus compte dans le classement. **Bavard** reporté en Phase 6 (dépend du chat). À valider par le PO. |
| D-G14 | 🟢 | Critères de badges de GAME_RULES §12 adoptés (ajustables après les tests). |

### 2.3 Contenu
| ID | Statut | Décision retenue |
|---|---|---|
| D-C1 | 🟢 | Claude rédige la banque v1 (~180 cartes, 3 parties sans répétition) ; le PO relit et valide. |
| D-C2 | 🟢 | Charte : jamais humiliant, jamais d'atteinte à un tiers absent, pas de contenu sexuel explicite, toute carte personnelle ou intime refusable. |
| D-C3 | 🟢 | Cartes en JSON versionnés dans `supabase/seed/cards/`, importées par script. |
| D-C4 | 🟢 (2026-12-10) | **Contre la lassitude** : banque portée à **360 cartes** (6 parties sans répétition) et **mémoire des cartes déjà vues** sur chaque appareil (identifiants seulement) : le tirage pioche d'abord les cartes jamais vues, même dans une nouvelle salle. En Phase 5, chaque joueur transmet ses identifiants vus au démarrage, et le serveur privilégie les cartes jamais vues par le groupe. Idée pour plus tard : cartes personnalisées par l'hôte, valables le temps d'une partie. |

### 2.4 Technique
| ID | Statut | Décision retenue |
|---|---|---|
| D-T1 | 🟢 | **Vite + React + TypeScript** (SPA). |
| D-T2 | 🟢 **modifiée par le PO** | **Le joueur choisit** : (a) **jouer en invité** (session anonyme Supabase, aucune donnée personnelle) ou (b) **utiliser un compte** (lien magique par email, via Supabase Auth). Le compte permet de retrouver son pseudo et son avatar sur un autre appareil, et de reprendre sa place depuis un autre appareil. Un invité peut convertir sa session en compte sans perdre sa place (liaison d'identité Supabase). **Aucun historique de parties, aucune réponse** n'est attaché au compte : le principe de confidentialité est inchangé. |
| D-T3 | 🟢 (mis à jour 2026-12-10) | Migrations SQL versionnées dans `supabase/migrations/`. **Installation manuelle par le PO (option B)** : un fichier unique généré, `supabase/INSTALL.sql`, collé dans l'éditeur SQL de Supabase. Migrations ré-exécutables. Guide : `docs/INSTALL_SUPABASE.md`. |
| D-T4 | 🟡 | Fournisseur de GIF : à évaluer en Phase 6. |
| D-T5 | 🟢 | Domaine Vercel par défaut en V1. |
| D-T6 | 🔵 | **CSS natif + variables CSS** au lieu de Tailwind. Le design system est sur mesure et très expressif : des feuilles de style par composant, branchées sur des jetons, restent plus lisibles qu'une longue liste de classes utilitaires, sans dépendance de build. |
| D-T7 | 🔵 | **Animations CSS** (keyframes, transitions) au lieu de Motion en Phase 3. Motion pourra être ajouté pour les animations complexes (réordonnancement du classement) si le besoin apparaît. |
| D-T8 | 🔵 | Icônes via **react-icons**, qui contient les jeux **Lucide** (`react-icons/lu`) et **Phosphor** (`react-icons/pi`) : les deux bibliothèques autorisées dans un seul paquet. |
| D-T10 | 🔵 (2026-12-10) | **Synchronisation par rechargement de l'état** : chaque événement temps réel déclenche le rechargement du snapshot complet (avec numéro de version) plutôt que l'application de deltas. Plus simple et plus robuste pour 4 joueurs au maximum ; aucun état n'est déduit côté client. |
| D-T11 | 🔵 (2026-12-10) | **Aucun accès direct aux tables**, même en lecture : tout passe par les fonctions RPC (le document initial prévoyait des lectures filtrées par RLS ; c'est encore plus strict). |
| D-T9 | 🔵 | **Mini-routeur maison** (≈ 60 lignes) au lieu de React Router : moins de 10 routes, un seul écran à états pour la salle. Remplaçable sans impact si le besoin grandit. |

### 2.5 Confidentialité
| ID | Statut | Décision retenue |
|---|---|---|
| D-S1 | 🟢 | Salle fermée : purge immédiate. Salle inactive : purge après 2 h. Partie terminée sans rejouer : purge après 1 h. Images du chat supprimées avec la salle. Compte (option b) : email et identité uniquement, supprimables à la demande. |

### 2.6 Direction artistique
| ID | Statut | Décision retenue |
|---|---|---|
| D-A1 | 🟢 | **Alternative réaliste retenue** : Claude ne peut pas produire de rendus 3D (pas de moteur 3D ni de génération d'images dans son environnement). La mascotte et les avatars sont donc créés en **illustration vectorielle « volumétrique »** (SVG codé à la main : dégradés de volume, lumière de contour, ombres portées, textures de fourrure). Avantages : poids minime, net à toutes les tailles, expressions et animations pilotées par le code. La mascotte vectorielle peut servir plus tard de **planche de référence** pour une commande 3D, sans changement de code (même composant, même liste d'expressions). |
| D-A2 | 🟢 | Palette : voir DESIGN_SYSTEM §2. |
| D-A3 | 🟢 | Typographies : **Gelasio** (titres, serif éditoriale) + **DM Sans** (interface), auto-hébergées, licence OFL. |
| D-A4 | 🟢 | 12 avatars : créatures originales du même univers que la mascotte (pas d'humains, ce qui évite les stéréotypes et donne une identité de marque cohérente). |
| D-A5 | 🟢 partiel (2026-12-10) | **Sons avancés en Phase 3** : sons d'interface synthétisés (Web Audio, aucun fichier) pour la révélation, ton tour, les points, le joker, le refus, le tic-tac, le temps écoulé, le niveau, le badge, la victoire, l'arrivée d'un joueur ; vibration à ton tour (Android). Rire « Héhéhé… » **provisoire synthétique**, à remplacer par une vraie voix (source à confirmer). |

---

## 3. Historique des arbitrages

| Date | ID | Décision prise | Par |
|---|---|---|---|
| 2026-12-09 | D-P1, D-G1, D-G2, D-G5, D-G7, D-C1, D-T1 | Recommandations validées | Product Owner |
| 2026-12-09 | D-T2 | Modifiée : choix invité / compte | Product Owner |
| 2026-12-09 | D-A1 | Assets créés par Claude, alternative vectorielle | Product Owner → Lead Developer |
| 2026-12-09 | Toutes les autres décisions 🟡 | Délégation au Lead Developer | Product Owner |
| 2026-12-09 | D-T6 à D-T9 | Choix techniques signalés | Lead Developer |
| 2026-12-10 | D-P10, D-P11 | Réponses à distance A + B + C ; PWA | Product Owner |
| 2026-12-10 | Ordre | Banque de cartes avant la Phase 4 | Product Owner |
| 2026-12-10 | Phase 4 | Option B : installation manuelle de Supabase par le PO | Product Owner |
| 2026-12-10 | Phase 4 | **Validée** par le PO après test réel à plusieurs appareils (présence, déconnexion, transfert d'hôte) | Product Owner |
| 2026-12-10 | Phase 5 | Découpage 5a (partie jouable) / 5b (surprises, réponse écrite, badges, départage, rejouer) | Product Owner |
| 2026-12-12 | Phase 5b | Lancée (« go ») ; précisions D-G17 à valider | Product Owner → Lead Developer |
| 2026-12-10 | D-P12, D-C4, D-A5 | Navigation, banque 360 + mémoire des cartes vues, sons avancés | Product Owner → Lead Developer |
