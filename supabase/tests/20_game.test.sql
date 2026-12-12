-- ════════════════════════════════════════════════════════════════════════════
-- Tests Phase 5a : moteur de jeu (lancement, tirage, tours, actions, défis, chrono, niveaux, fin).
-- ════════════════════════════════════════════════════════════════════════════
\set ON_ERROR_STOP 1
set client_min_messages = notice;
delete from public.rooms; delete from realtime.messages; delete from auth.users;

-- ─── Outils de test (administrateur) ───────────────────────────────────────
create or replace function tests.as_uid(p uuid) returns void language sql as $$ select set_config('request.jwt.claim.sub', p::text, false) $$;
create or replace function tests.room() returns uuid language sql as $$ select current_setting('t.room')::uuid $$;
create or replace function tests.turn() returns public.turns language sql as $$
  select t.* from public.turns t join public.rooms r on r.current_turn_id = t.id where r.id = tests.room() $$;
create or replace function tests.pid(p_nick text) returns uuid language sql as $$
  select id from public.players where room_id = tests.room() and nickname = p_nick $$;
create or replace function tests.uid_of(p_player uuid) returns uuid language sql as $$ select user_id from public.players where id = p_player $$;
-- Rend la carte jouable immédiatement (saute le délai de révélation)
create or replace function tests.go() returns void language sql as $$
  update public.turns set started_at = now() - interval '1 second' where id = (tests.turn()).id $$;
-- Agit au nom d'un joueur (même chemin que l'application : uniquement via les RPC)
create or replace function tests.act(p_player uuid, p_action text) returns void language plpgsql as $$
begin perform tests.as_uid(tests.uid_of(p_player)); perform public.submit_action((tests.turn()).id, p_action); end $$;
-- Joue automatiquement pour un joueur en attente (gère les surprises « vote » et « échange » de la 5b)
create or replace function tests.auto(p_player uuid) returns void language plpgsql as $$
declare t public.turns := tests.turn(); nxt uuid;
begin
  select id into nxt from public.players where room_id = tests.room() and status = 'connected' and id <> p_player order by seat limit 1;
  perform tests.as_uid(tests.uid_of(p_player));
  if t.effect ->> 'type' = 'vote' then perform public.submit_action(t.id, 'vote', nxt);
  elsif t.effect ->> 'type' = 'swap' and t.partner_player_id is null then perform public.submit_action(t.id, 'choose', nxt);
  else perform public.submit_action(t.id, 'validate');
  end if;
end $$;
create or replace function tests.pending() returns uuid[] language sql as $$
  select coalesce(array_agg(player_id), '{}') from public.turn_results where turn_id = (tests.turn()).id and outcome = 'pending' $$;

select set_config('t.alice', tests.new_user()::text, false),
       set_config('t.bob', tests.new_user()::text, false),
       set_config('t.chloe', tests.new_user()::text, false),
       set_config('t.dan', tests.new_user()::text, false);

\echo '── 1. Lancement'
select tests.as_uid(current_setting('t.alice')::uuid);
select set_config('t.room', public.create_room('Alice', 'praline', true) ->> 'room_id', false);
select set_config('t.code', (select code from public.rooms where id = tests.room()), false);
select public.update_settings(tests.room(), '{"timer_seconds":30,"max_level":3,"surprises":true}');
select tests.fails($$ select public.start_game(tests.room()) $$, 'NOT_ENOUGH_PLAYERS', 'impossible de jouer seul');
select tests.as_uid(current_setting('t.bob')::uuid);   select public.join_room(current_setting('t.code'), 'Bob', 'orage', true);
select tests.as_uid(current_setting('t.chloe')::uuid); select public.join_room(current_setting('t.code'), 'Chloé', 'figue', true);
select tests.fails($$ select public.start_game(tests.room()) $$, 'NOT_HOST', 'seul l''hôte lance la partie');
select tests.as_uid(current_setting('t.alice')::uuid);
select tests.fails($$ select public.start_game(tests.room()) $$, 'PLAYERS_NOT_READY', 'tout le monde doit être prêt');
select tests.as_uid(current_setting('t.bob')::uuid);   select public.set_ready(tests.room(), true);
select tests.as_uid(current_setting('t.chloe')::uuid); select public.set_ready(tests.room(), true);
select tests.as_uid(current_setting('t.alice')::uuid); select public.set_ready(tests.room(), true);
select public.start_game(tests.room(), array['L1-Q-001', 'L1-Q-002']);
select tests.ok((select status::text from public.rooms where id = tests.room()) = 'playing', 'la partie démarre');
select tests.fails($$ select public.start_game(tests.room()) $$, 'NOT_IN_LOBBY', 'impossible de relancer une partie en cours');

