# Schéma de base de données — INNOCENCE

> Statut : **Phase 4 implémentée** pour `rooms`, `players`, `cards` et les fonctions de salle (`supabase/migrations/`, installation via `supabase/INSTALL.sql`). Les tables de partie (`turns`, `turn_results`, `challenge_votes`, `level_validations`, `player_badges`) et `chat_messages` arrivent en Phases 5 et 6.
>
> Écarts avec la proposition initiale : `rooms.created_by` (anti-abus), `rooms.finished_at` (purge), siège unique uniquement parmi les joueurs actifs ; les joueurs n'ont aucun accès direct aux tables (D-T11).
> Base : PostgreSQL (Supabase). Schéma applicatif : `public`. Fonctions internes : schéma `private` (non exposé par l'API).

## 1. Règle d'or

**Aucune colonne ne peut contenir la réponse d'un joueur.** Les tours enregistrent uniquement un *résultat* (`success`, `joker`, `refusal`, `timeout`), jamais un contenu.

## 2. Types énumérés

```sql
create type room_status       as enum ('lobby','playing','level_transition','tiebreak','finished','closed');
create type player_status     as enum ('connected','disconnected','absent','left','kicked');
create type card_kind         as enum ('question','challenge','surprise','tiebreak');
create type question_format   as enum ('individual','collective','nomination');
create type turn_status       as enum ('active','confirming','resolved');
create type turn_outcome      as enum ('pending','success','joker','refusal','timeout');
create type badge_rarity      as enum ('common','rare','epic','legendary');
create type chat_kind         as enum ('text','image','gif','system');
```

## 3. Tables

### `rooms` — une salle
| Colonne | Type | Notes |
|---|---|---|
| id | uuid PK | |
| code | text unique | 6 caractères sans ambiguïté (sans 0/O/1/I) |
| status | room_status | |
| host_player_id | uuid → players | |
| settings | jsonb | `{timer_seconds, max_level, surprises_enabled}` — validé par RPC |
| game_number | int | Incrémenté à chaque « Rejouer » |
| current_level | smallint | 1–5 |
| current_turn | smallint | 1–10 |
| version | bigint | Incrémenté à chaque changement (détection de désynchronisation côté client) |
| created_at, last_activity_at, closed_at | timestamptz | `last_activity_at` sert à la purge |

### `players` — un joueur dans une salle
| Colonne | Type | Notes |
|---|---|---|
| id | uuid PK | |
| room_id | uuid → rooms (on delete cascade) | |
| user_id | uuid → auth.users | Identité invité **ou** compte (D-T2) ; unique avec room_id |
| age_confirmed_at | timestamptz | Confirmation 18+ (D-P1), exigée par `join_room` / `create_room` |
| nickname | text | 2–20 caractères, nettoyé |
| avatar_id | text | Identifiant d'un avatar du catalogue |
| seat | smallint | Ordre d'arrivée (sert au transfert d'hôte) |
| joined_at | timestamptz | |
| is_ready | boolean | |
| status | player_status | |
| last_seen_at | timestamptz | Mis à jour par `heartbeat` |
| disconnected_at | timestamptz null | Début du délai de grâce |
| score | int ≥ 0 | |
| jokers_left | smallint 0–2 | |
| times_designated | smallint | Pour la désignation équilibrée |

### `cards` — banque de cartes (catalogue, **non lisible** par les clients)
| Colonne | Type | Notes |
|---|---|---|
| id | text PK | ex. `L3-Q-017`, départage `TB-001` |
| level | smallint 0–5 | 0 = cartes de départage |
| kind | card_kind | |
| format | question_format null | Pour les questions |
| is_personal | boolean | Ouvre le droit de refus (selon D-G1) |
| text | text | Peut contenir `{player}` / `{nominee}` |
| effect | jsonb null | Effet des cartes surprises : `{type: vote|flash|gift_joker|together|swap|double, seconds?}` |
| points | smallint | 2 ou 3 |
| active | boolean | |

> Source : `supabase/seed/cards/*.json` (champ `personal` → colonne `is_personal`), importés par migration en Phase 4.
> Les clients ne lisent pas `cards` (ils pourraient sinon voir les cartes à venir). Le texte de la carte est **copié** dans `turns` au moment où le tour démarre.

### `turns` — les 50 tours d'une partie (pré-tirés au démarrage)
| Colonne | Type | Notes |
|---|---|---|
| id | uuid PK | |
| room_id | uuid → rooms (cascade) | |
| game_number | int | |
| level, turn_index | smallint | Unique (room_id, game_number, level, turn_index) |
| card_id | text → cards | |
| kind, format | card_kind, question_format | Copiés |
| card_text | text null | **Révélé** (copié) seulement quand le tour devient actif |
| designated_player_id | uuid null | |
| nominee_player_id | uuid null | |
| passed_from_player_id | uuid null | Joueur ayant passé la carte par joker (un seul renvoi, D-G1) |
| status | turn_status null | null = pas encore joué |
| started_at, ends_at, resolved_at | timestamptz | `ends_at` = vérité du chronomètre |

