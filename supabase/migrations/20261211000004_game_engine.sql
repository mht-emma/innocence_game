-- ════════════════════════════════════════════════════════════════════════════
-- INNOCENCE — Migration 4 : moteur de jeu (Phase 5a)
-- Lancement, tirage des cartes, tours, désignation équilibrée, chrono, actions
-- (valider / joker / refuser), confirmation des défis, points, fins de niveau, fin de partie.
-- Règles : docs/GAME_RULES.md. Le serveur fait autorité ; les navigateurs n'envoient que des intentions.
-- Aucune colonne ne contient de réponse : seulement des résultats (réussi, joker, refus, temps écoulé).
-- Ré-exécutable.
-- ════════════════════════════════════════════════════════════════════════════

-- ─── Tables ────────────────────────────────────────────────────────────────
create table if not exists public.turns (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  game_number integer not null,
  level smallint not null check (level between 1 and 5),
  turn_index smallint not null check (turn_index between 1 and 10),
  card_id text not null references public.cards (id),
  kind text not null,
  format text not null,
  is_personal boolean not null,
  points smallint not null,
  effect jsonb,
  card_text text,                      -- copié au démarrage du tour seulement
  designated_player_id uuid references public.players (id) on delete set null,
  passed_from_player_id uuid references public.players (id) on delete set null,
  status text not null default 'pending' check (status in ('pending', 'active', 'confirming', 'resolved')),
  started_at timestamptz,              -- révélation de la carte (peut être légèrement dans le futur)
  ends_at timestamptz,                 -- fin du chrono (null = sans chrono)
  confirm_ends_at timestamptz,         -- fin du vote de confirmation d'un défi
  resolved_at timestamptz,
  unique (room_id, game_number, level, turn_index)
);
create index if not exists turns_active on public.turns (status) where status in ('active', 'confirming');

create table if not exists public.turn_results (
  turn_id uuid not null references public.turns (id) on delete cascade,
  player_id uuid not null references public.players (id) on delete cascade,
  outcome text not null default 'pending' check (outcome in ('pending', 'claimed', 'success', 'rejected', 'joker', 'refusal', 'timeout')),
  points smallint not null default 0 check (points >= 0),
  acted_at timestamptz,
  primary key (turn_id, player_id)
);

create table if not exists public.challenge_votes (
  turn_id uuid not null references public.turns (id) on delete cascade,
  voter_id uuid not null references public.players (id) on delete cascade,
  approved boolean not null,
  voted_at timestamptz not null default now(),
  primary key (turn_id, voter_id)
);

create table if not exists public.level_validations (
  room_id uuid not null references public.rooms (id) on delete cascade,
  game_number integer not null,
  level smallint not null,
  player_id uuid not null references public.players (id) on delete cascade,
  validated_at timestamptz not null default now(),
  primary key (room_id, game_number, level, player_id)
);

alter table public.rooms add column if not exists current_turn_id uuid references public.turns (id) on delete set null;

alter table public.turns enable row level security;
alter table public.turn_results enable row level security;
alter table public.challenge_votes enable row level security;
alter table public.level_validations enable row level security;
revoke all on public.turns, public.turn_results, public.challenge_votes, public.level_validations from public, anon, authenticated;

-- ─── Réglages du rythme ────────────────────────────────────────────────────
create or replace function private.reveal_delay(p_turn_index int) returns interval
language sql immutable set search_path = '' as $$
  -- Intro du niveau avant la 1re carte ; courte respiration entre deux cartes
  select case when p_turn_index = 1 then interval '4.5 seconds' else interval '1.5 seconds' end
$$;
create or replace function private.confirm_window() returns interval
language sql immutable set search_path = '' as $$ select interval '12 seconds' $$;

-- ─── Tirage d'une partie (même algorithme que src/lib/deck.ts) ─────────────
-- Par niveau : 7 questions et 3 défis ; 1 à 2 surprises remplacent des questions,
-- jamais en 1re position ni consécutives. Les cartes déjà vues passent en dernier.
create or replace function private.build_deck(p_max_level int, p_surprises boolean, p_seen text[])
returns table (level smallint, turn_index smallint, card_id text)
language plpgsql volatile set search_path = '' as $$
declare
  lvl int;
  wanted int;
  p1 int; p2 int;
  positions int[];
  base text[];
  surprises text[];
  seq text[];
  b int; s int;
