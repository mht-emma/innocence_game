# Architecture technique — INNOCENCE

> Statut : **validée** le 2026-12-09 (D-T1, D-T2 modifiée, D-T3) ; choix techniques D-T6 à D-T9 signalés dans DECISIONS.md.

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
| Routing | **Mini-routeur maison** (D-T9) | Moins de 10 routes ; écran de salle unique à états |
| Styles | **CSS natif** + variables CSS (jetons du design system) (D-T6) | Design sur mesure, aucune dépendance de build |
| Animations | **CSS** (keyframes, transitions) (D-T7) ; Motion en option plus tard | Prise en charge de `prefers-reduced-motion` et de la préférence du jeu |
| Icônes | **react-icons** : jeux Lucide et Phosphor (D-T8) | Exigence de la direction artistique |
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

## 4. Identité : invité ou compte (D-T2, choix du joueur)

Au premier lancement, l'écran de profil propose deux options :

| Option | Mécanisme Supabase | Ce qui est stocké | Intérêt |
|---|---|---|---|
| **Jouer en invité** | `auth.signInAnonymously()` | Rien de personnel : un identifiant technique dans le navigateur | Immédiat, sans email |
| **Utiliser un compte** | `auth.signInWithOtp({ email })` (lien magique) | L'email (identité de connexion) et, côté client, le dernier pseudo et le dernier avatar | Reprendre sa place depuis un autre appareil ; retrouver son profil |

- Dans les deux cas, le joueur reçoit un `auth.uid()` qui sert à **toutes** les règles d'accès. Le reste de l'architecture ne fait aucune différence entre invité et compte.
- **Conversion** : un invité peut ajouter un email à tout moment (`auth.updateUser({ email })`). Son `uid` est conservé, donc sa place dans la partie aussi.
- **Aucun historique** de parties, aucun score et aucune réponse ne sont rattachés au compte. Le compte ne sert qu'à l'identité.
- Limite des invités : changer de navigateur ou vider son stockage crée une nouvelle identité. Le joueur peut rejoindre une nouvelle partie, mais pas reprendre sa place. C'est précisément ce que règle l'option compte.
- Configuration requise : activer « Anonymous Sign-ins » **et** le fournisseur Email (lien magique) dans Supabase ; protéger les inscriptions anonymes avec la limitation de débit intégrée (et un CAPTCHA si des abus apparaissent).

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
