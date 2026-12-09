# Architecture technique — INNOCENCE

> Statut : **proposition à valider** (décisions D-T1, D-T2, D-T3).

## 1. Principes directeurs

1. **Serveur autoritaire.** Le navigateur ne fait qu'*afficher* l'état et *demander* des actions. Toute règle du jeu (points, jokers, tours, désignation, chronomètre) est appliquée dans PostgreSQL, par des fonctions RPC. Un joueur qui modifie le code de son navigateur ne peut pas tricher.
2. **Aucune écriture directe** du client sur les tables de jeu. Les clients lisent (via RLS) et appellent des fonctions.
3. **Zéro réponse stockée.** Le modèle de données n'a aucun champ pouvant contenir une réponse.
4. **Éphémère par conception.** Tout est rattaché à une salle et disparaît avec elle.
5. **Simplicité raisonnable.** Un seul backend (Supabase), un seul frontend, aucun serveur à maintenir.

## 2. Stack proposée

| Couche | Choix | Pourquoi |
|---|---|---|
| Langage | **TypeScript** (strict) | Fiabilité, types partagés avec le schéma de la base |
| Framework UI | **React 19** | Écosystème, animations, compétences disponibles |
| Bundler | **Vite** | Application temps réel 100 % côté client, sans besoin de SEO ni de rendu serveur ; démarrage et builds rapides ; déploiement statique trivial sur Vercel |
| Routing | **React Router** | Quelques routes : accueil, salle, partie, fin |
| Styles | **Tailwind CSS** + variables CSS (jetons du design system) | Rapidité, cohérence, thème centralisé |
| Animations | **Motion** (ex-Framer Motion) | Transitions de cartes, micro-interactions, prise en charge de `prefers-reduced-motion` |
| Icônes | **Lucide** (ou Phosphor) | Exigence de la direction artistique |
| État serveur | **TanStack Query** + abonnements Realtime | Cache, resynchronisation, reconnexion |
| État local | Zustand (léger) | Préférences (sons, animations), état d'interface |
| Validation | **Zod** | Validation des entrées et des messages reçus |
| Backend | **Supabase** : PostgreSQL, RPC `plpgsql`, RLS, Realtime, Storage, Auth anonyme, `pg_cron` | Déjà provisionné ; couvre tous les besoins |
| Tests | Vitest (unitaires), pgTAP (SQL), Playwright (E2E multi-navigateurs) | Voir TEST_PLAN |
| Qualité | ESLint, Prettier, typecheck en CI (GitHub Actions) | |
| Hébergement | **Vercel** (site statique + aperçus par branche) | Déjà provisionné |

### Pourquoi pas Next.js ?
Next.js apporte le rendu serveur, les Server Actions et les API Routes. Ici :
- pas de SEO (salles privées) ;
- la logique serveur vit dans PostgreSQL, au plus près des données, de façon transactionnelle ;
- un serveur Node supplémentaire ajouterait une seconde source de vérité et de la complexité.

Next.js resterait viable, mais Vite est **plus simple pour le même résultat**. Le choix final appartient au Product Owner (D-T1).

## 3. Vue d'ensemble

```
┌───────────────────────────┐        HTTPS (RPC)        ┌──────────────────────────────────┐
│  Navigateur (React SPA)   │ ────────────────────────▶ │  Supabase                         │
│  - affiche l'état         │                           │  ┌────────────────────────────┐  │
│  - envoie des intentions  │ ◀──── WebSocket ───────── │  │ PostgreSQL                  │  │
│  - Presence (connecté)    │   Realtime (changements,  │  │  - tables de jeu (RLS)      │  │
└───────────────────────────┘   broadcast, presence)    │  │  - fonctions RPC (règles)   │  │
            ▲                                           │  │  - pg_cron (timeouts/purge) │  │
            │ fichiers statiques                        │  └────────────────────────────┘  │
┌───────────┴───────────┐                               │  Auth anonyme · Storage (chat)    │
│  Vercel (CDN)         │                               └──────────────────────────────────┘
└───────────────────────┘
```

## 4. Identité sans compte (D-T2)