begin
  for lvl in 1..p_max_level loop
    wanted := case when p_surprises then 1 + (random() < 0.5)::int else 0 end;
    positions := '{}';
    if wanted >= 1 then
      p1 := 2 + floor(random() * 9)::int;                       -- 2..10
      positions := array[p1];
      if wanted = 2 then
        select x into p2 from generate_series(2, 10) x where abs(x - p1) > 1 order by random() limit 1;
        if p2 is not null then positions := array[least(p1, p2), greatest(p1, p2)]; end if;
      end if;
    end if;
    wanted := coalesce(array_length(positions, 1), 0);

    select array_agg(id order by r) into base from (
      (select c.id, random() as r from public.cards c
        where c.active and c.level = lvl and c.kind = 'question'
        order by (c.id = any(coalesce(p_seen, '{}'))), random() limit 7 - wanted)
      union all
      (select c.id, random() from public.cards c
        where c.active and c.level = lvl and c.kind = 'challenge'
        order by (c.id = any(coalesce(p_seen, '{}'))), random() limit 3)
    ) q;
    select coalesce(array_agg(id), '{}') into surprises from (
      select c.id from public.cards c
       where c.active and c.level = lvl and c.kind = 'surprise'
       order by (c.id = any(coalesce(p_seen, '{}'))), random() limit wanted
    ) q;

    seq := '{}'; b := 1; s := 1;
    for i in 1..10 loop
      if s <= coalesce(array_length(surprises, 1), 0) and positions[s] = i then
        seq := seq || surprises[s]; s := s + 1;
      else
        seq := seq || base[b]; b := b + 1;
      end if;
    end loop;

    for i in 1..10 loop
      level := lvl; turn_index := i; card_id := seq[i];
      return next;
    end loop;
  end loop;
end $$;

-- ─── Désignation équilibrée (GAME_RULES §6) ────────────────────────────────
create or replace function private.pick_player(p_room_id uuid, p_exclude uuid[], p_avoid uuid) returns uuid
language plpgsql volatile set search_path = '' as $$
declare v uuid;
begin
  select id into v from public.players
   where room_id = p_room_id and status = 'connected' and not (id = any(coalesce(p_exclude, '{}')))
   order by times_designated, (id = p_avoid), random()
   limit 1;
  return v;
end $$;

create or replace function private.turn_seconds(p_room public.rooms, p_turn public.turns) returns int
language plpgsql stable set search_path = '' as $$
declare base int := coalesce((p_room.settings ->> 'timer_seconds')::int, 30);
begin
  if p_turn.effect ? 'seconds' then return (p_turn.effect ->> 'seconds')::int; end if;
  if base = 0 then return 0; end if;
  if p_turn.kind = 'challenge' then return base * 2; end if;
  return base;
end $$;

-- Démarre un tour : révèle la carte, désigne le joueur, lance le chrono
create or replace function private.begin_turn(p_turn_id uuid) returns void
language plpgsql set search_path = '' as $$
declare
  t public.turns;
  r public.rooms;
  v_prev uuid;
  v_target uuid;
  v_secs int;
  v_start timestamptz;
begin
  select * into t from public.turns where id = p_turn_id;
  select * into r from public.rooms where id = t.room_id;
  select designated_player_id into v_prev from public.turns
   where room_id = t.room_id and game_number = t.game_number and status = 'resolved'
   order by resolved_at desc nulls last limit 1;

  v_start := now() + private.reveal_delay(t.turn_index);
  v_secs := private.turn_seconds(r, t);

  if t.format = 'collective' then
    insert into public.turn_results (turn_id, player_id)
    select t.id, p.id from public.players p where p.room_id = t.room_id and p.status = 'connected';
  else
    v_target := private.pick_player(t.room_id, '{}', v_prev);
    if v_target is not null then
      update public.players set times_designated = times_designated + 1 where id = v_target;
      insert into public.turn_results (turn_id, player_id) values (t.id, v_target);
    end if;
  end if;

  update public.turns
     set status = 'active',
         card_text = (select c.text from public.cards c where c.id = t.card_id),
         designated_player_id = v_target,
         started_at = v_start,
         ends_at = case when v_secs > 0 then v_start + make_interval(secs => v_secs) end
   where id = t.id;
  update public.rooms set current_turn_id = t.id, current_level = t.level, current_turn = t.turn_index where id = t.room_id;

  -- Personne à qui donner la carte (tout le monde est déconnecté) : tour passé
  if not exists (select 1 from public.turn_results where turn_id = t.id) then
    perform private.finish_turn(t.id);
  end if;
