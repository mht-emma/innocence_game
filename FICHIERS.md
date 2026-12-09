# FICHIERS — Organisation du dépôt

> Mis à jour à chaque ajout ou déplacement de fichier important.
> Dernière mise à jour : 2026-12-09

## 1. Arborescence actuelle

```
innocence_game/
├── README.md                     Présentation, état, liens vers la documentation
├── PLAN.md                       Feuille de route et statuts (source de vérité)
├── FICHIERS.md                   Ce fichier
├── CHANGELOG.md                  Historique des changements
├── .gitignore                    Exclusions Git (secrets, builds, dépendances)
├── .env.example                  Noms des variables d'environnement (sans valeur)
└── docs/
    ├── AUDIT_PHASE0.md           Rapport d'audit de l'infrastructure
    ├── DECISIONS.md              Décisions validées / ouvertes / contradictions
    ├── PRODUCT_SPEC.md           Cahier des charges fonctionnel
    ├── GAME_RULES.md             Règles détaillées du jeu
    ├── TECHNICAL_ARCHITECTURE.md Stack, responsabilités, environnements
    ├── DATABASE_SCHEMA.md        Tables, RPC, tâches planifiées
    ├── REALTIME_SYSTEM.md        Synchronisation, présence, reconnexion
    ├── DESIGN_SYSTEM.md          Direction artistique, mascotte, composants
    ├── SCREENS_AND_FLOWS.md      Écrans et parcours
    ├── SECURITY.md               Sécurité, RLS, confidentialité, conservation
    └── TEST_PLAN.md              Stratégie et scénarios de test
```

## 2. Arborescence cible (à partir de la Phase 3)

```
innocence_game/
├── src/                          Application frontend (React + TypeScript)
│   ├── app/                      Routes, layout, providers
│   ├── features/                 Une fonctionnalité par dossier
│   │   ├── lobby/
│   │   ├── game/
│   │   ├── chat/
│   │   └── results/
│   ├── components/ui/            Composants du design system
│   ├── lib/
│   │   ├── supabase/             Client, types générés, appels RPC typés  ← SERVICES
│   │   └── realtime/             Abonnements, presence, reconnexion       ← SERVICES
│   ├── assets/                   Mascotte, avatars, sons, polices
│   └── styles/                   Jetons et thème
├── supabase/
│   ├── migrations/               Migrations SQL horodatées                ← MIGRATIONS
│   ├── seed/                     Banque de cartes (JSON) et scripts d'import
│   ├── functions/                Fonctions Edge (proxy GIF)
│   └── tests/                    Tests pgTAP                              ← TESTS SQL
├── tests/
│   ├── unit/                     Vitest
│   └── e2e/                      Playwright multijoueur                   ← TESTS E2E
├── public/                       Fichiers statiques (favicon, manifest)
└── docs/                         Spécifications                           ← SPÉCIFICATIONS
```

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
| Dossiers | kebab-case | `level-transition/` |
| Tables et colonnes SQL | snake_case, tables au pluriel | `turn_results.acted_at` |
| Fonctions SQL | snake_case, verbe d'abord | `submit_action` |
| Migrations | `AAAAMMJJHHMMSS_description.sql` | `20261215120000_create_rooms.sql` |
| Identifiants de cartes | `L{niveau}-{Q|D|S}-{nnn}` | `L3-Q-017` |
| Tests | `*.test.ts`, `*.spec.ts` (E2E), `*.test.sql` | |
| Branches Git | `phase-N/sujet` | `phase-4/rls-policies` |
| Commits | Conventional Commits, en français | `feat(lobby): transfert d'hôte` |

## 5. Langue
- Documentation, commits, textes de l'interface : **français**.
- Code (variables, fonctions, tables) : **anglais**.
