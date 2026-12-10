# Sécurité et confidentialité — INNOCENCE

## 1. Modèle de menace

| Menace | Exemple | Protection |
|---|---|---|
| Triche d'un joueur | Modifier son score ou ses jokers depuis la console | Aucune écriture directe ; toutes les règles sont appliquées dans les RPC serveur |
| Intrusion dans une salle | Deviner un code, lire les données d'une autre salle | RLS : lecture réservée aux membres ; codes aléatoires ; limitation des tentatives de `join_room` |
| Usurpation | Agir à la place d'un autre joueur | Toute RPC déduit le joueur de `auth.uid()`, jamais d'un paramètre |
| Lecture anticipée des cartes | Lire la banque `cards` ou les tours futurs | `cards` illisible par les clients ; `turns.card_text` rempli seulement au démarrage du tour |
| Fichiers malveillants dans le chat | SVG avec script, fichier exécutable déguisé | Liste blanche de types MIME, vérification de la signature binaire, taille limitée, pas de SVG, bucket privé, URL signées à durée courte |
| Injection (XSS) | Pseudo ou message contenant du HTML | Rendu React (échappement), aucun `dangerouslySetInnerHTML`, nettoyage côté serveur, CSP |
| Spam du chat | Flot de messages | Limite de débit par joueur (ex. 5 messages / 5 s), longueur ≤ 500 caractères |
| Fuite de secrets | Clé `service_role` dans le dépôt | `.gitignore`, aucune clé secrète côté client, analyse des secrets sur GitHub |

## 2. Row Level Security et droits (implémenté en Phase 4)