### `turn_results` — résultat de chaque joueur concerné par un tour
| Colonne | Type | Notes |
|---|---|---|
| turn_id | uuid → turns (cascade) | PK (turn_id, player_id) |
| player_id | uuid → players | |
| outcome | turn_outcome | |
| points | smallint ≥ 0 | |
| acted_at | timestamptz | Sert aux badges (« Éclair ») |

### `challenge_votes` — confirmations de défi (si D-G2 validée)
| turn_id, voter_player_id (PK), approved boolean, voted_at |

### `level_validations`
| room_id, game_number, level, player_id (PK), validated_at |

### `player_badges`
| room_id, game_number, player_id, badge_code (PK) · rarity · bonus · awarded_at |

### `chat_messages`
| Colonne | Type | Notes |
|---|---|---|
| id | uuid PK | |
| room_id | uuid → rooms (cascade) | |
| player_id | uuid → players null | null = message système de la mascotte |
| kind | chat_kind | |
| body | text null | ≤ 500 caractères |
| media_path | text null | Chemin dans Storage `chat-media/{room_id}/…` |
| gif_url | text null | Domaine du fournisseur validé côté serveur |
| created_at | timestamptz | |

### Compteurs pour les badges
Stockés dans `players.stats jsonb` (ex. `{"chat_count": 12, "fast_validations": 3}`), mis à jour uniquement par les fonctions serveur. **Seul le nombre** de messages est compté, jamais le contenu.

## 4. Index principaux
- `rooms(code)` unique ; `rooms(last_activity_at)` pour la purge.
- `players(room_id)`, `players(user_id)`.
- `turns(room_id, game_number, level, turn_index)` unique.
- `chat_messages(room_id, created_at)`.

## 5. Fonctions RPC exposées (toutes `security definer`, `search_path` fixé)

| Fonction | Appelant | Effet |
|---|---|---|
| `create_room(nickname, avatar_id, age_confirmed)` | tout utilisateur authentifié (invité ou compte) | Crée la salle et le joueur hôte ; renvoie le code |
| `join_room(code, nickname, avatar_id, age_confirmed)` | tout utilisateur authentifié (invité ou compte) | Vérifie statut et capacité ; reprend la place si le `user_id` existe déjà |
| `set_ready(room_id, ready)` | joueur | |
| `update_settings(room_id, settings)` | hôte, statut `lobby` | Valide les bornes |
| `kick_player(room_id, player_id)` | hôte | |
| `leave_room(room_id)` | joueur | Déclenche le transfert d'hôte si nécessaire |
| `close_room(room_id)` | hôte | Passe en `closed` puis purge |
| `start_game(room_id)` | hôte, tous prêts, ≥ 2 joueurs | Tire les 50 tours, initialise |
| `heartbeat(room_id)` | joueur | Met à jour `last_seen_at`, rétablit `connected` |
| `submit_action(turn_id, action)` | joueur concerné | `validate` / `joker` (renvoi à un autre joueur, D-G1) / `refuse` (cartes `is_personal` uniquement) |
| `vote_challenge(turn_id, approved)` | autres joueurs | |
| `resolve_timeout(turn_id)` | n'importe quel joueur de la salle | Sans effet si l'échéance n'est pas atteinte |
| `validate_level(room_id)` | joueur | Débloque le niveau suivant quand tous les joueurs connectés ont validé |
| `send_message(room_id, kind, body, media_path, gif_url)` | joueur | Validation et limitation du débit |
| `request_upload(room_id, mime, size)` | joueur | Renvoie une URL d'upload signée si le fichier est conforme |
| `replay(room_id)` | hôte, statut `finished` | Incrémente `game_number`, remet à zéro |
| `get_room_snapshot(room_id)` | joueur | État complet pour (re)synchronisation |

Fonctions internes (schéma `private`, non exposées) : `advance_turn`, `pick_designated_player`, `award_points`, `evaluate_badges`, `transfer_host`, `mark_absent_players`, `purge_rooms`.

## 6. Tâches planifiées (`pg_cron`)

| Tâche | Fréquence | Effet |
|---|---|---|
| `resolve_expired_turns` | toutes les 10 s 💡 | Filet de sécurité si aucun client n'a déclenché `resolve_timeout` |
| `mark_absent_players` | toutes les 30 s | `disconnected` depuis plus de 2 min → `absent` ; transfert d'hôte si besoin |
| `purge_rooms` | toutes les 15 min | Supprime les salles fermées ou inactives (voir SECURITY §5) et leurs fichiers |

> `pg_cron` a une granularité d'une minute en syntaxe cron classique. Les intervalles en secondes demandent une version récente qui les prend en charge — **à vérifier sur le projet**. À défaut : une minute, la résolution par les clients restant le mécanisme principal.

## 7. Diagramme relationnel (simplifié)

```
rooms 1───* players 1───* turn_results *───1 turns *───1 rooms
  │            │                                  │
  │            ├──* level_validations             └──* challenge_votes
  │            ├──* player_badges
  └──* chat_messages
cards 1───* turns   (catalogue, invisible des clients)
```
