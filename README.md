# INNOCENCE

Jeu social multijoueur privé, pour 2 à 4 joueurs, sur téléphone et ordinateur, à distance ou en présentiel.
Une mascotte malicieuse, maître du jeu, guide les joueurs à travers 5 niveaux d'audace croissante : questions, défis, cartes surprises, jokers, points et badges.

> « Je ne suis pas là pour vous juger… juste pour découvrir vos secrets. » — *Innocence*

---

## État du projet

| Élément | État |
|---|---|
| Phase en cours | **Phase 1 — Documentation et architecture** (en attente de validation par le Product Owner) |
| Code applicatif | Aucun pour l'instant (volontaire : développement bloqué jusqu'à validation) |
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

## Stack envisagée (proposition, à valider)

- **Frontend** : React + TypeScript + Vite, Tailwind CSS, Motion (animations), Lucide / Phosphor (icônes)
- **Backend** : Supabase — PostgreSQL, fonctions RPC sécurisées, Row Level Security, Realtime, Storage, Auth anonyme
- **Hébergement** : Vercel (déploiement continu depuis GitHub)

Détails et justification : [`docs/TECHNICAL_ARCHITECTURE.md`](docs/TECHNICAL_ARCHITECTURE.md).

## Installation

Les instructions d'installation locale seront ajoutées en Phase 3, quand le projet frontend sera initialisé.

## Règles de sécurité du dépôt

- Aucune clé secrète dans le dépôt. Les variables d'environnement sont configurées dans Vercel et dans un fichier `.env.local` ignoré par Git.
- La clé `service_role` de Supabase ne doit **jamais** être utilisée côté navigateur ni être commitée.

## Équipe

- **Product Owner** : créateur du projet — décisions produit et validations
- **Architecte / copilote** : ChatGPT — spécifications et architecture
- **Lead Developer** : Claude — conception, développement, tests, documentation