\echo '── 2. Tirage conforme aux règles'
select tests.ok((select count(*) from public.turns where room_id = tests.room()) = 30, '3 niveaux × 10 cartes');
select tests.ok((select count(distinct card_id) from public.turns where room_id = tests.room()) = 30, 'aucune carte en double');
select tests.ok(not exists (select 1 from public.turns where room_id = tests.room() and card_id in ('L1-Q-001', 'L1-Q-002')), 'cartes déjà vues par l''hôte évitées');
select tests.ok(not exists (select level from public.turns where room_id = tests.room() group by level having count(*) filter (where kind = 'challenge') <> 3), '3 défis par niveau');
select tests.ok(not exists (select level from public.turns where room_id = tests.room() group by level having count(*) filter (where kind = 'surprise') not between 1 and 2), '1 ou 2 surprises par niveau');
select tests.ok(not exists (select 1 from public.turns where room_id = tests.room() and turn_index = 1 and kind = 'surprise'), 'jamais de surprise en première carte');
select tests.ok(not exists (select 1 from public.turns a join public.turns b on b.room_id = a.room_id and b.level = a.level and b.turn_index = a.turn_index + 1
                           where a.room_id = tests.room() and a.kind = 'surprise' and b.kind = 'surprise'), 'jamais deux surprises de suite');
select tests.ok(not exists (select 1 from public.turns where room_id = tests.room() and level > 3), 'niveau maximal respecté');
select tests.ok((select count(*) from public.turns where room_id = tests.room() and card_text is not null) = 1, 'seule la carte en cours est révélée');

\echo '── 3. Révélation, accès et anti-triche'
select tests.ok((public.get_room_snapshot(tests.room()) -> 'game' -> 'turn' ->> 'text') is null, 'texte caché avant la révélation (intro du niveau)');
select tests.ok((select ends_at - started_at from public.turns where id = (tests.turn()).id) = (case when (tests.turn()).kind = 'challenge' then interval '60 seconds' when (tests.turn()).effect ? 'seconds' then interval '10 seconds' else interval '30 seconds' end), 'chrono réglé selon la carte (défi = double)');
select tests.go();
select tests.ok((public.get_room_snapshot(tests.room()) -> 'game' -> 'turn' ->> 'text') is not null, 'texte visible une fois la carte révélée');
select tests.login(current_setting('t.bob')::uuid);
select tests.fails($$ select * from public.turns $$, 'permission denied', 'les cartes à venir sont illisibles');
select tests.fails($$ update public.players set score = 50 $$, 'permission denied', 'impossible de se donner des points');
select tests.fails($$ select private.award(null, null) $$, 'permission denied', 'fonctions internes du moteur inaccessibles');
select tests.logout();