end $$;

-- Clôt un tour et enchaîne : tour suivant, transition de niveau ou fin de partie
create or replace function private.finish_turn(p_turn_id uuid) returns void
language plpgsql set search_path = '' as $$
declare
  t public.turns;
  v_next uuid;
  v_max int;
begin
  update public.turns set status = 'resolved', resolved_at = now() where id = p_turn_id and status <> 'resolved' returning * into t;
  if not found then return; end if;

  select id into v_next from public.turns
   where room_id = t.room_id and game_number = t.game_number and level = t.level and turn_index = t.turn_index + 1;
  if v_next is not null then
    perform private.begin_turn(v_next);
    return;
  end if;

  select max(level) into v_max from public.turns where room_id = t.room_id and game_number = t.game_number;
  if t.level >= v_max then
    update public.rooms set status = 'finished', finished_at = now(), current_turn_id = null where id = t.room_id;
  else
    update public.rooms set status = 'level_transition', current_turn_id = null where id = t.room_id;
  end if;
end $$;

-- Le tour est-il terminé (plus aucun résultat en attente) ? Si oui, on enchaîne.
create or replace function private.maybe_finish(p_turn_id uuid) returns void
language plpgsql set search_path = '' as $$
begin
  if not exists (select 1 from public.turn_results where turn_id = p_turn_id and outcome in ('pending', 'claimed'))
     and exists (select 1 from public.turns where id = p_turn_id and status = 'active') then
    perform private.finish_turn(p_turn_id);
  end if;
end $$;

-- Attribue les points d'un résultat réussi (et l'effet « joker cadeau »)
create or replace function private.award(p_turn public.turns, p_player uuid) returns void
language plpgsql set search_path = '' as $$
begin
  update public.turn_results set outcome = 'success', points = p_turn.points, acted_at = coalesce(acted_at, now())
   where turn_id = p_turn.id and player_id = p_player;
  update public.players
     set score = score + p_turn.points,
         jokers_left = case when p_turn.effect ->> 'type' = 'gift_joker' then least(2, jokers_left + 1) else jokers_left end
   where id = p_player;
end $$;

-- Dépouillement du vote de confirmation d'un défi (D-G2) : accordé sauf majorité contre
create or replace function private.settle_challenge(p_turn_id uuid) returns void
language plpgsql set search_path = '' as $$
declare
  t public.turns;
  v_target uuid;
  v_no int;
  v_voters int;
begin
  select * into t from public.turns where id = p_turn_id;
  select player_id into v_target from public.turn_results where turn_id = p_turn_id and outcome = 'claimed';
  if v_target is null then return; end if;
  select count(*) filter (where not approved) into v_no from public.challenge_votes where turn_id = p_turn_id;
  select count(*) into v_voters from public.players where room_id = t.room_id and status = 'connected' and id <> v_target;
  if v_voters > 0 and v_no * 2 > v_voters then
    update public.turn_results set outcome = 'rejected', points = 0 where turn_id = p_turn_id and player_id = v_target;
  else
    perform private.award(t, v_target);
  end if;
  update public.turns set status = 'active' where id = p_turn_id;
  perform private.maybe_finish(p_turn_id);
end $$;

-- Un joueur s'en va (départ, expulsion, absence) : ses résultats en attente sont clos
create or replace function private.release_player(p_room_id uuid, p_player_id uuid) returns void
language plpgsql set search_path = '' as $$
declare v_turn uuid;
begin
  select current_turn_id into v_turn from public.rooms where id = p_room_id;
  if v_turn is null then return; end if;
  update public.turn_results set outcome = 'timeout', acted_at = now()
   where turn_id = v_turn and player_id = p_player_id and outcome = 'pending';
  if found then perform private.maybe_finish(v_turn); end if;
end $$;

