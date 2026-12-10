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