\echo '── 4. Préparer une carte individuelle non personnelle pour Bob (contrôle du scénario)'
-- On force le contenu du tour courant pour tester chaque règle de façon déterministe
create or replace function tests.force(p_kind text, p_format text, p_personal boolean, p_target text) returns void language plpgsql as $$
declare t public.turns;
begin
  -- Si le niveau est terminé, tout le monde le valide (le scénario continue au niveau suivant)
  if (select status::text from public.rooms where id = tests.room()) = 'level_transition' then
    insert into public.level_validations (room_id, game_number, level, player_id)
    select tests.room(), r.game_number, r.current_level, p.id from public.rooms r join public.players p on p.room_id = r.id
     where r.id = tests.room() and p.status = 'connected' on conflict do nothing;
    perform private.maybe_next_level(tests.room());
  end if;
  t := tests.turn();
  delete from public.turn_results where turn_id = t.id;
  update public.turns set kind = p_kind, format = p_format, is_personal = p_personal, points = case when p_kind = 'challenge' then 3 else 2 end,
         effect = null, passed_from_player_id = null, status = 'active', started_at = now() - interval '1 second', ends_at = now() + interval '30 seconds',
         designated_player_id = case when p_target is null then null else tests.pid(p_target) end
   where id = t.id;
  if p_target is null then
    insert into public.turn_results (turn_id, player_id) select t.id, id from public.players where room_id = tests.room() and status = 'connected';
  else
    insert into public.turn_results (turn_id, player_id) values (t.id, tests.pid(p_target));
  end if;
end $$;
select tests.force('question', 'individual', false, 'Bob');
select tests.fails($$ select tests.act(tests.pid('Chloé'), 'validate') $$, 'NOT_YOUR_TURN', 'un autre joueur ne peut pas jouer à la place du désigné');
select tests.fails($$ select tests.act(tests.pid('Bob'), 'refuse') $$, 'NOT_PERSONAL', 'refus réservé aux cartes personnelles');
select tests.fails($$ select tests.act(tests.pid('Bob'), 'dance') $$, 'INVALID_ACTION', 'action inconnue refusée');
select set_config('t.turn', (tests.turn()).id::text, false);
select tests.act(tests.pid('Bob'), 'validate');
select tests.ok((select score from public.players where id = tests.pid('Bob')) = 2, 'question réussie : +2');
select tests.ok((select status from public.turns where id = current_setting('t.turn')::uuid) = 'resolved', 'tour clos dès que le désigné a joué');
select tests.ok((tests.turn()).turn_index = 2, 'la carte suivante démarre automatiquement');
select tests.fails(format($$ select tests.as_uid(tests.uid_of(tests.pid('Bob'))); select public.submit_action(%L, 'validate') $$, current_setting('t.turn')), 'TURN_OVER', 'rejouer un tour terminé est impossible (double clic, réseau lent)');

\echo '── 5. Carte personnelle : refus gratuit'
select tests.force('question', 'individual', true, 'Chloé');
select tests.act(tests.pid('Chloé'), 'refuse');
select tests.ok((select score from public.players where id = tests.pid('Chloé')) = 0 and (select jokers_left from public.players where id = tests.pid('Chloé')) = 2, 'refus : 0 point, aucun joker perdu, aucune pénalité');

\echo '── 6. Joker : la carte passe à un autre joueur, une seule fois'
select tests.force('question', 'individual', false, 'Alice');
select set_config('t.turn', (tests.turn()).id::text, false);
select tests.act(tests.pid('Alice'), 'joker');
select tests.ok((select jokers_left from public.players where id = tests.pid('Alice')) = 1, 'joker décompté');
select tests.ok((tests.turn()).id = current_setting('t.turn')::uuid and (tests.turn()).passed_from_player_id = tests.pid('Alice'), 'même carte, renvoyée par Alice');
select tests.ok((tests.turn()).designated_player_id <> tests.pid('Alice'), 'la carte passe à quelqu''un d''autre');
select set_config('t.receiver', (tests.turn()).designated_player_id::text, false);
select set_config('t.before', (select score from public.players where id = current_setting('t.receiver')::uuid)::text, false);
select tests.act(current_setting('t.receiver')::uuid, 'validate');
select tests.ok((select score from public.players where id = current_setting('t.receiver')::uuid) = current_setting('t.before')::int + 2, 'celui qui reçoit la carte peut gagner les points');
select tests.ok((select score from public.players where id = tests.pid('Alice')) = 0, 'celle qui passe : 0 point');
-- Second renvoi impossible : un joker sur une carte déjà renvoyée la passe simplement
select tests.force('question', 'individual', false, 'Bob');
select tests.act(tests.pid('Bob'), 'joker');
select set_config('t.receiver', (tests.turn()).designated_player_id::text, false);
select tests.act(current_setting('t.receiver')::uuid, 'joker');
select tests.ok((tests.turn()).turn_index > 0 and (select passed_from_player_id is not null from public.turns where id = (select id from public.turns where room_id = tests.room() and status = 'resolved' order by resolved_at desc limit 1)), 'un seul renvoi par carte : le second joker clôt le tour');
-- Plus de joker
update public.players set jokers_left = 0 where id = tests.pid('Chloé');
select tests.force('question', 'individual', false, 'Chloé');
select tests.fails($$ select tests.act(tests.pid('Chloé'), 'joker') $$, 'NO_JOKER_LEFT', 'plus de joker : refusé');
select tests.act(tests.pid('Chloé'), 'validate');
update public.players set jokers_left = 2 where id = tests.pid('Chloé');

