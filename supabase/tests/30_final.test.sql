-- ════════════════════════════════════════════════════════════════════════════
-- Tests Phase 5b : effets des surprises, vote du clown, badges, départage, rejouer.
-- (réutilise les outils de 20_game.test.sql)
-- ════════════════════════════════════════════════════════════════════════════
\set ON_ERROR_STOP 1
set client_min_messages = notice;
delete from public.rooms; delete from realtime.messages; delete from auth.users;

-- Tour courant transformé en carte surprise d'un effet donné
create or replace function tests.surprise(p_effect text, p_format text, p_target text) returns void language plpgsql as $$
begin
  perform tests.force('surprise', p_format, false, p_target);
  update public.turns set effect = jsonb_build_object('type', p_effect), points = case when p_effect = 'vote' then 3 else 2 end,
         partner_player_id = null
   where id = (tests.turn()).id;
end $$;
create or replace function tests.vote(p_voter text, p_target text) returns void language plpgsql as $$
begin perform tests.as_uid(tests.uid_of(tests.pid(p_voter))); perform public.submit_action((tests.turn()).id, 'vote', tests.pid(p_target)); end $$;
create or replace function tests.score(p text) returns int language sql as $$ select score from public.players where id = tests.pid(p) $$;
create or replace function tests.scores() returns text language sql as $$
  select string_agg(nickname || '=' || score, ' ' order by seat) from public.players where room_id = tests.room() $$;
create or replace function tests.setup3(p_max int) returns void language plpgsql as $$
begin
  perform tests.as_uid(current_setting('t.alice')::uuid);
  perform set_config('t.room', public.create_room('Alice', 'praline', true) ->> 'room_id', false);
  perform set_config('t.code', (select code from public.rooms where id = tests.room()), false);
  perform public.update_settings(tests.room(), jsonb_build_object('timer_seconds', 30, 'max_level', p_max, 'surprises', true));
  perform tests.as_uid(current_setting('t.bob')::uuid);   perform public.join_room(current_setting('t.code'), 'Bob', 'orage', true);   perform public.set_ready(tests.room(), true);
  perform tests.as_uid(current_setting('t.chloe')::uuid); perform public.join_room(current_setting('t.code'), 'Chloé', 'figue', true); perform public.set_ready(tests.room(), true);
  perform tests.as_uid(current_setting('t.alice')::uuid); perform public.set_ready(tests.room(), true); perform public.start_game(tests.room());
end $$;
-- Joue toutes les cartes restantes en validant (votes : pour le joueur suivant ; échanges : avec le joueur suivant)
create or replace function tests.play_to_end() returns void language plpgsql as $$
declare guard int := 0; p uuid; t public.turns; nxt uuid;
begin
  loop
    guard := guard + 1;
    exit when guard > 300 or (select status::text from public.rooms where id = tests.room()) not in ('playing', 'level_transition');
    if (select status::text from public.rooms where id = tests.room()) = 'level_transition' then
      for p in select id from public.players where room_id = tests.room() and status = 'connected' loop
        perform tests.as_uid(tests.uid_of(p)); perform public.validate_level(tests.room());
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
      select id into nxt from public.players where room_id = tests.room() and status = 'connected' and id <> p order by seat limit 1;
      perform tests.as_uid(tests.uid_of(p));
      if t.effect ->> 'type' = 'vote' then perform public.submit_action(t.id, 'vote', nxt);
      elsif t.effect ->> 'type' = 'swap' and t.partner_player_id is null then perform public.submit_action(t.id, 'choose', nxt);
      else perform public.submit_action(t.id, 'validate');
      end if;
    end loop;
  end loop;
  if guard > 300 then raise exception 'ÉCHEC : la partie ne se termine pas'; end if;
end $$;

select set_config('t.alice', tests.new_user()::text, false),
       set_config('t.bob', tests.new_user()::text, false),
       set_config('t.chloe', tests.new_user()::text, false),
       set_config('t.dan', tests.new_user()::text, false);
select tests.setup3(3);