- Au premier lancement, le client appelle `supabase.auth.signInAnonymously()`.
- Le joueur obtient un `auth.uid()` stable, conservé dans le stockage local du navigateur.
- Ce `uid` relie le navigateur à sa ligne `players` et permet la **reconnexion** (fermeture d'onglet, perte de réseau).
- Aucun email, aucun mot de passe, aucun profil persistant. Les utilisateurs anonymes inactifs sont purgés périodiquement.
- Limite connue : changer de navigateur ou vider son stockage = nouvelle identité. Le joueur peut alors rejoindre une **nouvelle** partie, mais pas reprendre sa place. 💡 Évolution possible : un « code de reprise » affiché au joueur.

## 5. Responsabilités

| Responsabilité | Où | Détail |
|---|---|---|
| Créer / rejoindre une salle | RPC `create_room`, `join_room` | Génère le code, vérifie la capacité et le statut |
| Paramètres, prêt, expulsion, fermeture | RPC | Vérifie que l'appelant est l'hôte quand c'est requis |
| Démarrer la partie | RPC `start_game` | Tire les 50 cartes (composition des niveaux), initialise jokers et scores |
| Avancer un tour | RPC `submit_action` + logique interne `advance_turn` | Transactionnel, verrouillage de la ligne `rooms` (`SELECT … FOR UPDATE`) |
| Expiration du chronomètre | RPC idempotente `resolve_timeout`, appelable par n'importe quel client à l'échéance, + filet de sécurité `pg_cron` | Le serveur vérifie `now() >= ends_at` |
| Désignation équilibrée | Fonction SQL interne | Voir GAME_RULES §6 |
| Points et badges | Fonctions SQL internes | Jamais calculés côté client |
| Présence et déconnexion | Realtime Presence (instantané) + RPC `heartbeat` (vérité serveur) | Voir REALTIME_SYSTEM |
| Transfert d'hôte | Fonction interne déclenchée au départ ou au passage en « absent » | |
| Chat | RPC `send_message` ; images via Storage avec URL d'upload signée | Validation de type et de taille |
| Purge | `pg_cron` | Voir SECURITY §5 |

## 6. Concurrence et cohérence

- Chaque action de jeu passe par **une transaction** qui verrouille la salle (`FOR UPDATE`). Deux actions simultanées sont donc sérialisées.
- Chaque action porte l'identifiant du **tour** visé (`turn_id`). Une action sur un tour déjà résolu est rejetée (idempotence, protection contre les doubles clics et les messages en retard).
- Le serveur est la seule horloge de référence : les clients affichent `ends_at - now_serveur`, avec un décalage d'horloge mesuré à la connexion.
- Après une reconnexion, le client **recharge l'état complet** (snapshot) puis reprend les abonnements. Il ne rejoue jamais d'événements locaux.

## 7. Structure de code cible (Phase 3)

```
src/
  app/            # routes, layout, providers
  features/
    lobby/        # salle d'attente
    game/         # plateau, cartes, chrono, actions
    chat/
    results/      # écran final
  components/ui/  # design system (Button, Card, Avatar, Badge…)
  lib/
    supabase/     # client, types générés, appels RPC typés
    realtime/     # abonnements, presence, reconnexion
  assets/         # mascotte, avatars, sons
  styles/         # jetons, thème
supabase/
  migrations/     # SQL versionné
  seed/           # banque de cartes (JSON → SQL)
  tests/          # tests pgTAP
tests/e2e/        # Playwright multi-joueurs
```

## 8. Environnements

| Environnement | Frontend | Backend |
|---|---|---|
| Local | `vite dev` | Supabase local (CLI + Docker) ou projet distant de développement |
| Aperçu (preview) | Vercel, une URL par branche | Projet Supabase actuel |
| Production | Vercel, branche `main` | Projet Supabase actuel |

💡 Avec un seul projet Supabase (plan Free), aperçus et production partagent la même base. C'est acceptable en V1, puisque les données sont éphémères. Les migrations doivent rester rétrocompatibles.

## 9. Variables d'environnement

| Variable | Où | Secrète ? |
|---|---|---|
| `VITE_SUPABASE_URL` | Vercel + `.env.local` | Non (publique) |
| `VITE_SUPABASE_ANON_KEY` | Vercel + `.env.local` | Non (publique, protégée par RLS) |
| `SUPABASE_SERVICE_ROLE_KEY` | **Jamais** dans le frontend ni dans Vercel côté client ; uniquement CLI locale ou secrets CI si nécessaire | **Oui** |
| Clé d'API du fournisseur de GIF | Secret Supabase (fonction Edge proxy) | Oui |