\echo '── 7. Carte collective : chacun valide pour soi'
select tests.force('question', 'collective', false, null);
select set_config('t.turn', (tests.turn()).id::text, false);
select set_config('t.scores', (select sum(score) from public.players where room_id = tests.room())::text, false);
select tests.act(tests.pid('Alice'), 'validate');
select tests.act(tests.pid('Bob'), 'validate');
select tests.ok((select status from public.turns where id = current_setting('t.turn')::uuid) = 'active', 'le tour attend le dernier joueur');
select tests.fails($$ select tests.act(tests.pid('Bob'), 'validate') $$, 'ALREADY_PLAYED', 'on ne valide qu''une fois');
select tests.act(tests.pid('Chloé'), 'validate');
select tests.ok((select sum(score) from public.players where room_id = tests.room()) = current_setting('t.scores')::int + 6, '+2 pour chacun des 3 joueurs');

\echo '── 8. Défi : confirmation par les autres joueurs (D-G2)'
select tests.force('challenge', 'individual', false, 'Bob');
select set_config('t.turn', (tests.turn()).id::text, false);
select set_config('t.before', (select score from public.players where id = tests.pid('Bob'))::text, false);
select tests.act(tests.pid('Bob'), 'validate');
select tests.ok((select status from public.turns where id = current_setting('t.turn')::uuid) = 'confirming', 'défi relevé : place au vote');
select tests.fails(format($$ select tests.as_uid(tests.uid_of(tests.pid('Bob'))); select public.vote_challenge(%L, true) $$, current_setting('t.turn')), 'CANNOT_VOTE_SELF', 'on ne vote pas pour soi');
select tests.as_uid(tests.uid_of(tests.pid('Alice'))); select public.vote_challenge(current_setting('t.turn')::uuid, false);
select tests.as_uid(tests.uid_of(tests.pid('Chloé'))); select public.vote_challenge(current_setting('t.turn')::uuid, false);
select tests.ok((select outcome from public.turn_results where turn_id = current_setting('t.turn')::uuid) = 'rejected'
            and (select score from public.players where id = tests.pid('Bob')) = current_setting('t.before')::int, 'majorité contre : défi refusé, 0 point (jamais négatif)');
-- Sans vote avant la fin du délai : accordé par défaut
select tests.force('challenge', 'individual', false, 'Chloé');
select set_config('t.turn', (tests.turn()).id::text, false);
select set_config('t.before', (select score from public.players where id = tests.pid('Chloé'))::text, false);
select tests.act(tests.pid('Chloé'), 'validate');
select tests.as_uid(current_setting('t.alice')::uuid);
select tests.ok(public.resolve_timeout(tests.room()) = false, 'avant la fin du vote : rien ne se passe');
update public.turns set confirm_ends_at = now() - interval '1 second' where id = current_setting('t.turn')::uuid;
select tests.ok(public.resolve_timeout(tests.room()), 'fin du délai de vote');
select tests.ok((select score from public.players where id = tests.pid('Chloé')) = current_setting('t.before')::int + 3, 'sans majorité contre : défi accordé, +3');