- RLS est **activée sur toutes les tables** (`rooms`, `players`, `cards`) et **tous les droits sont retirés** aux rôles `anon` et `authenticated` (Supabase les accorde par défaut sur le schéma `public`). Les joueurs ne peuvent **ni lire ni écrire** directement les tables.
- Tout passe par 9 fonctions RPC (`create_room`, `join_room`, `set_ready`, `update_settings`, `kick_player`, `leave_room`, `close_room`, `heartbeat`, `get_room_snapshot`) : `security definer`, `search_path` vide, exécutables uniquement par `authenticated` (une session invité ou un compte).
- Le joueur est toujours déduit de `auth.uid()`, jamais d'un paramètre.
- Les fonctions internes sont dans le schéma `private` (non exposé par l'API), sans droit d'exécution, y compris celles ajoutées plus tard (privilèges par défaut révoqués).
- **Temps réel** : canal privé `room:<id>`. Les politiques RLS sur `realtime.messages` réservent la réception et l'envoi (presence, broadcast) aux membres actifs de la salle (`private.can_access_topic`). Un joueur expulsé perd l'accès immédiatement.
- Anti-abus : 3 salles ouvertes maximum par personne ; pseudo nettoyé (caractères de contrôle et chevrons retirés) ; avatar vérifié dans une liste fermée ; paramètres vérifiés dans des listes fermées.
- Tests : `supabase/tests/10_rooms.test.sql` (61 vérifications, dont les tentatives de triche) et `supabase/tests/concurrency.sh`.

## 3. Storage (chat)

- Bucket **privé** `chat-media`, chemins `{room_id}/{uuid}.{ext}`.
- Upload via URL signée, délivrée par `request_upload` après vérification : membre de la salle, type autorisé, taille.
- Types autorisés 💡 : `image/jpeg`, `image/png`, `image/webp`, `image/gif`. Taille maximale : 5 Mo. 💡 Redimensionnement et suppression des métadonnées EXIF (localisation) **côté client avant l'envoi**.
- Lecture : URL signées à courte durée (ex. 1 h), réservées aux membres de la salle.
- Suppression de tous les fichiers de la salle lors de la purge.

## 4. Réponses écrites éphémères (D-P10)

- Envoyées par **diffusion client** (*broadcast*) sur le canal privé de la salle : le message passe par le serveur temps réel sans être écrit dans une table, ni par nous, ni par Supabase.
- Longueur maximale de 280 caractères, rendu en texte brut (pas de HTML).
- Effacées de l'écran au changement de tour, et jamais conservées dans le stockage local du navigateur.
- Accès au canal réservé aux membres de la salle (autorisation Realtime par RLS).
- **Limite connue** : le contenu d'une diffusion client n'est pas signé par le serveur. Un membre de la salle pourrait techniquement afficher un faux message au nom du joueur désigné. Pour limiter ce risque, l'interface n'affiche que les réponses du joueur concerné par le tour (contrôle côté client) et le risque est restreint aux membres d'une salle privée. Une version signée (passage par une fonction serveur) est possible si le besoin apparaît.
- Une capture d'écran par un autre joueur reste possible, comme dans toute messagerie. Un rappel est affiché la première fois qu'un joueur utilise la réponse écrite.

## 5. GIF

- Recherche via une fonction Edge qui garde la clé d'API côté serveur et applique le filtre de contenu du fournisseur.
- `send_message` n'accepte que des URL du domaine du fournisseur (liste blanche).

## 6. Confidentialité et conservation (D-S1)

**Ce qui n'est jamais stocké :** les réponses, le contenu des défis réalisés, l'adresse IP en base, la localisation. L'email n'est stocké (par Supabase Auth) **que** si le joueur choisit l'option compte (D-T2).

**Ce qui est stocké temporairement :** voir le cahier des charges §4.

| Événement | Purge proposée |
|---|---|
| L'hôte ferme la salle | Immédiate (salle, joueurs, tours, chat, fichiers) |
| Salle inactive (aucune activité) | Après **2 h** |
| Partie terminée, pas de nouvelle partie | Après **1 h** |
| Utilisateurs anonymes Supabase sans salle | Purge hebdomadaire |
| Compte (option email) | Conservé jusqu'à suppression à la demande du joueur (bouton « Supprimer mon compte ») |

Note : les journaux techniques de Supabase et de Vercel (requêtes, erreurs) sont conservés par ces services selon leurs propres règles. Ils ne contiennent aucune réponse, puisque les réponses ne transitent jamais par l'application.

## 7. Âge et consentement (D-P1)

✅ (D-P1 validée) Une confirmation 18+ est requise avant d'entrer dans une salle. Une option permet de limiter la partie au niveau 3. Le droit de refus est rappelé à l'écran avant les niveaux 4 et 5.

## 8. En-têtes et configuration Vercel

- `Content-Security-Policy` stricte (scripts du domaine uniquement ; connexions vers `*.supabase.co` et le fournisseur de GIF).
- `X-Content-Type-Options: nosniff`, `Referrer-Policy: strict-origin-when-cross-origin`, `Permissions-Policy` minimale.
- `X-Frame-Options: DENY` (pas d'intégration dans une iframe).

## 9. PWA et stockage local

- Le stockage local du navigateur contient uniquement : préférences (sons, vibrations, animations), profil (pseudo, avatar, mode invité ou compte) et **identifiants des cartes déjà vues** (ex. `L3-Q-007`, 1 000 au maximum). Aucune réponse, aucun score, aucun nom d'autre joueur.

- Le service worker ne met en cache que les fichiers de l'application (même origine) : jamais les requêtes Supabase, jamais de données de partie.
- Navigation « réseau d'abord » : la version en ligne est toujours prioritaire ; le cache ne sert qu'à démarrer plus vite et en cas de coupure.

## 10. Gestion des secrets

- `.env.local` est ignoré par Git ; `.env.example` ne contient que des noms de variables.
- Les secrets sont stockés dans Vercel (variables d'environnement) et dans Supabase (secrets des fonctions Edge).
- Ne jamais demander ni coller de mot de passe ou de clé secrète dans une conversation ou un fichier Markdown.