-- Délais échus (chrono, vote) pour une salle : appelé par les clients et par la maintenance
create or replace function private.expire_room(p_room_id uuid) returns boolean
language plpgsql set search_path = '' as $$
declare t public.turns;
begin
  select tt.* into t from public.turns tt join public.rooms r on r.current_turn_id = tt.id where r.id = p_room_id;
  if not found then return false; end if;
  if t.status = 'confirming' and t.confirm_ends_at <= now() then
    perform private.settle_challenge(t.id);
    return true;
  end if;
  if t.status = 'active' and t.ends_at is not null and t.ends_at <= now() then
    update public.turn_results set outcome = 'timeout', acted_at = now() where turn_id = t.id and outcome = 'pending';
    if not exists (select 1 from public.turn_results where turn_id = t.id and outcome = 'claimed') then
      perform private.finish_turn(t.id);
    end if;
    return true;
  end if;
  return false;
end $$;

-- ─── Fonctions appelables (RPC) ────────────────────────────────────────────

create or replace function public.start_game(p_room_id uuid, p_seen text[] default '{}')
returns void language plpgsql security definer set search_path = '' as $$
declare
  r public.rooms := private.lock_room(p_room_id);
  v_me public.players := private.me(p_room_id);
  v_seen text[];
  v_first uuid;
begin
  perform private.require_host(r, v_me);
  if r.status <> 'lobby' then perform private.fail('NOT_IN_LOBBY'); end if;
  if (select count(*) from public.players where room_id = p_room_id and status = 'connected') < 2 then
    perform private.fail('NOT_ENOUGH_PLAYERS');
  end if;
  if exists (select 1 from public.players where room_id = p_room_id and status = 'connected' and not is_ready) then
    perform private.fail('PLAYERS_NOT_READY');
  end if;

  -- Cartes déjà vues : celles de l'appareil de l'hôte + celles déjà jouées dans cette salle (D-C4)
  select coalesce(array_agg(distinct x), '{}') into v_seen from (
    select unnest(coalesce(p_seen, '{}')) x
    union select card_id from public.turns where room_id = p_room_id
  ) s where x is not null;

  delete from public.turns where room_id = p_room_id and game_number = r.game_number;
  insert into public.turns (room_id, game_number, level, turn_index, card_id, kind, format, is_personal, points, effect)
  select p_room_id, r.game_number, d.level, d.turn_index, c.id, c.kind, c.format, c.is_personal, c.points, c.effect
    from private.build_deck((r.settings ->> 'max_level')::int, (r.settings ->> 'surprises')::boolean, v_seen) d
    join public.cards c on c.id = d.card_id;

  update public.players set score = 0, jokers_left = 2, times_designated = 0, is_ready = false
   where room_id = p_room_id;
  update public.rooms set status = 'playing', current_level = 1, current_turn = 1, finished_at = null where id = p_room_id;

  select id into v_first from public.turns where room_id = p_room_id and game_number = r.game_number and level = 1 and turn_index = 1;
  perform private.begin_turn(v_first);
  perform private.touch(p_room_id, 'game_started');
end $$;