-- Défi collectif : pas de vote, chacun valide sa participation
select tests.force('challenge', 'collective', false, null);
select set_config('t.turn', (tests.turn()).id::text, false);
select set_config('t.scores', (select sum(score) from public.players where room_id = tests.room())::text, false);
select tests.act(tests.pid('Alice'), 'validate');
select tests.ok((select status from public.turns where id = current_setting('t.turn')::uuid) = 'active', 'défi collectif : pas de vote, les autres peuvent encore valider');
select tests.act(tests.pid('Bob'), 'validate');
select tests.act(tests.pid('Chloé'), 'validate');
select tests.ok((select sum(score) from public.players where room_id = tests.room()) = current_setting('t.scores')::int + 9, 'défi collectif : +3 pour chacun');

\echo '── 9. Temps écoulé'
select tests.force('question', 'individual', false, 'Alice');
select set_config('t.turn', (tests.turn()).id::text, false);
select set_config('t.jokers', (select jokers_left from public.players where id = tests.pid('Alice'))::text, false);
select tests.as_uid(current_setting('t.bob')::uuid);
select tests.ok(public.resolve_timeout(tests.room()) = false, 'chrono pas fini : aucun effet');
update public.turns set ends_at = now() - interval '2 seconds' where id = current_setting('t.turn')::uuid;
select tests.fails($$ select tests.act(tests.pid('Alice'), 'validate') $$, 'TURN_OVER', 'trop tard pour répondre');
select tests.as_uid(current_setting('t.bob')::uuid);
select tests.ok(public.resolve_timeout(tests.room()), 'n''importe quel joueur déclenche la fin du chrono');
select tests.ok(public.resolve_timeout(tests.room()) = false, 'deuxième appel sans effet (idempotent)');
select tests.ok((select outcome from public.turn_results where turn_id = current_setting('t.turn')::uuid) = 'timeout'
            and (select jokers_left from public.players where id = tests.pid('Alice')) = current_setting('t.jokers')::int, 'temps écoulé : 0 point, joker conservé');

\echo '── 10. Un joueur part pendant son tour'
select tests.force('question', 'individual', false, 'Chloé');
select set_config('t.turn', (tests.turn()).id::text, false);
select tests.as_uid(current_setting('t.alice')::uuid);
select public.kick_player(tests.room(), tests.pid('Chloé'));
select tests.ok((select status from public.turns where id = current_setting('t.turn')::uuid) = 'resolved', 'joueur expulsé : son tour est clos, la partie continue');
select tests.ok(not exists (select 1 from public.turn_results tr join public.turns t on t.id = tr.turn_id where t.room_id = tests.room() and t.status = 'active' and tr.player_id = tests.pid('Chloé')), 'Chloé n''est plus désignée');

\echo '── 11. Partie jouée jusqu''au bout (désignation, fins de niveau, fin de partie)'
select tests.as_uid(current_setting('t.dan')::uuid);
select tests.fails(format($$ select public.join_room(%L, 'Dan', 'zeste', true) $$, current_setting('t.code')), 'GAME_STARTED', 'pas d''entrée en cours de partie (D-P7)');
do $$
declare
  guard int := 0;
  p uuid;
  st text;
  t public.turns;
begin
  loop
    guard := guard + 1;
    exit when guard > 200;
    select status::text into st from public.rooms where id = tests.room();
    exit when st = 'finished';
    if st = 'level_transition' then
      for p in select id from public.players where room_id = tests.room() and status = 'connected' loop
        perform tests.as_uid(tests.uid_of(p));
        perform public.validate_level(tests.room());
      end loop;
      continue;
    end if;
    perform tests.go();
    t := tests.turn();
    if t.status = 'confirming' then
      update public.turns set confirm_ends_at = now() - interval '1 second' where id = t.id;
      perform public.resolve_timeout(tests.room());
      continue;
    end if;
    foreach p in array tests.pending() loop
      perform tests.auto(p);
    end loop;
  end loop;
  if guard > 200 then raise exception 'ÉCHEC : la partie ne se termine pas'; end if;