\echo '── 1. Vote de la mascotte'
select tests.surprise('vote', 'collective', null);
select tests.fails($$ select tests.act(tests.pid('Alice'), 'validate') $$, 'MUST_VOTE', 'sur une carte vote, on vote');
select tests.fails($$ select tests.vote('Alice', 'Alice') $$, 'INVALID_TARGET', 'on ne vote pas pour soi');
select tests.vote('Alice', 'Bob'); select tests.vote('Bob', 'Chloé'); select tests.vote('Chloé', 'Bob');
select tests.ok(tests.score('Bob') = 3 and tests.score('Alice') = 0 and tests.score('Chloé') = 0, 'le plus désigné gagne +3 (' || tests.scores() || ')');
select tests.surprise('vote', 'collective', null);
select tests.vote('Alice', 'Bob'); select tests.vote('Bob', 'Chloé'); select tests.vote('Chloé', 'Alice');
select tests.ok(tests.score('Bob') = 6 and tests.score('Alice') = 3 and tests.score('Chloé') = 3, 'égalité de votes : tous les ex æquo gagnent (' || tests.scores() || ')');

\echo '── 2. Tous ensemble'
select tests.surprise('together', 'collective', null);
select set_config('t.turn', (tests.turn()).id::text, false);
select tests.act(tests.pid('Alice'), 'validate'); select tests.act(tests.pid('Bob'), 'validate');
select tests.ok(tests.score('Alice') = 3, 'pas de points tant que tout le monde n''a pas joué');
select tests.act(tests.pid('Chloé'), 'validate');
select tests.ok(tests.score('Alice') = 5 and tests.score('Bob') = 8 and tests.score('Chloé') = 5, 'tout le monde a joué le jeu : +2 chacun (' || tests.scores() || ')');
select tests.surprise('together', 'collective', null);
select tests.act(tests.pid('Alice'), 'validate'); select tests.act(tests.pid('Bob'), 'validate'); select tests.act(tests.pid('Chloé'), 'joker');
select tests.ok(tests.score('Alice') = 5 and tests.score('Bob') = 8, 'un joueur se défile : personne ne gagne (' || tests.scores() || ')');

\echo '── 3. Échange de rôle'
select tests.surprise('swap', 'individual', 'Alice');
select tests.fails($$ select tests.act(tests.pid('Alice'), 'validate') $$, 'MUST_CHOOSE', 'il faut choisir à qui poser la question');
select tests.fails($$ select tests.as_uid(tests.uid_of(tests.pid('Alice'))); select public.submit_action((tests.turn()).id, 'choose', tests.pid('Alice')) $$, 'INVALID_TARGET', 'pas soi-même');
select tests.as_uid(tests.uid_of(tests.pid('Alice')));
select public.submit_action((tests.turn()).id, 'choose', tests.pid('Bob'));
select tests.ok((tests.turn()).partner_player_id = tests.pid('Bob') and (tests.turn()).status = 'active', 'Bob doit répondre à la question d''Alice');
select tests.fails($$ select tests.act(tests.pid('Chloé'), 'validate') $$, 'NOT_YOUR_TURN', 'Chloé n''est pas concernée');
select tests.act(tests.pid('Bob'), 'validate');
select tests.ok(tests.score('Alice') = 7 and tests.score('Bob') = 10, 'Bob répond : +2 pour les deux (' || tests.scores() || ')');
select tests.surprise('swap', 'individual', 'Chloé');
select tests.as_uid(tests.uid_of(tests.pid('Chloé')));
select public.submit_action((tests.turn()).id, 'choose', tests.pid('Alice'));
select tests.act(tests.pid('Alice'), 'refuse');
select tests.ok(tests.score('Chloé') = 5 and tests.score('Alice') = 7, 'le partenaire peut toujours passer : 0 pour les deux, sans pénalité');

\echo '── 4. Double ou rien… sans rien'
select tests.surprise('double', 'individual', 'Chloé');
select tests.act(tests.pid('Chloé'), 'validate');
select tests.ok(tests.score('Chloé') = 7, 'carte double acceptée : +2');
select tests.force('question', 'individual', false, 'Chloé');
select tests.act(tests.pid('Chloé'), 'validate');
select tests.ok(tests.score('Chloé') = 11, 'carte suivante réussie : points doublés (+4)');
select tests.force('question', 'individual', false, 'Chloé');
select tests.act(tests.pid('Chloé'), 'validate');
select tests.ok(tests.score('Chloé') = 13, 'le bonus ne sert qu''une fois (+2)');
select tests.surprise('double', 'individual', 'Bob');
select tests.act(tests.pid('Bob'), 'validate');
select tests.force('question', 'individual', true, 'Bob');
select tests.act(tests.pid('Bob'), 'refuse');
select tests.ok((select (stats ->> 'double')::boolean from public.players where id = tests.pid('Bob')), 'un refus ne consomme pas le double (aucune pénalité)');