create or replace function public.submit_action(p_turn_id uuid, p_action text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  t public.turns;
  r public.rooms;
  v_me public.players;
  v_res public.turn_results;
  v_next uuid;
  v_secs int;
  v_voters int;
begin
  select * into t from public.turns where id = p_turn_id;
  if not found then perform private.fail('TURN_NOT_FOUND'); end if;
  r := private.lock_room(t.room_id);
  v_me := private.me(t.room_id);
  select * into t from public.turns where id = p_turn_id;            -- relu sous verrou
  if r.current_turn_id is distinct from t.id or t.status <> 'active' then perform private.fail('TURN_OVER'); end if;
  if t.started_at > now() + interval '0.5 second' then perform private.fail('TURN_NOT_STARTED'); end if;
  if t.ends_at is not null and now() > t.ends_at + interval '1 second' then perform private.fail('TURN_OVER'); end if;

  select * into v_res from public.turn_results where turn_id = t.id and player_id = v_me.id;
  if not found then perform private.fail('NOT_YOUR_TURN'); end if;
  if v_res.outcome <> 'pending' then perform private.fail('ALREADY_PLAYED'); end if;

  if p_action = 'validate' then
    if t.kind = 'challenge' and t.format <> 'collective' then
      -- Défi individuel : les autres joueurs confirment (D-G2).
      -- Un défi collectif se relève tous ensemble : chacun valide sa participation, sans vote.
      select count(*) into v_voters from public.players where room_id = t.room_id and status = 'connected' and id <> v_me.id;
      if v_voters = 0 then
        perform private.award(t, v_me.id);
      else
        update public.turn_results set outcome = 'claimed', acted_at = now() where turn_id = t.id and player_id = v_me.id;
        update public.turns set status = 'confirming', confirm_ends_at = now() + private.confirm_window() where id = t.id;
        perform private.touch(t.room_id, 'challenge_claimed');
        return;
      end if;
    else
      perform private.award(t, v_me.id);
    end if;

  elsif p_action = 'joker' then
    if v_me.jokers_left <= 0 then perform private.fail('NO_JOKER_LEFT'); end if;
    update public.players set jokers_left = jokers_left - 1 where id = v_me.id;
    update public.turn_results set outcome = 'joker', acted_at = now() where turn_id = t.id and player_id = v_me.id;
    -- Joker : la carte passe à un autre joueur, une seule fois (D-G1)
    if t.format <> 'collective' and t.passed_from_player_id is null then
      v_next := private.pick_player(t.room_id, array[v_me.id], v_me.id);
      if v_next is not null then
        v_secs := private.turn_seconds(r, t);
        update public.players set times_designated = times_designated + 1 where id = v_next;
        insert into public.turn_results (turn_id, player_id) values (t.id, v_next)
          on conflict (turn_id, player_id) do update set outcome = 'pending', points = 0, acted_at = null;
        update public.turns
           set designated_player_id = v_next, passed_from_player_id = v_me.id,
               started_at = now(), ends_at = case when v_secs > 0 then now() + make_interval(secs => v_secs) end
         where id = t.id;
        perform private.touch(t.room_id, 'joker_passed');
        return;
      end if;
    end if;

  elsif p_action = 'refuse' then
    -- Refus : gratuit, sans pénalité, uniquement pour les cartes personnelles
    if not t.is_personal then perform private.fail('NOT_PERSONAL'); end if;
    update public.turn_results set outcome = 'refusal', acted_at = now() where turn_id = t.id and player_id = v_me.id;

  else
    perform private.fail('INVALID_ACTION');
  end if;

  perform private.maybe_finish(t.id);
  perform private.touch(t.room_id);
end $$;

create or replace function public.vote_challenge(p_turn_id uuid, p_approved boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  t public.turns;
  v_me public.players;
  v_voters int;
  v_votes int;
  v_no int;
  v_target uuid;
begin
  select * into t from public.turns where id = p_turn_id;
  if not found then perform private.fail('TURN_NOT_FOUND'); end if;
  perform private.lock_room(t.room_id);
  v_me := private.me(t.room_id);
  select * into t from public.turns where id = p_turn_id;
  if t.status <> 'confirming' then perform private.fail('TURN_OVER'); end if;
  select player_id into v_target from public.turn_results where turn_id = t.id and outcome = 'claimed';
  if v_target = v_me.id then perform private.fail('CANNOT_VOTE_SELF'); end if;

  insert into public.challenge_votes (turn_id, voter_id, approved) values (t.id, v_me.id, coalesce(p_approved, true))
    on conflict (turn_id, voter_id) do update set approved = excluded.approved, voted_at = now();

  -- Dépouillement anticipé : tout le monde a voté, ou la majorité est déjà acquise
  select count(*) into v_voters from public.players where room_id = t.room_id and status = 'connected' and id <> v_target;
  select count(*), count(*) filter (where not approved) into v_votes, v_no from public.challenge_votes where turn_id = t.id;
  if v_votes >= v_voters or v_no * 2 > v_voters or (v_votes - v_no) * 2 >= v_voters then
    perform private.settle_challenge(t.id);
  end if;
  perform private.touch(t.room_id);
end $$;

-- Appelé par n'importe quel joueur quand son chrono atteint zéro (idempotent)
create or replace function public.resolve_timeout(p_room_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v boolean;
begin
  perform private.lock_room(p_room_id);
  perform private.me(p_room_id);
  v := private.expire_room(p_room_id);
  if v then perform private.touch(p_room_id); end if;
  return v;
end $$;

-- Fin de niveau : chaque joueur connecté valide ; le niveau suivant démarre quand tous l'ont fait
create or replace function public.validate_level(p_room_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  r public.rooms := private.lock_room(p_room_id);
  v_me public.players := private.me(p_room_id);
  v_next uuid;
begin
  if r.status <> 'level_transition' then perform private.fail('NOT_LEVEL_END'); end if;
  insert into public.level_validations (room_id, game_number, level, player_id)
  values (p_room_id, r.game_number, r.current_level, v_me.id) on conflict do nothing;
  perform private.maybe_next_level(p_room_id);
  perform private.touch(p_room_id);
end $$;

create or replace function private.maybe_next_level(p_room_id uuid) returns void
language plpgsql set search_path = '' as $$
declare r public.rooms; v_next uuid;
begin
  select * into r from public.rooms where id = p_room_id;
  if r.status <> 'level_transition' then return; end if;
  -- Seuls les joueurs connectés doivent valider (D-G8)
  if exists (select 1 from public.players p where p.room_id = p_room_id and p.status = 'connected'
               and not exists (select 1 from public.level_validations v
                                where v.room_id = p_room_id and v.game_number = r.game_number
                                  and v.level = r.current_level and v.player_id = p.id)) then
    return;
  end if;
  select id into v_next from public.turns
   where room_id = p_room_id and game_number = r.game_number and level = r.current_level + 1 and turn_index = 1;
  if v_next is null then return; end if;
  update public.rooms set status = 'playing' where id = p_room_id;
  perform private.begin_turn(v_next);
end $$;

-- ─── Les départs et absences libèrent les tours en attente ────────────────
create or replace function private.on_player_status() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status in ('left', 'kicked', 'absent') and old.status is distinct from new.status then
    perform private.release_player(new.room_id, new.id);
    -- Un joueur de moins à attendre pour la fin de niveau
    perform private.maybe_next_level(new.room_id);
  end if;
  return new;
end $$;
drop trigger if exists players_release on public.players;
create trigger players_release after update of status on public.players
  for each row execute function private.on_player_status();

-- ─── État de la partie dans le snapshot ────────────────────────────────────
create or replace function public.get_room_snapshot(p_room_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_me public.players := private.me(p_room_id);
  v_room public.rooms;
  v_turn public.turns;
  v_game jsonb := null;
begin
  select * into v_room from public.rooms where id = p_room_id;

  if v_room.status <> 'lobby' then
    select * into v_turn from public.turns where id = v_room.current_turn_id;
    v_game := jsonb_build_object(
      'level', v_room.current_level,
      'level_size', (select count(*) from public.turns where room_id = p_room_id and game_number = v_room.game_number and level = v_room.current_level),
      'max_level', (select max(level) from public.turns where room_id = p_room_id and game_number = v_room.game_number),
      'level_validated', coalesce((select jsonb_agg(player_id) from public.level_validations
                                    where room_id = p_room_id and game_number = v_room.game_number and level = v_room.current_level), '[]'::jsonb),
      'turn', case when v_turn.id is null then null else jsonb_build_object(
        'id', v_turn.id, 'level', v_turn.level, 'index', v_turn.turn_index, 'card_id', v_turn.card_id,
        'kind', v_turn.kind, 'format', v_turn.format, 'personal', v_turn.is_personal, 'points', v_turn.points,
        'effect', v_turn.effect ->> 'type',
        'text', case when v_turn.started_at <= now() + interval '0.3 second' then v_turn.card_text end,
        'designated', v_turn.designated_player_id, 'passed_from', v_turn.passed_from_player_id,
        'status', v_turn.status, 'started_at', v_turn.started_at, 'ends_at', v_turn.ends_at, 'confirm_ends_at', v_turn.confirm_ends_at,
        'results', coalesce((select jsonb_agg(jsonb_build_object('player_id', tr.player_id, 'outcome', tr.outcome, 'points', tr.points))
                               from public.turn_results tr where tr.turn_id = v_turn.id), '[]'::jsonb),
        'votes', (select count(*) from public.challenge_votes where turn_id = v_turn.id),
        'your_vote', (select approved from public.challenge_votes where turn_id = v_turn.id and voter_id = v_me.id)
      ) end,
      -- Dernier tour terminé : pour afficher le résultat pendant la transition
      'last', (select jsonb_build_object('id', lt.id, 'card_id', lt.card_id,
                 'results', (select jsonb_agg(jsonb_build_object('player_id', tr.player_id, 'outcome', tr.outcome, 'points', tr.points))
                               from public.turn_results tr where tr.turn_id = lt.id))
                 from public.turns lt where lt.room_id = p_room_id and lt.game_number = v_room.game_number and lt.status = 'resolved'
                 order by lt.resolved_at desc limit 1)
    );
  end if;

  return jsonb_build_object(
    'room', jsonb_build_object(
      'id', v_room.id, 'code', v_room.code, 'status', v_room.status, 'settings', v_room.settings,
      'host_player_id', v_room.host_player_id, 'game_number', v_room.game_number,
      'current_level', v_room.current_level, 'current_turn', v_room.current_turn, 'version', v_room.version),
    'you', v_me.id,
    'server_time', now(),
    'game', v_game,
    'players', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'nickname', p.nickname, 'avatar_id', p.avatar_id, 'seat', p.seat,
        'is_ready', p.is_ready, 'status', p.status, 'score', p.score, 'jokers_left', p.jokers_left,
        'is_host', p.id = v_room.host_player_id) order by p.seat)
      from public.players p
      where p.room_id = p_room_id and p.status in ('connected', 'disconnected', 'absent')), '[]'::jsonb)
  );
end $$;

-- ─── Maintenance : les chronos échus sont aussi résolus par la tâche planifiée ──
create or replace function private.sweep_all() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  r record;
  v_swept int := 0;
  v_expired int := 0;
  v_purged int := 0;
begin
  for r in
    select distinct p.room_id from public.players p
     where (p.status = 'connected' and p.last_seen_at < now() - interval '45 seconds')
        or (p.status = 'disconnected' and p.disconnected_at < now() - interval '2 minutes')
  loop
    if private.sweep_room(r.room_id) then v_swept := v_swept + 1; end if;
  end loop;

  -- Chronos échus alors que personne n'est là pour les déclencher
  for r in
    select rm.id from public.rooms rm join public.turns t on t.id = rm.current_turn_id
     where (t.status = 'active' and t.ends_at < now() - interval '3 seconds')
        or (t.status = 'confirming' and t.confirm_ends_at < now() - interval '3 seconds')
  loop
    perform private.lock_room(r.id);
    if private.expire_room(r.id) then
      perform private.touch(r.id);
      v_expired := v_expired + 1;
    end if;
  end loop;

  for r in
    select id from public.rooms rm
     where rm.last_activity_at < now() - interval '2 hours'
        or (rm.status = 'finished' and rm.finished_at < now() - interval '1 hour')
        or (rm.last_activity_at < now() - interval '10 minutes'
            and not exists (select 1 from public.players p where p.room_id = rm.id and p.status = 'connected'))
  loop
    perform private.delete_room(r.id, 'expired');
    v_purged := v_purged + 1;
  end loop;

  return jsonb_build_object('swept', v_swept, 'expired', v_expired, 'purged', v_purged);
end $$;

-- ─── Droits ────────────────────────────────────────────────────────────────
revoke execute on all functions in schema private from public, anon, authenticated;
grant execute on function private.can_access_topic(text) to authenticated;
revoke execute on function public.start_game(uuid, text[]) from public, anon;
revoke execute on function public.submit_action(uuid, text) from public, anon;
revoke execute on function public.vote_challenge(uuid, boolean) from public, anon;
revoke execute on function public.resolve_timeout(uuid) from public, anon;
revoke execute on function public.validate_level(uuid) from public, anon;
revoke execute on function public.get_room_snapshot(uuid) from public, anon;
grant execute on function public.start_game(uuid, text[]) to authenticated;
grant execute on function public.submit_action(uuid, text) to authenticated;
grant execute on function public.vote_challenge(uuid, boolean) to authenticated;
grant execute on function public.resolve_timeout(uuid) to authenticated;
grant execute on function public.validate_level(uuid) to authenticated;
grant execute on function public.get_room_snapshot(uuid) to authenticated;