end $$;
select tests.ok((select status::text from public.rooms where id = tests.room()) = 'finished', 'la partie va jusqu''à l''écran final');
select tests.ok((select count(*) from public.turns where room_id = tests.room() and status <> 'resolved') = 0, 'toutes les cartes ont été jouées');
select tests.ok((select sum(score) from public.players where room_id = tests.room()) = (select sum(tr.points) from public.turn_results tr join public.turns t on t.id = tr.turn_id where t.room_id = tests.room()), 'scores = somme exacte des points attribués');
select tests.ok(not exists (select 1 from public.players where room_id = tests.room() and score < 0), 'jamais de score négatif');
select tests.ok((select max(times_designated) - min(times_designated) from public.players where room_id = tests.room() and status = 'connected') <= 2, 'désignation équilibrée entre les joueurs restants');
select tests.as_uid(current_setting('t.alice')::uuid);
select tests.ok(public.get_room_snapshot(tests.room()) -> 'room' ->> 'status' = 'finished', 'les joueurs voient la fin de partie');

\echo '── 12. Fin de niveau : seuls les joueurs connectés comptent (D-G8)'
select tests.as_uid(current_setting('t.alice')::uuid);
select set_config('t.room', public.create_room('Alice2', 'praline', true) ->> 'room_id', false);
select set_config('t.code', (select code from public.rooms where id = tests.room()), false);
select public.update_settings(tests.room(), '{"timer_seconds":0,"max_level":3,"surprises":false}');
select tests.as_uid(current_setting('t.bob')::uuid);   select public.join_room(current_setting('t.code'), 'Bob', 'orage', true); select public.set_ready(tests.room(), true);
select tests.as_uid(current_setting('t.dan')::uuid);   select public.join_room(current_setting('t.code'), 'Dan', 'zeste', true); select public.set_ready(tests.room(), true);
select tests.as_uid(current_setting('t.alice')::uuid); select public.set_ready(tests.room(), true); select public.start_game(tests.room());
select tests.ok((tests.turn()).ends_at is null, 'réglage « sans chrono » : pas de fin de temps');
do $$
declare p uuid; i int := 0;
begin
  while (select status::text from public.rooms where id = tests.room()) = 'playing' and i < 40 loop
    i := i + 1;
    perform tests.go();
    if (tests.turn()).status = 'confirming' then
      update public.turns set confirm_ends_at = now() - interval '1 second' where id = (tests.turn()).id;
      perform public.resolve_timeout(tests.room());
      continue;
    end if;
    foreach p in array tests.pending() loop perform tests.auto(p); end loop;
  end loop;
end $$;
select tests.ok((select status::text from public.rooms where id = tests.room()) = 'level_transition', 'fin du niveau 1 : transition');
select tests.as_uid(current_setting('t.alice')::uuid); select public.validate_level(tests.room());
select tests.as_uid(current_setting('t.bob')::uuid);   select public.validate_level(tests.room());
select tests.ok((select status::text from public.rooms where id = tests.room()) = 'level_transition', 'Dan n''a pas validé : on attend');
update public.players set status = 'absent' where id = tests.pid('Dan');
select tests.ok((select status::text from public.rooms where id = tests.room()) = 'playing' and (select current_level from public.rooms where id = tests.room()) = 2, 'Dan absent : le niveau 2 démarre sans lui');
select tests.ok(not exists (select 1 from public.turn_results where turn_id = (tests.turn()).id and player_id = tests.pid('Dan')), 'un joueur absent n''est pas désigné');

\echo '── 13. Maintenance : chrono échu sans personne pour le déclencher'
update public.players set status = 'connected', last_seen_at = now() where id = tests.pid('Dan');
select public.update_settings(tests.room(), '{"timer_seconds":30,"max_level":3,"surprises":false}') where false;
update public.turns set ends_at = now() - interval '10 seconds', started_at = now() - interval '40 seconds' where id = (tests.turn()).id;
select set_config('t.turn', (tests.turn()).id::text, false);
select (private.sweep_all() ->> 'expired')::int as expired;
select tests.ok((select status from public.turns where id = current_setting('t.turn')::uuid) = 'resolved', 'la tâche planifiée clôt les chronos oubliés');

\echo '══ Tous les tests SQL de la Phase 5a sont passés.'
