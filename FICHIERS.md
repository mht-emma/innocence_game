# FICHIERS — Organisation du dépôt

> Mis à jour à chaque ajout ou déplacement de fichier important.
> Dernière mise à jour : 2026-12-10 (soir)

## 1. Arborescence actuelle

```
innocence_game/
├── README.md                     Présentation, état, installation
├── PLAN.md                       Feuille de route et statuts (source de vérité)
├── FICHIERS.md                   Ce fichier
├── CHANGELOG.md                  Historique des changements
├── package.json                  Dépendances et scripts (dev, build, preview, typecheck)
├── vite.config.ts                Configuration Vite
├── tsconfig.json                 Configuration TypeScript (strict)
├── vercel.json                   Déploiement : réécriture SPA, en-têtes de sécurité, cache des polices
├── index.html                    Page d'entrée (préchargement des polices)
├── .gitignore / .env.example     Exclusions Git / noms des variables d'environnement
├── scripts/
│   ├── validate-cards.mjs        Vérifie la banque de cartes (exécuté avant chaque build)
│   ├── cards-report.mjs          Génère docs/CARTES.md pour la relecture
│   └── build-sql.mjs             Génère la migration des cartes et supabase/INSTALL.sql
├── supabase/
│   ├── INSTALL.sql               ⭐ Installation complète de la base (à coller dans Supabase), généré
│   ├── migrations/               Migrations SQL : 1 salles/joueurs/sécurité, 2 maintenance, 3 cartes (générée), 4 moteur de jeu, 5 surprises/badges/fin
│   ├── seed/cards/               Banque de cartes (source de vérité) : level-1…5.json, tiebreak.json
│   └── tests/                    Tests SQL locaux : imitation de Supabase, suite de tests, concurrence, run.sh
├── public/
│   ├── favicon.svg               Médaillon (spirale + étincelle)
│   ├── manifest.webmanifest      Manifeste PWA
│   ├── sw.js                     Service worker (réseau d'abord, jamais de cache Supabase)
│   ├── icons/                    Icônes PWA (192, 512, maskable, Apple)
│   └── fonts/                    Gelasio et DM Sans (WOFF, sous-ensemble latin) + licences OFL
├── src/
│   ├── main.tsx                  Point d'entrée React, import des styles globaux
│   ├── vite-env.d.ts             Types des variables d'environnement
│   ├── app/App.tsx               Table des routes, page 404
│   ├── styles/
│   │   ├── tokens.css            Jetons du design system (couleurs, typo, espacements, ombres, mouvement)
│   │   └── base.css              Reset, coque « table de nuit » + lueur du niveau, mise en page des écrans
│   ├── lib/
│   │   ├── supabase/             client.ts (mode réel ou démo), api.ts (appels RPC, erreurs en français, invité/compte)
│   │   ├── realtime/             useLiveRoom.ts (snapshot, canal privé, présence, signal de vie)
│   │   ├── router.tsx            Mini-routeur (navigate, useLocation, matchPath, Link)
│   │   ├── storage.ts            Préférences, profil local, cartes déjà vues (localStorage protégé)
│   │   ├── levels.ts             Les 5 niveaux : nom, couleur, réplique d'intro
│   │   ├── badges.ts             Noms et descriptions des badges (critères calculés par le serveur)
│   │   ├── deck.ts               Banque de cartes + tirage d'une partie (règles §2)
│   │   ├── install.ts            Installation PWA (invite Android, consigne iPhone)
│   │   ├── sound.ts              Sons synthétisés (Web Audio) + vibrations
│   │   └── color.ts              Utilitaires de couleur pour l'ombrage des illustrations
│   ├── components/
│   │   ├── mascot/               Mascotte Innocence (SVG, 7 expressions) + animations CSS
│   │   ├── avatars/              Catalogue des 12 avatars + composant de rendu
│   │   └── ui/                   Button, champs, Segmented, Toggle, Sheet, GameCard, TimerRing, Nav (barre du bas, menu de partie),
│   │                             JokerTokens, PlayerChip, MascotSays + ui.css
│   └── features/
│       ├── home/                 E1 Accueil
│       ├── profile/              E2–E4 Profil (18+, invité/compte, pseudo, avatar), Rejoindre
│       ├── lobby/                Salle : LobbyView (commun), RoomScreen (mode réel + démo), écrans d'état
│       ├── game/                 LiveGame (partie en ligne) ; GameView + demoEngine (démo locale)
│       ├── results/              E14 Écran final (podium, scores, badges, rejouer)
│       ├── rules/                Comment jouer (écran /regles + contenu réutilisé dans le menu)
│       ├── settings/             Réglages (écran /reglages + panneau réutilisé dans le menu)
│       ├── design/               Référence vivante du design system (route /design)
│       └── screens.css           Styles des écrans
└── docs/                         Spécifications (voir README) ; CARTES.md = relecture des cartes (généré)
```

## 2. Dossiers à venir

| Dossier | Phase | Contenu |
|---|---|---|
| `src/features/chat/` | 6 | Chat de salle |
| `supabase/functions/` | 6 | Fonction Edge proxy GIF |
| `tests/unit/`, `tests/e2e/` | 4–7 | Vitest, Playwright multijoueur ← **TESTS** |

## 3. Où trouver quoi

| Je cherche… | Emplacement |
|---|---|
| Les spécifications | `docs/` |
| L'avancement | `PLAN.md` |
| Les décisions en attente | `docs/DECISIONS.md` |
| Les composants d'interface | `src/components/ui/` (génériques), `src/features/*/components/` (spécifiques) |
| Les appels au backend | `src/lib/supabase/` |
| La logique temps réel client | `src/lib/realtime/` |
| Les règles du jeu exécutées | `supabase/migrations/` (fonctions RPC SQL) |
| Les cartes du jeu | `supabase/seed/cards/` |
| Les tests | `supabase/tests/`, `tests/unit/`, `tests/e2e/` |

## 4. Conventions de nommage

| Élément | Convention | Exemple |
|---|---|---|
| Composants React | PascalCase, un composant par fichier | `GameCard.tsx` |
| Hooks | camelCase préfixé `use` | `useRoomSnapshot.ts` |
| Utilitaires | camelCase | `formatTimer.ts` |
| Dossiers | kebab-case ou mot simple | `lobby/`, `level-transition/` |
| Styles | Un fichier CSS par domaine, classes BEM légères | `.game-card__text`, `.is-on` |
| Tables et colonnes SQL | snake_case, tables au pluriel | `turn_results.acted_at` |
| Fonctions SQL | snake_case, verbe d'abord | `submit_action` |
| Migrations | `AAAAMMJJHHMMSS_description.sql` | `20261215120000_create_rooms.sql` |
| Identifiants de cartes | `L{niveau}-{Q|D|S}-{nnn}`, départage `TB-{nnn}` | `L3-Q-017`, `TB-002` |
| Tests | `*.test.ts`, `*.spec.ts` (E2E), `*.test.sql` | |
| Branches Git | `phase-N/sujet` | `phase-4/rls-policies` |
| Commits | Conventional Commits, en français | `feat(lobby): transfert d'hôte` |

## 5. Langue
- Documentation, commits, textes de l'interface : **français**.
- Code (variables, fonctions, tables) : **anglais**.
