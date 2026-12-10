-- ════════════════════════════════════════════════════════════════════════════
-- Tests Phase 4 : salles, joueurs, sécurité, présence, hôte, purge.
-- Exécution locale : bash supabase/tests/run.sh   (PostgreSQL + 00_supabase_stub.sql)
-- Chaque « ok — » est une vérification réussie ; la première erreur arrête tout.
-- ════════════════════════════════════════════════════════════════════════════
\set ON_ERROR_STOP 1
set client_min_messages = notice;

-- Remise à zéro
delete from public.rooms; delete from realtime.messages; delete from auth.users;

-- Utilisateurs (identifiants mémorisés dans des réglages de session)
select set_config('t.alice', tests.new_user()::text, false),
       set_config('t.bob', tests.new_user()::text, false),
       set_config('t.chloe', tests.new_user()::text, false),
       set_config('t.dan', tests.new_user()::text, false),
       set_config('t.eve', tests.new_user('eve@exemple.fr')::text, false),
       set_config('t.zoe', tests.new_user()::text, false);

\echo '── 1. Identité et validation des entrées'
select tests.login(null);
select tests.fails($$ select public.create_room('Alice', 'praline', true) $$, 'NOT_AUTHENTICATED', 'sans session, impossible de créer une salle');
select tests.logout();
select tests.login(current_setting('t.alice')::uuid);
select tests.fails($$ select public.create_room('Alice', 'praline', false) $$, 'AGE_REQUIRED', 'confirmation 18+ obligatoire');
select tests.fails($$ select public.create_room('Alice', 'licorne', true) $$, 'INVALID_AVATAR', 'avatar inconnu refusé');
select tests.fails($$ select public.create_room('A', 'praline', true) $$, 'INVALID_NICKNAME', 'pseudo trop court refusé');
select tests.fails($$ select public.create_room('<><>', 'praline', true) $$, 'INVALID_NICKNAME', 'pseudo réduit à des chevrons refusé');

\echo '── 2. Création de salle'
select set_config('t.room', (public.create_room('  Alice   <b>  ', 'praline', true) ->> 'room_id'), false);
select tests.ok((public.get_room_snapshot(current_setting('t.room')::uuid) -> 'room' ->> 'code') ~ '^[A-HJ-NP-Z2-9]{6}$', 'code de 6 caractères sans 0/O/1/I');
select set_config('t.code', public.get_room_snapshot(current_setting('t.room')::uuid) -> 'room' ->> 'code', false);
select tests.ok(public.get_room_snapshot(current_setting('t.room')::uuid) -> 'players' -> 0 ->> 'nickname' = 'Alice b', 'pseudo nettoyé (espaces, chevrons)');
select tests.ok((public.get_room_snapshot(current_setting('t.room')::uuid) -> 'players' -> 0 ->> 'is_host')::boolean, 'la créatrice est hôte');

\echo '── 3. Aucun accès direct aux tables (anti-triche)'
select tests.fails($$ select * from public.rooms $$, 'permission denied', 'lecture directe de rooms refusée');
select tests.fails($$ update public.players set score = 999 $$, 'permission denied', 'modifier son score directement est impossible');
select tests.fails($$ insert into public.players (room_id, user_id, nickname, avatar_id, seat, age_confirmed_at) values (gen_random_uuid(), gen_random_uuid(), 'Pirate', 'praline', 1, now()) $$, 'permission denied', 'insérer un joueur directement est impossible');
select tests.fails($$ select * from public.cards $$, 'permission denied', 'la banque de cartes est illisible par les joueurs');
select tests.fails($$ select private.touch(gen_random_uuid()) $$, 'permission denied', 'fonctions internes inaccessibles');
select tests.fails($$ select private.sweep_all() $$, 'permission denied', 'maintenance inaccessible');
select tests.logout();

