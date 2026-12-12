# INNOCENCE

Jeu social multijoueur privé, pour 2 à 4 joueurs, sur téléphone et ordinateur, à distance ou en présentiel.
Une mascotte malicieuse, maître du jeu, guide les joueurs à travers 5 niveaux d'audace croissante : questions, défis, cartes surprises, jokers, points et badges.

> « Je ne suis pas là pour vous juger… juste pour découvrir vos secrets. » — *Innocence*

---

## État du projet

| Élément | État |
|---|---|
| Phases livrées | 0–1 (audit, documentation, arbitrages) · 2 (design system, mascotte, avatars) · 3 (frontend en mode démo, PWA, navigation, sons) · banque de 366 cartes |
| À valider par le PO | Banque de cartes (`docs/CARTES.md`) |
| Phase 4 | ✅ Multijoueur réel (salle d'attente), validé en conditions réelles |
| Phase 5 | Partie en ligne complète (5a + 5b) : **recoller `supabase/INSTALL.sql`** ([guide](docs/INSTALL_SUPABASE.md)) |
| Prochaine phase | 6 : chat, affichage ordinateur, voix de la mascotte |
| Dépôt GitHub `innocence_game` | Créé, vide avant ce premier commit |
| Supabase « Jeu de l'innocence » | Créé, vide (aucune migration, aucune table) |
| Vercel | Créé, aucun déploiement |

Le suivi détaillé se trouve dans [`PLAN.md`](PLAN.md). Les décisions en attente sont dans [`docs/DECISIONS.md`](docs/DECISIONS.md).

## Documentation

| Document | Contenu |
|---|---|
| [`PLAN.md`](PLAN.md) | Feuille de route, phases, tâches, statuts — **source de vérité** |
| [`FICHIERS.md`](FICHIERS.md) | Organisation des dossiers et rôle de chaque fichier |
| [`CHANGELOG.md`](CHANGELOG.md) | Historique des changements |
| [`docs/AUDIT_PHASE0.md`](docs/AUDIT_PHASE0.md) | Rapport d'audit initial de l'infrastructure |
| [`docs/DECISIONS.md`](docs/DECISIONS.md) | Décisions validées, décisions ouvertes, contradictions relevées |
| [`docs/PRODUCT_SPEC.md`](docs/PRODUCT_SPEC.md) | Cahier des charges fonctionnel |
| [`docs/GAME_RULES.md`](docs/GAME_RULES.md) | Règles détaillées du jeu |
| [`docs/TECHNICAL_ARCHITECTURE.md`](docs/TECHNICAL_ARCHITECTURE.md) | Stack et architecture technique proposées |
| [`docs/DATABASE_SCHEMA.md`](docs/DATABASE_SCHEMA.md) | Schéma de base de données proposé |
| [`docs/REALTIME_SYSTEM.md`](docs/REALTIME_SYSTEM.md) | Synchronisation multijoueur, présence, reconnexion |
| [`docs/DESIGN_SYSTEM.md`](docs/DESIGN_SYSTEM.md) | Direction artistique, mascotte, composants |
| [`docs/SCREENS_AND_FLOWS.md`](docs/SCREENS_AND_FLOWS.md) | Écrans et parcours utilisateurs |
| [`docs/SECURITY.md`](docs/SECURITY.md) | Sécurité, confidentialité, conservation des données |
| [`docs/TEST_PLAN.md`](docs/TEST_PLAN.md) | Stratégie et scénarios de test |
| [`docs/CARTES.md`](docs/CARTES.md) | Banque de cartes, version lisible pour la relecture |
| [`docs/INSTALL_SUPABASE.md`](docs/INSTALL_SUPABASE.md) | Installer le multijoueur : Supabase et Vercel, pas à pas |

## Stack

- **Frontend** : React + TypeScript + Vite, CSS natif avec jetons, animations CSS, icônes Lucide / Phosphor (via react-icons)
- **Backend** : Supabase — PostgreSQL, fonctions RPC sécurisées, Row Level Security, Realtime, Storage, Auth anonyme
- **Hébergement** : Vercel (déploiement continu depuis GitHub)

Détails et justification : [`docs/TECHNICAL_ARCHITECTURE.md`](docs/TECHNICAL_ARCHITECTURE.md).

## Installation et lancement

Prérequis : Node.js 20.19 ou plus récent.

```bash
npm install
npm run dev        # http://localhost:5173
npm run build      # build de production dans dist/
npm run typecheck  # vérification TypeScript
npm run cards:check   # vérifie la banque de cartes
npm run cards:report  # régénère docs/CARTES.md après modification des cartes
npm run db:build      # régénère la migration des cartes et supabase/INSTALL.sql
```

### Modifier une carte

Les cartes sont dans `supabase/seed/cards/level-N.json`. Après modification : `npm run cards:check`, `npm run cards:report`, puis `npm run db:build` et recoller `supabase/INSTALL.sql` dans Supabase. Le build refuse une banque invalide.

### Ce que l'on voit aujourd'hui (mode démo)

L'application tourne **sans serveur** : la salle se remplit de trois joueurs simulés et une partie se joue en local avec les règles validées, en piochant dans la vraie banque de cartes (partie courte de 3 cartes par niveau par défaut, partie complète dans les paramètres). Rien n'est envoyé nulle part. Le multijoueur réel arrive en Phase 4.

| Route | Écran |
|---|---|
| `/` | Accueil |
| `/rejoindre` | Saisie d'un code de salle |
| `/profil` | Âge, invité ou compte, pseudo, avatar |
| `/salle/CODE` | Salle réelle (si Supabase est configuré), sinon démo |
| `/demo` | Démo locale avec joueurs simulés |
| `/regles` | Comment jouer |
| `/reglages` | Réglages (sons, vibrations, animations, installation) |
| `/design` | Référence du design system (couleurs, typo, mascotte, avatars, composants) |

### Déploiement Vercel

1. Importer le dépôt `innocence_game` dans Vercel (préréglage **Vite** détecté ; `vercel.json` fournit build, réécriture SPA et en-têtes).
2. Variables d'environnement (utiles à partir de la Phase 4) : `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`.

Chaque push sur `main` redéploie automatiquement. Le jeu est installable sur l'écran d'accueil (PWA) depuis les préférences, ou via le lien de la page d'accueil.

## Règles de sécurité du dépôt

- Aucune clé secrète dans le dépôt. Les variables d'environnement sont configurées dans Vercel et dans un fichier `.env.local` ignoré par Git.
- La clé `service_role` de Supabase ne doit **jamais** être utilisée côté navigateur ni être commitée.

## Équipe

- **Product Owner** : créateur du projet — décisions produit et validations
- **Architecte / copilote** : ChatGPT — spécifications et architecture
- **Lead Developer** : Claude — conception, développement, tests, documentation
