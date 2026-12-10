# Système temps réel et multijoueur — INNOCENCE

> Statut : **implémenté en Phase 4** (salle d'attente). Code : `src/lib/realtime/useLiveRoom.ts`, `supabase/migrations/20261211000001_rooms_players.sql`.
>
> Valeurs retenues : signal de vie toutes les **15 s** ; sans signal depuis **45 s** → « déconnecté » ; **2 min** de délai de grâce → « absent » ; contrôle global chaque minute (`pg_cron`) et à chaque signal de vie. Chaque événement provoque le rechargement du snapshot versionné (D-T10).

## 1. Modèle : état serveur + notifications

Le client ne déduit jamais l'état à partir d'une suite d'événements. Il :
1. charge un **snapshot** complet (`get_room_snapshot`) ;
2. s'abonne aux **changements** de la salle ;
3. en cas de doute (version manquante, reconnexion), **recharge le snapshot**.

Chaque modification incrémente `rooms.version`. Si le client reçoit une version supérieure à `version + 1`, il resynchronise.

## 2. Canaux Supabase Realtime

Un canal **privé** par salle : `room:{room_id}`. L'accès est autorisé par les politiques RLS sur `realtime.messages` : seul un joueur de la salle (via `auth.uid()`) peut s'y abonner.

| Mécanisme | Usage | Source |
|---|---|---|
| **Broadcast depuis la base** (déclencheurs qui appellent `realtime.send` / `realtime.broadcast_changes`) | Changements de `rooms`, `players`, `turns`, `turn_results`, `player_badges`, `chat_messages` | Déclencheurs PostgreSQL — le client ne peut pas émettre de faux événements de jeu |
| **Presence** | Indicateur « connecté » instantané, détection de fermeture d'onglet | Clients |
| Broadcast client | **Réponses écrites éphémères** (D-P10, événement `answer`) et effets sans importance (« X est en train d'écrire ») | Clients — **jamais** pour l'état de jeu ; non persistés |

💡 Broadcast depuis la base plutôt que *Postgres Changes* : meilleure montée en charge, et contrôle explicite du contenu diffusé (on ne diffuse jamais `cards`).

## 3. Cycle de vie d'une action

```
Joueur A clique « Valider »
  → RPC submit_action(turn_id, 'validate')
     → transaction : verrou rooms FOR UPDATE
        → vérifie : A concerné ? tour actif ? pas déjà joué ?
        → écrit turn_results, met à jour score, version++
        → si tous ont agi : advance_turn() (tour suivant, nouvelles échéances)
     → commit
  → déclencheurs → broadcast sur room:{id}
Tous les clients (A compris) mettent à jour l'affichage
```

Le client peut afficher un **retour optimiste** (bouton enfoncé, animation), mais le score n'est mis à jour qu'à réception de l'événement serveur.

## 4. Chronomètre

- Au démarrage du tour, le serveur fixe `ends_at = now() + durée`.
- Le client calcule `restant = ends_at - (Date.now() + décalage)`. Le décalage d'horloge est mesuré à la connexion (aller-retour vers une RPC qui renvoie `now()`).
- À `restant ≤ 0`, chaque client appelle `resolve_timeout(turn_id)`. Le premier appel résout le tour, les autres sont ignorés (idempotence).
- Filet de sécurité : `pg_cron` résout les tours expirés si personne n'est en ligne.
- 💡 Pendant la phase de confirmation d'un défi, un second délai court (10 s) s'applique.

## 5. Présence, déconnexion et reconnexion

| Situation | Détection | Effet |
|---|---|---|
| Fermeture d'onglet, perte réseau | Presence `leave` + absence de `heartbeat` (toutes les 15 s) | `status = disconnected`, `disconnected_at = now()` |
| Retour dans les 2 min | Abonnement + `heartbeat` | `connected`, reprise exacte (snapshot) |
| Plus de 2 min | Tâche `mark_absent_players` | `absent` ; plus désigné ; ne bloque plus les validations de niveau |
| Retour après absence | `join_room` avec le même `user_id` | Reprend sa place, son score et ses jokers |
| Tour en cours pour un joueur déconnecté | Le chronomètre continue | Expiration normale : 0 point, joker conservé |
| Mise en veille du téléphone (iOS) | Événement `visibilitychange` | Au réveil : resynchronisation complète |

La vérité serveur, c'est le `heartbeat`. Presence sert seulement à un affichage immédiat, car elle peut produire des faux positifs (réseau instable).

## 6. Transfert d'hôte

Déclenché quand l'hôte **quitte** la salle (immédiat) ou passe **absent** (après 2 min, selon D-G9).
Nouvel hôte : le joueur `connected` qui a le plus petit `seat` (présent depuis le plus longtemps). Si aucun joueur n'est connecté, la salle garde son hôte et sera purgée pour inactivité.
Un message système de la mascotte annonce le changement dans le chat.

## 7. Cas limites traités

| Cas | Comportement |
|---|---|
| Double clic, double envoi | Clé (turn_id, player_id) unique : le second envoi est rejeté sans erreur visible |
| Action sur un tour déjà résolu (réseau lent) | Rejetée ; le client se resynchronise |
| Deux joueurs agissent au même instant | Sérialisés par le verrou de la salle |
| L'hôte démarre alors qu'un joueur vient de quitter | `start_game` revérifie les conditions dans la transaction |
| Une salle tombe à 1 joueur connecté en cours de partie | 💡 La partie est mise en pause (« En attente d'un autre joueur ») ; reprise automatique au retour d'un joueur |
| Expulsion pendant la partie | Le joueur passe `kicked` ; ses tours restants sont ignorés ; il ne peut pas revenir |
| Plusieurs onglets ouverts par le même joueur | Même `user_id`, donc même joueur ; les deux onglets restent synchronisés |

## 8. Volumétrie

À 4 joueurs, une partie produit environ quelques centaines d'événements, plus le chat. Les quotas du plan Free de Supabase (connexions simultanées, messages Realtime mensuels) sont largement suffisants pour un usage privé. **À vérifier** sur la page de tarifs actuelle avant la mise en production.