\echo '── 4. Rejoindre'
select tests.login(current_setting('t.bob')::uuid);
select tests.fails($$ select public.join_room('ZZZZZZ', 'Bob', 'orage', true) $$, 'ROOM_NOT_FOUND', 'code inconnu');
select tests.fails(format($$ select public.join_room(%L, 'Bob', 'orage', false) $$, current_setting('t.code')), 'AGE_REQUIRED', '18+ requis pour rejoindre');
select tests.ok((public.join_room(lower(current_setting('t.code')), 'Bob', 'orage', true) ->> 'rejoined')::boolean = false, 'Bob rejoint (code en minuscules accepté)');
select tests.ok((public.join_room(current_setting('t.code'), 'Bob', 'orage', true) ->> 'rejoined')::boolean, 'rejoindre deux fois = reprendre sa place, pas de doublon');
select tests.logout();
select tests.login(current_setting('t.chloe')::uuid);
select tests.fails(format($$ select public.join_room(%L, 'BOB', 'figue', true) $$, current_setting('t.code')), 'NICKNAME_TAKEN', 'pseudo déjà pris (casse ignorée)');
select public.join_room(current_setting('t.code'), 'Chloé', 'figue', true);
select tests.logout();
select tests.login(current_setting('t.dan')::uuid);
select public.join_room(current_setting('t.code'), 'Dan', 'zeste', true);
select tests.logout();
select tests.login(current_setting('t.eve')::uuid);
select tests.fails(format($$ select public.join_room(%L, 'Eve', 'nuage', true) $$, current_setting('t.code')), 'ROOM_FULL', '5e joueur refusé');
select tests.fails($$ select public.get_room_snapshot(current_setting('t.room')::uuid) $$, 'NOT_IN_ROOM', 'un étranger ne voit pas la salle');
select tests.ok(not private.can_access_topic('room:' || current_setting('t.room')), 'un étranger ne peut pas écouter le canal temps réel');
select set_config('realtime.topic', 'room:' || current_setting('t.room'), false);
select tests.ok((select count(*) from realtime.messages) = 0, 'un étranger ne reçoit aucun événement de la salle');
select tests.logout();

select tests.login(current_setting('t.bob')::uuid);
select set_config('realtime.topic', 'room:' || current_setting('t.room'), false);
select tests.ok((select count(*) from realtime.messages) > 0, 'un membre reçoit les événements de sa salle');
select set_config('realtime.topic', 'room:not-a-uuid', false);
select tests.ok((select count(*) from realtime.messages) = 0, 'sujet de canal invalide : rien');
select tests.ok(jsonb_array_length(public.get_room_snapshot(current_setting('t.room')::uuid) -> 'players') = 4, 'le snapshot montre 4 joueurs');
select tests.ok((select p ->> 'nickname' from jsonb_array_elements(public.get_room_snapshot(current_setting('t.room')::uuid) -> 'players') p
                  where p ->> 'id' = public.get_room_snapshot(current_setting('t.room')::uuid) ->> 'you') = 'Bob', 'le snapshot indique « toi »');

\echo '── 5. Prêt et paramètres'
select public.set_ready(current_setting('t.room')::uuid, true);
select tests.fails($$ select public.update_settings(current_setting('t.room')::uuid, '{"timer_seconds":15,"max_level":3,"surprises":false}') $$, 'NOT_HOST', 'seul l''hôte règle la partie');
select tests.fails(format($$ select public.kick_player(%L, gen_random_uuid()) $$, current_setting('t.room')), 'NOT_HOST', 'seul l''hôte peut expulser');
select tests.fails(format($$ select public.close_room(%L) $$, current_setting('t.room')), 'NOT_HOST', 'seul l''hôte peut fermer la salle');
select tests.logout();
select tests.login(current_setting('t.alice')::uuid);
select tests.fails($$ select public.update_settings(current_setting('t.room')::uuid, '{"timer_seconds":17,"max_level":5,"surprises":true}') $$, 'INVALID_SETTINGS', 'durée de chrono hors liste refusée');
select tests.fails($$ select public.update_settings(current_setting('t.room')::uuid, '{"timer_seconds":"abc"}') $$, 'INVALID_SETTINGS', 'paramètres mal formés refusés');
select public.update_settings(current_setting('t.room')::uuid, '{"timer_seconds":45,"max_level":4,"surprises":false,"pirate":1}');
select tests.ok(public.get_room_snapshot(current_setting('t.room')::uuid) -> 'room' -> 'settings' = '{"timer_seconds":45,"max_level":4,"surprises":false}', 'paramètres enregistrés, champs inconnus ignorés');

