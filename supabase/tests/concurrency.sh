#!/usr/bin/env bash
# Concurrence : 2 joueurs (puis 6) tentent de prendre la dernière place en même temps.
# Attendu : une seule réussite, les autres reçoivent ROOM_FULL ; jamais 5 joueurs.
# Usage (après run.sh) : PGHOST=/tmp PGPORT=54329 PGUSER=postgres bash supabase/tests/concurrency.sh
set -uo pipefail
DB=innocence_test_run
q() { psql -d $DB -tAq -v ON_ERROR_STOP=1 -c "$1"; }

for round in 1 2 3 4 5; do
  q "delete from public.rooms" >/dev/null
  HOST=$(q "select tests.new_user()")
  ROOM=$(psql -d $DB -tAq -c "select tests.login('$HOST'); select public.create_room('Hôte', 'praline', true) ->> 'code';" | tail -1)
  for n in 2 3; do
    U=$(q "select tests.new_user()")
    psql -d $DB -tAq -c "select tests.login('$U'); select public.join_room('$ROOM', 'Joueur$n', 'orage', true);" >/dev/null
  done
  # 6 candidats simultanés pour 1 place : chacun garde sa transaction ouverte 0,3 s après l'appel
  for n in 1 2 3 4 5 6; do
    U=$(q "select tests.new_user()")
    ( psql -d $DB -tAq -v ON_ERROR_STOP=1 \
        -c "begin; select tests.login('$U'); select public.join_room('$ROOM', 'Candidat$n', 'figue', true); select pg_sleep(0.3); commit;" \
        >/tmp/join_$n.out 2>&1 && echo OK || echo REFUS ) > /tmp/join_$n.res &
  done
  wait
  OK=$(cat /tmp/join_*.res | grep -c OK); FULL=$(grep -l ROOM_FULL /tmp/join_*.out | wc -l)
  ACTIVE=$(q "select count(*) from public.players p join public.rooms r on r.id = p.room_id where r.code = '$ROOM' and p.status in ('connected','disconnected','absent')")
  SEATS=$(q "select count(distinct seat) from public.players p join public.rooms r on r.id = p.room_id where r.code = '$ROOM' and p.status in ('connected','disconnected','absent')")
  echo "Tour $round : $OK réussite(s), $FULL refus ROOM_FULL, $ACTIVE joueurs actifs, $SEATS sièges distincts"
  [ "$OK" = 1 ] && [ "$FULL" = 5 ] && [ "$ACTIVE" = 4 ] && [ "$SEATS" = 4 ] || { echo "ÉCHEC concurrence"; cat /tmp/join_*.out; exit 1; }
  rm -f /tmp/join_*
done
echo "══ Concurrence : OK (5 tours, 6 candidats simultanés pour 1 place)"

# ─── Phase 5a : 4 validations simultanées sur une carte collective + fin du chrono en même temps ───
for round in 1 2 3 4 5; do
  q "delete from public.rooms" >/dev/null
  U1=$(q "select tests.new_user()"); U2=$(q "select tests.new_user()"); U3=$(q "select tests.new_user()"); U4=$(q "select tests.new_user()")
  CODE=$(psql -d $DB -tAq -c "select tests.login('$U1'); select public.create_room('Hôte', 'praline', true) ->> 'code';" | tail -1)
  ROOM=$(q "select id from public.rooms where code = '$CODE'")
  for U in $U2 $U3 $U4; do psql -d $DB -tAq -c "select tests.login('$U'); select public.join_room('$CODE', 'J'||substr('$U',1,4), 'orage', true); select public.set_ready('$ROOM', true);" >/dev/null; done
  psql -d $DB -tAq -c "select tests.login('$U1'); select public.set_ready('$ROOM', true); select public.start_game('$ROOM');" >/dev/null
  # Carte courante transformée en question collective révélée, chrono qui expire dans 0,15 s
  q "with t as (select current_turn_id id from public.rooms where id = '$ROOM')
     update public.turns set kind = 'question', format = 'collective', points = 2, effect = null, started_at = now() - interval '1 second', ends_at = now() + interval '0.15 second' where id = (select id from t);
     delete from public.turn_results where turn_id = (select current_turn_id from public.rooms where id = '$ROOM');
     insert into public.turn_results (turn_id, player_id) select (select current_turn_id from public.rooms where id = '$ROOM'), id from public.players where room_id = '$ROOM';" >/dev/null
  TURN=$(q "select current_turn_id from public.rooms where id = '$ROOM'")
  for U in $U1 $U2 $U3 $U4; do
    ( psql -d $DB -tAq -c "begin; select tests.login('$U'); select public.submit_action('$TURN', 'validate'); select pg_sleep(0.1); commit;" >/dev/null 2>&1 ) &
  done
  ( sleep 0.15; psql -d $DB -tAq -c "select tests.login('$U2'); select public.resolve_timeout('$ROOM');" >/dev/null 2>&1 ) &
  wait
  STATE=$(q "select string_agg(outcome, ',' order by outcome) from public.turn_results where turn_id = '$TURN'")
  SCORE=$(q "select sum(score) from public.players where room_id = '$ROOM'")
  ACTIVE=$(q "select count(*) from public.turns where room_id = '$ROOM' and status in ('active','confirming')")
  STARTED=$(q "select count(*) from public.turns where room_id = '$ROOM' and status <> 'pending'")
  echo "Tour $round : résultats [$STATE], points distribués $SCORE, tours actifs $ACTIVE, tours démarrés $STARTED"
  # Chaque joueur a un seul résultat (validé ou temps écoulé), points = 2 × validations, un seul tour suivant lancé
  N_OK=$(echo "$STATE" | tr ',' '\n' | grep -c success)
  [ "$(echo "$STATE" | tr ',' '\n' | grep -c -v -E '^(success|timeout)$')" = 0 ] && [ "$SCORE" = "$((N_OK * 2))" ] && [ "$ACTIVE" = 1 ] && [ "$STARTED" = 2 ] || { echo "ÉCHEC concurrence de jeu"; exit 1; }
done
echo "══ Concurrence du moteur : OK (5 tours, 4 validations + fin de chrono simultanées)"