\echo '── 5. Fin de partie : vote du clown, badges, verdict'
select tests.play_to_end();
select tests.as_uid(current_setting('t.alice')::uuid);
select tests.ok((public.get_room_snapshot(tests.room()) -> 'game' -> 'final' ->> 'vote_open')::boolean, 'la partie finie ouvre le vote du clown');
select tests.ok(not (public.get_room_snapshot(tests.room()) -> 'game' -> 'final' ->> 'results_ready')::boolean, 'pas de verdict avant le vote');
select tests.fails($$ select public.final_vote(tests.room(), 'clown', tests.pid('Alice')) $$, 'CANNOT_VOTE_SELF', 'on ne se désigne pas clown soi-même');
select tests.fails($$ select public.replay_room(tests.room()) $$, 'GAME_NOT_FINISHED', 'pas de nouvelle partie avant le verdict');
select public.final_vote(tests.room(), 'clown', tests.pid('Chloé'));
select tests.as_uid(current_setting('t.bob')::uuid);   select public.final_vote(tests.room(), 'clown', tests.pid('Chloé'));
select tests.as_uid(current_setting('t.chloe')::uuid); select public.final_vote(tests.room(), 'clown', tests.pid('Bob'));
select tests.ok((select results_ready or status = 'tiebreak' from public.rooms where id = tests.room()), 'tout le monde a voté : verdict sans attendre');
select tests.ok(exists (select 1 from public.player_badges where room_id = tests.room() and player_id = tests.pid('Chloé') and code = 'clown' and bonus = 3), 'Chloé, la plus désignée, reçoit « Clown officiel » (+3)');
select tests.ok(not exists (select 1 from public.player_badges where room_id = tests.room() and player_id = tests.pid('Bob') and code = 'clown'), 'Bob, moins désigné, ne l''a pas');
select tests.ok(not exists (select 1 from private.totals(tests.room()) t where t.total <> t.base + t.bonus), 'total = points + bonus des badges');
select tests.ok((select count(*) from public.player_badges where room_id = tests.room() and code = 'sans_faute') = 3, '« Sans faute » : personne n''a laissé filer le chrono');
select tests.ok(not exists (select 1 from public.player_badges where room_id = tests.room() and code = 'roi' and bonus <> 0), '« Roi/Reine du jeu » est honorifique, sans bonus (D-G7)');
select tests.ok(not exists (select player_id, code from public.player_badges where room_id = tests.room() group by player_id, code, game_number having count(*) > 1), 'un même badge une seule fois par joueur et par partie');
-- S'il y a un départage, on le laisse expirer : égalité persistante = rang partagé
update public.rooms set tiebreak_ends_at = now() - interval '1 second' where id = tests.room() and status = 'tiebreak';
select tests.as_uid(current_setting('t.alice')::uuid); select public.resolve_timeout(tests.room());
select tests.ok((select status::text = 'finished' and results_ready from public.rooms where id = tests.room()), 'verdict disponible');
select tests.ok(exists (select 1 from public.player_badges b join private.totals(tests.room()) t on t.player_id = b.player_id where b.room_id = tests.room() and b.code = 'roi' and t.total = (select max(total) from private.totals(tests.room()))), 'la couronne revient au meilleur total');

\echo '── 6. Rejouer'
select tests.as_uid(current_setting('t.bob')::uuid);
select tests.fails($$ select public.replay_room(tests.room()) $$, 'NOT_HOST', 'seul l''hôte relance');
select tests.as_uid(current_setting('t.alice')::uuid);
select public.replay_room(tests.room());
select tests.ok((select status::text = 'lobby' and game_number = 2 from public.rooms where id = tests.room()), 'retour en salle d''attente, partie n°2');
select tests.ok(not exists (select 1 from public.players where room_id = tests.room() and (score <> 0 or jokers_left <> 2 or is_ready or stats <> '{}'::jsonb)), 'scores, jokers, « prêt » et bonus remis à zéro');
select tests.ok(jsonb_array_length(public.get_room_snapshot(tests.room()) -> 'players') = 3, 'mêmes joueurs');
select tests.as_uid(current_setting('t.bob')::uuid);   select public.set_ready(tests.room(), true);
select tests.as_uid(current_setting('t.chloe')::uuid); select public.set_ready(tests.room(), true);
select tests.as_uid(current_setting('t.alice')::uuid); select public.set_ready(tests.room(), true); select public.start_game(tests.room());
select tests.ok(not exists (select 1 from public.turns a join public.turns b on b.card_id = a.card_id and b.room_id = a.room_id
                           where a.room_id = tests.room() and a.game_number = 1 and b.game_number = 2), 'nouvelles cartes : aucune carte de la partie 1 ne revient');