\echo '── 6. Expulsion'
select tests.fails(format($$ select public.kick_player(%L, (select id from public.players where user_id = %L)) $$, current_setting('t.room'), current_setting('t.alice')), 'permission denied', 'l''expulsion passe par l''identifiant de joueur du snapshot');
select public.kick_player(current_setting('t.room')::uuid, ((public.get_room_snapshot(current_setting('t.room')::uuid) -> 'players' -> 2) ->> 'id')::uuid);
select tests.ok(jsonb_array_length(public.get_room_snapshot(current_setting('t.room')::uuid) -> 'players') = 3, 'Chloé expulsée : 3 joueurs');
select tests.fails($$ select public.kick_player(current_setting('t.room')::uuid, (public.get_room_snapshot(current_setting('t.room')::uuid) ->> 'you')::uuid) $$, 'CANNOT_KICK_SELF', 'l''hôte ne peut pas s''expulser');
select tests.logout();
select tests.login(current_setting('t.chloe')::uuid);
select tests.fails($$ select public.get_room_snapshot(current_setting('t.room')::uuid) $$, 'KICKED', 'Chloé ne voit plus la salle');
select tests.fails(format($$ select public.join_room(%L, 'Chloé', 'figue', true) $$, current_setting('t.code')), 'KICKED', 'Chloé ne peut pas revenir (D-G12)');
select tests.ok(not private.can_access_topic('room:' || current_setting('t.room')), 'Chloé n''écoute plus le canal');
select tests.logout();
select tests.login(current_setting('t.eve')::uuid);
select public.join_room(current_setting('t.code'), 'Eve', 'nuage', true);
select tests.ok(jsonb_array_length(public.get_room_snapshot(current_setting('t.room')::uuid) -> 'players') = 4, 'la place libérée est reprise par Eve');
select tests.logout();

\echo '── 7. Départ de l''hôte et retour'
select tests.login(current_setting('t.alice')::uuid);
select public.leave_room(current_setting('t.room')::uuid);
select tests.fails($$ select public.get_room_snapshot(current_setting('t.room')::uuid) $$, 'NOT_IN_ROOM', 'après départ, Alice n''est plus dans la salle');
select tests.logout();
select tests.login(current_setting('t.bob')::uuid);
select tests.ok((select p ->> 'nickname' from jsonb_array_elements(public.get_room_snapshot(current_setting('t.room')::uuid) -> 'players') p where (p ->> 'is_host')::boolean) = 'Bob', 'hôte transféré au joueur présent depuis le plus longtemps (Bob)');
select tests.logout();
select tests.login(current_setting('t.alice')::uuid);
select tests.ok((public.join_room(current_setting('t.code'), 'ignoré', 'praline', true) ->> 'rejoined')::boolean, 'Alice revient avec le code');
select tests.ok((select (p ->> 'is_host')::boolean from jsonb_array_elements(public.get_room_snapshot(current_setting('t.room')::uuid) -> 'players') p where p ->> 'nickname' = 'Alice b') = false, 'Alice revient sans reprendre la couronne');
select tests.logout();

\echo '── 8. Déconnexion, délai de grâce, absence, transfert'
update public.players set last_seen_at = now() - interval '1 minute' where user_id = current_setting('t.dan')::uuid;
select tests.login(current_setting('t.eve')::uuid);
select public.heartbeat(current_setting('t.room')::uuid);
select tests.ok((select p ->> 'status' from jsonb_array_elements(public.get_room_snapshot(current_setting('t.room')::uuid) -> 'players') p where p ->> 'nickname' = 'Dan') = 'disconnected', 'sans signal depuis 45 s : Dan déconnecté');
select tests.ok((select p ->> 'score' from jsonb_array_elements(public.get_room_snapshot(current_setting('t.room')::uuid) -> 'players') p where p ->> 'nickname' = 'Dan') = '0'
            and (select p ->> 'jokers_left' from jsonb_array_elements(public.get_room_snapshot(current_setting('t.room')::uuid) -> 'players') p where p ->> 'nickname' = 'Dan') = '2', 'score et jokers conservés');
select tests.logout();
update public.players set disconnected_at = now() - interval '3 minutes' where user_id = current_setting('t.dan')::uuid;
select private.sweep_all();
select tests.ok((select status::text from public.players where user_id = current_setting('t.dan')::uuid) = 'absent', 'après 2 min : absent');
select tests.login(current_setting('t.dan')::uuid);
select public.heartbeat(current_setting('t.room')::uuid);
select tests.ok((select p ->> 'status' from jsonb_array_elements(public.get_room_snapshot(current_setting('t.room')::uuid) -> 'players') p where p ->> 'nickname' = 'Dan') = 'connected', 'Dan revient : reconnecté, même après 2 min');
select tests.logout();
-- L'hôte (Bob) disparaît
update public.players set status = 'disconnected', disconnected_at = now() - interval '3 minutes' where user_id = current_setting('t.bob')::uuid;
select private.sweep_all();
select tests.ok((select nickname from public.players where id = (select host_player_id from public.rooms where id = current_setting('t.room')::uuid)) = 'Alice b', 'hôte absent depuis 2 min : couronne transférée (Alice, siège 1)');

\echo '── 9. Versions et événements temps réel'
select tests.ok((select version from public.rooms where id = current_setting('t.room')::uuid) > 10, 'chaque changement incrémente la version');
select tests.ok(exists (select 1 from realtime.messages where event = 'host_changed'), 'événement host_changed diffusé');
select tests.ok(exists (select 1 from realtime.messages where event = 'player_kicked'), 'événement player_kicked diffusé');
select tests.ok(not exists (select 1 from realtime.messages where topic not like 'room:%' or private is not true), 'tous les événements partent sur des canaux privés room:<id>');

\echo '── 10. Fermeture et purge'
select tests.login(current_setting('t.alice')::uuid);
select public.close_room(current_setting('t.room')::uuid);
select tests.fails($$ select public.get_room_snapshot(current_setting('t.room')::uuid) $$, 'NOT_IN_ROOM', 'salle fermée : plus rien n''est accessible');
select tests.logout();
select tests.ok(not exists (select 1 from public.rooms where id = current_setting('t.room')::uuid) and not exists (select 1 from public.players where room_id = current_setting('t.room')::uuid), 'salle et joueurs supprimés immédiatement (D-S1)');
select tests.ok(exists (select 1 from realtime.messages where event = 'room_closed' and topic = 'room:' || current_setting('t.room')), 'les joueurs sont prévenus de la fermeture');

select tests.login(current_setting('t.zoe')::uuid);
select set_config('t.old', public.create_room('Zoé', 'mochi', true) ->> 'room_id', false);
select public.create_room('Zoé', 'mochi', true);
select public.create_room('Zoé', 'mochi', true);
select tests.fails($$ select public.create_room('Zoé', 'mochi', true) $$, 'TOO_MANY_ROOMS', 'anti-abus : 3 salles ouvertes maximum');
select tests.logout();
update public.rooms set last_activity_at = now() - interval '3 hours' where id = current_setting('t.old')::uuid;
select private.sweep_all();
select tests.ok(not exists (select 1 from public.rooms where id = current_setting('t.old')::uuid), 'salle inactive depuis plus de 2 h : purgée');

select set_config('t.solo', (select id::text from public.rooms where created_by = current_setting('t.zoe')::uuid limit 1), false);
select tests.login(current_setting('t.zoe')::uuid);
select public.leave_room(current_setting('t.solo')::uuid);
select tests.logout();
select tests.ok(not exists (select 1 from public.rooms where id = current_setting('t.solo')::uuid), 'dernier joueur parti : salle supprimée');

\echo '── 11. Comptes invités abandonnés'
update auth.users set created_at = now() - interval '40 days' where id = current_setting('t.chloe')::uuid;
select private.purge_guests();
select tests.ok(not exists (select 1 from auth.users where id = current_setting('t.chloe')::uuid), 'invité sans salle depuis 30 jours : supprimé');
select tests.ok(exists (select 1 from auth.users where id = current_setting('t.eve')::uuid), 'les comptes avec email ne sont jamais purgés automatiquement');

\echo '══ Tous les tests SQL de la Phase 4 sont passés.'