select tests.ok((public.get_room_snapshot(tests.room()) -> 'game' -> 'final') = 'null'::jsonb, 'les badges de la partie 1 ne s''affichent pas dans la partie 2');

\echo '── 7. Départage arbitré'
select tests.setup3(3);
-- Fin de partie forcée sans aucune carte jouée (aucun badge possible), scores choisis : Alice et Bob à égalité
update public.players set score = case nickname when 'Alice' then 10 when 'Bob' then 10 else 4 end where room_id = tests.room();
update public.turns set status = 'resolved' where room_id = tests.room();
delete from public.turn_results where turn_id in (select id from public.turns where room_id = tests.room());
update public.rooms set status = 'finished', current_turn_id = null, finished_at = now(), final_vote_ends_at = now() + interval '25 seconds', results_ready = false where id = tests.room();
select tests.as_uid(current_setting('t.alice')::uuid); select public.final_vote(tests.room(), 'clown', tests.pid('Chloé'));
select tests.as_uid(current_setting('t.bob')::uuid);   select public.final_vote(tests.room(), 'clown', tests.pid('Alice'));
select tests.as_uid(current_setting('t.chloe')::uuid); select public.final_vote(tests.room(), 'clown', tests.pid('Bob'));
-- Clown : 1 voix chacun → tous ex æquo → +3 chacun, l'égalité Alice/Bob demeure
select tests.ok((select status::text from public.rooms where id = tests.room()) = 'tiebreak', 'égalité en tête : mini-défi de départage');
select tests.ok((public.get_room_snapshot(tests.room()) -> 'game' -> 'final' -> 'tiebreak' ->> 'text') is not null, 'la carte de départage est affichée');
select tests.as_uid(current_setting('t.alice')::uuid);
select tests.fails($$ select public.final_vote(tests.room(), 'tiebreak', tests.pid('Bob')) $$, 'CANNOT_VOTE_SELF', 'les ex æquo n''arbitrent pas');
select tests.as_uid(current_setting('t.chloe')::uuid);
select tests.fails($$ select public.final_vote(tests.room(), 'tiebreak', tests.pid('Chloé')) $$, 'INVALID_TARGET', 'on vote pour un des ex æquo');
select public.final_vote(tests.room(), 'tiebreak', tests.pid('Bob'));
select tests.ok((select status::text = 'finished' and results_ready and tiebreak_winner_id = tests.pid('Bob') from public.rooms where id = tests.room()), 'l''arbitre a voté : Bob remporte le départage');
select tests.ok((select array_agg(player_id) from public.player_badges where room_id = tests.room() and code = 'roi') = array[tests.pid('Bob')], 'seul Bob est couronné');

\echo '── 8. Égalité sans arbitre (2 joueurs) : rang partagé'
select tests.as_uid(current_setting('t.alice')::uuid);
select set_config('t.room', public.create_room('Alice', 'praline', true) ->> 'room_id', false);
select set_config('t.code', (select code from public.rooms where id = tests.room()), false);
select tests.as_uid(current_setting('t.bob')::uuid); select public.join_room(current_setting('t.code'), 'Bob', 'orage', true); select public.set_ready(tests.room(), true);
select tests.as_uid(current_setting('t.alice')::uuid); select public.set_ready(tests.room(), true); select public.start_game(tests.room());
update public.turns set status = 'resolved' where room_id = tests.room();
delete from public.turn_results where turn_id in (select id from public.turns where room_id = tests.room());
update public.players set score = 7 where room_id = tests.room();
update public.rooms set status = 'finished', current_turn_id = null, finished_at = now(), final_vote_ends_at = now() - interval '1 second', results_ready = false where id = tests.room();
select public.resolve_timeout(tests.room());
select tests.ok((select status::text = 'finished' and results_ready from public.rooms where id = tests.room()), 'vote du clown expiré sans votes : verdict quand même');
select tests.ok((select count(*) from public.player_badges where room_id = tests.room() and code = 'roi') = 2, 'personne pour arbitrer : couronne partagée');

\echo '══ Tous les tests SQL de la Phase 5b sont passés.'
