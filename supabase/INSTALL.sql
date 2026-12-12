-- ════════════════════════════════════════════════════════════════════════════
-- INNOCENCE — INSTALLATION COMPLÈTE DE LA BASE (à coller dans Supabase → SQL Editor → Run)
-- ⚠ FICHIER GÉNÉRÉ par scripts/build-sql.mjs — contient, dans l'ordre : 20261211000001_rooms_players.sql, 20261211000002_maintenance.sql, 20261211000003_cards.sql, 20261211000004_game_engine.sql, 20261212000005_surprises_badges_final.sql
-- Ré-exécutable sans risque : coller la version la plus récente après chaque mise à jour.
-- ════════════════════════════════════════════════════════════════════════════

-- ┌── 20261211000001_rooms_players.sql
-- ════════════════════════════════════════════════════════════════════════════
-- INNOCENCE — Migration 1 : salles, joueurs, sécurité, temps réel (Phase 4)
-- Voir docs/DATABASE_SCHEMA.md, docs/SECURITY.md, docs/REALTIME_SYSTEM.md
--
-- Principes :
--  • Les navigateurs n'écrivent JAMAIS directement dans les tables : uniquement via les
--    fonctions RPC ci-dessous, qui vérifient tout (identité, rôle d'hôte, état de la salle).
--  • Aucune colonne ne peut contenir la réponse d'un joueur.
--  • Ré-exécutable : peut être collé plusieurs fois sans erreur.
-- ════════════════════════════════════════════════════════════════════════════

-- ─── Schéma privé (non exposé par l'API) ───────────────────────────────────
create schema if not exists private;
revoke all on schema private from public;
-- Les fonctions internes ne sont jamais exécutables par défaut, même celles ajoutées plus tard
alter default privileges in schema private revoke execute on functions from public;

-- ─── Types ─────────────────────────────────────────────────────────────────
do $$ begin create type public.room_status as enum ('lobby', 'playing', 'level_transition', 'tiebreak', 'finished', 'closed');
exception when duplicate_object then null; end $$;
do $$ begin create type public.player_status as enum ('connected', 'disconnected', 'absent', 'left', 'kicked');
exception when duplicate_object then null; end $$;

-- ─── Tables ────────────────────────────────────────────────────────────────
create table if not exists public.rooms (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[A-HJ-NP-Z2-9]{6}$'),
  status public.room_status not null default 'lobby',
  host_player_id uuid,
  settings jsonb not null default '{"timer_seconds": 30, "max_level": 5, "surprises": true}'::jsonb,
  game_number integer not null default 1,
  current_level smallint not null default 1,
  current_turn smallint not null default 1,
  version bigint not null default 1,
  created_by uuid not null,
  created_at timestamptz not null default now(),
  last_activity_at timestamptz not null default now(),
  finished_at timestamptz
);

create table if not exists public.players (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  nickname text not null check (char_length(nickname) between 2 and 20),
  avatar_id text not null,
  seat smallint not null check (seat between 1 and 4),
  joined_at timestamptz not null default now(),
  is_ready boolean not null default false,
  status public.player_status not null default 'connected',
  last_seen_at timestamptz not null default now(),
  disconnected_at timestamptz,
  score integer not null default 0 check (score >= 0),
  jokers_left smallint not null default 2 check (jokers_left between 0 and 2),
  times_designated smallint not null default 0,
  age_confirmed_at timestamptz not null,
  stats jsonb not null default '{}'::jsonb,
  unique (room_id, user_id)
);
-- Un siège n'est occupé que par un joueur actif (les joueurs partis ou expulsés libèrent le leur)
create unique index if not exists players_active_seat on public.players (room_id, seat)
  where status in ('connected', 'disconnected', 'absent');
create index if not exists players_user on public.players (user_id);
create index if not exists rooms_activity on public.rooms (last_activity_at);

do $$ begin
  alter table public.rooms add constraint rooms_host_fk foreign key (host_player_id)
    references public.players (id) on delete set null deferrable initially deferred;
exception when duplicate_object then null; end $$;

-- ─── Sécurité des tables : aucun accès direct ──────────────────────────────
-- (Supabase accorde par défaut tous les droits aux rôles anon/authenticated sur le schéma public.)
alter table public.rooms enable row level security;
alter table public.players enable row level security;
revoke all on public.rooms, public.players from public, anon, authenticated;

-- ─── Outils internes ───────────────────────────────────────────────────────
create or replace function private.fail(p_code text) returns void
language plpgsql set search_path = '' as $$
begin
  -- Le code (ex. ROOM_FULL) est traduit en message clair par l'application
  raise exception '%', p_code using errcode = 'P0001';
end $$;

create or replace function private.require_user() returns uuid
language plpgsql stable set search_path = '' as $$
declare v uuid := auth.uid();
begin
  if v is null then perform private.fail('NOT_AUTHENTICATED'); end if;
  return v;
end $$;

create or replace function private.clean_nickname(p text) returns text
language plpgsql immutable set search_path = '' as $$
declare v text;
begin
  v := regexp_replace(coalesce(p, ''), '[[:cntrl:]<>]', '', 'g');
  v := btrim(regexp_replace(v, '\s+', ' ', 'g'));
  if char_length(v) < 2 or char_length(v) > 20 then perform private.fail('INVALID_NICKNAME'); end if;
  return v;
end $$;

create or replace function private.check_avatar(p text) returns text
language plpgsql immutable set search_path = '' as $$
begin
  if p is null or p not in ('pistache', 'grenadine', 'mochi', 'brindille', 'cassis', 'nuage',
                            'praline', 'orage', 'figue', 'zeste', 'biscotte', 'abysse') then
    perform private.fail('INVALID_AVATAR');
  end if;
  return p;
end $$;

create or replace function private.gen_code() returns text
language plpgsql volatile set search_path = '' as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v text;
begin
  loop
    v := '';
    for i in 1..6 loop
      v := v || substr(alphabet, 1 + floor(random() * 32)::int, 1);
    end loop;
    exit when not exists (select 1 from public.rooms where code = v);
  end loop;
  return v;
end $$;

-- Diffuse un événement sur le canal privé de la salle (Supabase Realtime)
create or replace function private.broadcast(p_room_id uuid, p_event text, p_payload jsonb default '{}'::jsonb) returns void
language plpgsql set search_path = '' as $$
begin
  perform realtime.send(p_payload, p_event, 'room:' || p_room_id::text, true);
end $$;

-- Toute modification de salle passe ici : version +1, activité, notification des joueurs
create or replace function private.touch(p_room_id uuid, p_event text default 'room_changed') returns bigint
language plpgsql set search_path = '' as $$
declare v bigint;
begin
  update public.rooms set version = version + 1, last_activity_at = now()
   where id = p_room_id returning version into v;
  if v is not null then
    perform private.broadcast(p_room_id, p_event, jsonb_build_object('version', v));
  end if;
  return v;
end $$;

-- Joueur actif de l'appelant dans la salle (lève une erreur sinon)
create or replace function private.me(p_room_id uuid) returns public.players
language plpgsql stable set search_path = '' as $$
declare p public.players;
begin
  select * into p from public.players where room_id = p_room_id and user_id = private.require_user();
  if not found then perform private.fail('NOT_IN_ROOM'); end if;
  if p.status = 'kicked' then perform private.fail('KICKED'); end if;
  if p.status = 'left' then perform private.fail('NOT_IN_ROOM'); end if;
  return p;
end $$;

-- Verrouille la salle pour sérialiser les actions concurrentes
create or replace function private.lock_room(p_room_id uuid) returns public.rooms
language plpgsql set search_path = '' as $$
declare r public.rooms;
begin
  select * into r from public.rooms where id = p_room_id for update;
  if not found or r.status = 'closed' then perform private.fail('ROOM_NOT_FOUND'); end if;
  return r;
end $$;

create or replace function private.require_host(p_room public.rooms, p_me public.players) returns void
language plpgsql stable set search_path = '' as $$
begin
  if p_room.host_player_id is distinct from p_me.id then perform private.fail('NOT_HOST'); end if;
end $$;

-- Transfert d'hôte : joueur connecté présent depuis le plus longtemps (plus petit siège)
create or replace function private.transfer_host(p_room_id uuid) returns uuid
language plpgsql set search_path = '' as $$
declare v_new uuid; v_old uuid;
begin
  select host_player_id into v_old from public.rooms where id = p_room_id;
  select id into v_new from public.players
   where room_id = p_room_id and status = 'connected' and id is distinct from v_old
   order by seat, joined_at limit 1;
  if v_new is not null then
    update public.rooms set host_player_id = v_new where id = p_room_id;
    perform private.broadcast(p_room_id, 'host_changed', jsonb_build_object('player_id', v_new));
  end if;
  return v_new;
end $$;

-- Supprime une salle et prévient ses joueurs (purge immédiate, D-S1)
create or replace function private.delete_room(p_room_id uuid, p_reason text) returns void
language plpgsql set search_path = '' as $$
begin
  perform private.broadcast(p_room_id, 'room_closed', jsonb_build_object('reason', p_reason));
  delete from public.rooms where id = p_room_id;
end $$;

-- Délais de présence (REALTIME_SYSTEM §5)
create or replace function private.sweep_room(p_room_id uuid) returns boolean
language plpgsql set search_path = '' as $$
declare
  v_changed boolean := false;
  v_host uuid;
  v_host_status public.player_status;
  n int;
begin
  -- Plus de signal depuis 45 s : déconnecté (le délai de grâce de 2 min commence)
  update public.players set status = 'disconnected', disconnected_at = last_seen_at, is_ready = false
   where room_id = p_room_id and status = 'connected' and last_seen_at < now() - interval '45 seconds';
  get diagnostics n = row_count; v_changed := v_changed or n > 0;

  -- Délai de grâce écoulé : absent
  update public.players set status = 'absent'
   where room_id = p_room_id and status = 'disconnected' and disconnected_at < now() - interval '2 minutes';
  get diagnostics n = row_count; v_changed := v_changed or n > 0;

  -- Hôte absent ou parti : transfert (D-G9)
  select r.host_player_id, p.status into v_host, v_host_status
    from public.rooms r left join public.players p on p.id = r.host_player_id where r.id = p_room_id;
  if v_host is null or v_host_status in ('absent', 'left', 'kicked') then
    if private.transfer_host(p_room_id) is not null then v_changed := true; end if;
  end if;

  if v_changed then perform private.touch(p_room_id); end if;
  return v_changed;
end $$;

-- ─── Fonctions appelables par l'application (RPC) ──────────────────────────

create or replace function public.create_room(p_nickname text, p_avatar_id text, p_age_confirmed boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_room public.rooms;
  v_player uuid := gen_random_uuid();
  v_nick text := private.clean_nickname(p_nickname);
begin
  if p_age_confirmed is not true then perform private.fail('AGE_REQUIRED'); end if;
  perform private.check_avatar(p_avatar_id);
  -- Limite anti-abus : 3 salles ouvertes par personne
  if (select count(*) from public.rooms where created_by = v_uid and status <> 'closed'
        and last_activity_at > now() - interval '2 hours') >= 3 then
    perform private.fail('TOO_MANY_ROOMS');
  end if;

  insert into public.rooms (code, host_player_id, created_by)
  values (private.gen_code(), v_player, v_uid) returning * into v_room;
  insert into public.players (id, room_id, user_id, nickname, avatar_id, seat, age_confirmed_at)
  values (v_player, v_room.id, v_uid, v_nick, p_avatar_id, 1, now());

  return jsonb_build_object('room_id', v_room.id, 'code', v_room.code, 'player_id', v_player);
end $$;

create or replace function public.join_room(p_code text, p_nickname text, p_avatar_id text, p_age_confirmed boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_room public.rooms;
  v_me public.players;
  v_nick text;
  v_seat smallint;
begin
  select * into v_room from public.rooms where code = upper(btrim(p_code)) and status <> 'closed' for update;
  if not found then perform private.fail('ROOM_NOT_FOUND'); end if;

  select * into v_me from public.players where room_id = v_room.id and user_id = v_uid;
  if found then
    -- Retour d'un joueur déjà inscrit : il reprend sa place, son score et ses jokers
    if v_me.status = 'kicked' then perform private.fail('KICKED'); end if;
    if v_me.status = 'left' then
      if v_room.status <> 'lobby' and v_room.status <> 'finished' then
        -- A quitté en cours de partie : il peut revenir à sa place si elle est libre
        null;
      end if;
      select s into v_seat from generate_series(1, 4) s
       where not exists (select 1 from public.players where room_id = v_room.id and seat = s
                          and status in ('connected', 'disconnected', 'absent'))
       order by (s = v_me.seat) desc, s limit 1;
      if v_seat is null then perform private.fail('ROOM_FULL'); end if;
      update public.players set seat = v_seat where id = v_me.id;
    end if;
    update public.players
       set status = 'connected', last_seen_at = now(), disconnected_at = null,
           is_ready = case when status = 'left' then false else is_ready end
     where id = v_me.id;
    perform private.touch(v_room.id);
    return jsonb_build_object('room_id', v_room.id, 'code', v_room.code, 'player_id', v_me.id, 'rejoined', true);
  end if;

  -- Nouveau joueur
  if v_room.status <> 'lobby' then perform private.fail('GAME_STARTED'); end if;
  if p_age_confirmed is not true then perform private.fail('AGE_REQUIRED'); end if;
  perform private.check_avatar(p_avatar_id);
  v_nick := private.clean_nickname(p_nickname);
  if exists (select 1 from public.players where room_id = v_room.id and lower(nickname) = lower(v_nick)
               and status in ('connected', 'disconnected', 'absent')) then
    perform private.fail('NICKNAME_TAKEN');
  end if;
  select s into v_seat from generate_series(1, 4) s
   where not exists (select 1 from public.players where room_id = v_room.id and seat = s
                      and status in ('connected', 'disconnected', 'absent'))
   order by s limit 1;
  if v_seat is null then perform private.fail('ROOM_FULL'); end if;

  insert into public.players (room_id, user_id, nickname, avatar_id, seat, age_confirmed_at)
  values (v_room.id, v_uid, v_nick, p_avatar_id, v_seat, now()) returning * into v_me;

  -- Salle sans hôte actif : le nouveau venu le devient
  if v_room.host_player_id is null then
    update public.rooms set host_player_id = v_me.id where id = v_room.id;
  end if;
  perform private.touch(v_room.id);
  return jsonb_build_object('room_id', v_room.id, 'code', v_room.code, 'player_id', v_me.id, 'rejoined', false);
end $$;

create or replace function public.set_ready(p_room_id uuid, p_ready boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare v_room public.rooms := private.lock_room(p_room_id); v_me public.players := private.me(p_room_id);
begin
  if v_room.status <> 'lobby' then perform private.fail('NOT_IN_LOBBY'); end if;
  update public.players set is_ready = coalesce(p_ready, false), last_seen_at = now() where id = v_me.id;
  perform private.touch(p_room_id);
end $$;

create or replace function public.update_settings(p_room_id uuid, p_settings jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_room public.rooms := private.lock_room(p_room_id);
  v_me public.players := private.me(p_room_id);
  v_timer int; v_max int; v_surprises boolean;
begin
  perform private.require_host(v_room, v_me);
  if v_room.status <> 'lobby' then perform private.fail('NOT_IN_LOBBY'); end if;
  begin
    v_timer := (p_settings ->> 'timer_seconds')::int;
    v_max := (p_settings ->> 'max_level')::int;
    v_surprises := (p_settings ->> 'surprises')::boolean;
  exception when others then perform private.fail('INVALID_SETTINGS'); end;
  if v_timer is null or v_timer not in (0, 15, 30, 45, 60, 90)
     or v_max is null or v_max not in (3, 4, 5) or v_surprises is null then
    perform private.fail('INVALID_SETTINGS');
  end if;
  update public.rooms
     set settings = jsonb_build_object('timer_seconds', v_timer, 'max_level', v_max, 'surprises', v_surprises)
   where id = p_room_id;
  perform private.touch(p_room_id);
end $$;

create or replace function public.kick_player(p_room_id uuid, p_player_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_room public.rooms := private.lock_room(p_room_id); v_me public.players := private.me(p_room_id);
begin
  perform private.require_host(v_room, v_me);
  if p_player_id = v_me.id then perform private.fail('CANNOT_KICK_SELF'); end if;
  update public.players set status = 'kicked', is_ready = false
   where id = p_player_id and room_id = p_room_id and status in ('connected', 'disconnected', 'absent');
  if not found then perform private.fail('PLAYER_NOT_FOUND'); end if;
  perform private.broadcast(p_room_id, 'player_kicked', jsonb_build_object('player_id', p_player_id));
  perform private.touch(p_room_id);
end $$;

create or replace function public.leave_room(p_room_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_room public.rooms := private.lock_room(p_room_id); v_me public.players := private.me(p_room_id);
begin
  update public.players set status = 'left', is_ready = false where id = v_me.id;
  -- Plus aucun joueur actif : la salle est supprimée (D-S1)
  if not exists (select 1 from public.players where room_id = p_room_id and status in ('connected', 'disconnected', 'absent')) then
    perform private.delete_room(p_room_id, 'empty');
    return;
  end if;
  if v_room.host_player_id = v_me.id then
    perform private.transfer_host(p_room_id);
  end if;
  perform private.touch(p_room_id);
end $$;

create or replace function public.close_room(p_room_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_room public.rooms := private.lock_room(p_room_id); v_me public.players := private.me(p_room_id);
begin
  perform private.require_host(v_room, v_me);
  perform private.delete_room(p_room_id, 'closed_by_host');
end $$;

-- Signal de vie (toutes les 15 s) : rétablit l'appelant et met à jour les autres statuts
create or replace function public.heartbeat(p_room_id uuid)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  v_me public.players := private.me(p_room_id);
  v_back boolean := v_me.status <> 'connected';
  v_version bigint;
begin
  update public.players set last_seen_at = now(), status = 'connected', disconnected_at = null where id = v_me.id;
  if v_back then perform private.touch(p_room_id); end if;
  perform private.sweep_room(p_room_id);
  -- Salle sans hôte valide et l'appelant est connecté : sweep_room a transféré si possible
  select version into v_version from public.rooms where id = p_room_id;
  return v_version;
end $$;

-- État complet de la salle, vu par l'appelant (synchronisation et reconnexion)
create or replace function public.get_room_snapshot(p_room_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_me public.players := private.me(p_room_id); v_room public.rooms;
begin
  select * into v_room from public.rooms where id = p_room_id;
  return jsonb_build_object(
    'room', jsonb_build_object(
      'id', v_room.id, 'code', v_room.code, 'status', v_room.status, 'settings', v_room.settings,
      'host_player_id', v_room.host_player_id, 'game_number', v_room.game_number,
      'current_level', v_room.current_level, 'current_turn', v_room.current_turn, 'version', v_room.version),
    'you', v_me.id,
    'server_time', now(),
    'players', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'nickname', p.nickname, 'avatar_id', p.avatar_id, 'seat', p.seat,
        'is_ready', p.is_ready, 'status', p.status, 'score', p.score, 'jokers_left', p.jokers_left,
        'is_host', p.id = v_room.host_player_id) order by p.seat)
      from public.players p
      where p.room_id = p_room_id and p.status in ('connected', 'disconnected', 'absent')), '[]'::jsonb)
  );
end $$;

-- ─── Droits d'exécution ────────────────────────────────────────────────────
revoke execute on all functions in schema private from public, anon, authenticated;
revoke execute on function public.create_room(text, text, boolean) from public, anon;
revoke execute on function public.join_room(text, text, text, boolean) from public, anon;
revoke execute on function public.set_ready(uuid, boolean) from public, anon;
revoke execute on function public.update_settings(uuid, jsonb) from public, anon;
revoke execute on function public.kick_player(uuid, uuid) from public, anon;
revoke execute on function public.leave_room(uuid) from public, anon;
revoke execute on function public.close_room(uuid) from public, anon;
revoke execute on function public.heartbeat(uuid) from public, anon;
revoke execute on function public.get_room_snapshot(uuid) from public, anon;
grant execute on function public.create_room(text, text, boolean) to authenticated;
grant execute on function public.join_room(text, text, text, boolean) to authenticated;
grant execute on function public.set_ready(uuid, boolean) to authenticated;
grant execute on function public.update_settings(uuid, jsonb) to authenticated;
grant execute on function public.kick_player(uuid, uuid) to authenticated;
grant execute on function public.leave_room(uuid) to authenticated;
grant execute on function public.close_room(uuid) to authenticated;
grant execute on function public.heartbeat(uuid) to authenticated;
grant execute on function public.get_room_snapshot(uuid) to authenticated;

-- ─── Temps réel : canal privé « room:<id> » réservé aux membres ─────────────
create or replace function private.can_access_topic(p_topic text) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_topic ~ '^room:[0-9a-f-]{36}$'
     and exists (select 1 from public.players p
                  where p.room_id = substr(p_topic, 6)::uuid
                    and p.user_id = auth.uid()
                    and p.status in ('connected', 'disconnected', 'absent'));
$$;
revoke execute on function private.can_access_topic(text) from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.can_access_topic(text) to authenticated;

drop policy if exists "innocence: members receive room events" on realtime.messages;
create policy "innocence: members receive room events" on realtime.messages
  for select to authenticated
  using (realtime.messages.extension in ('broadcast', 'presence') and private.can_access_topic((select realtime.topic())));

drop policy if exists "innocence: members send presence and broadcast" on realtime.messages;
create policy "innocence: members send presence and broadcast" on realtime.messages
  for insert to authenticated
  with check (realtime.messages.extension in ('broadcast', 'presence') and private.can_access_topic((select realtime.topic())));


-- ┌── 20261211000002_maintenance.sql
-- ════════════════════════════════════════════════════════════════════════════
-- INNOCENCE — Migration 2 : maintenance automatique (absents, hôtes, purge)
-- Tâche planifiée chaque minute via pg_cron (D-S1, REALTIME_SYSTEM §5)
-- ════════════════════════════════════════════════════════════════════════════

create or replace function private.sweep_all() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  r record;
  v_swept int := 0;
  v_purged int := 0;
begin
  -- 1. Statuts de présence et transferts d'hôte dans les salles où quelqu'un ne donne plus signe de vie
  for r in
    select distinct p.room_id from public.players p
     where (p.status = 'connected' and p.last_seen_at < now() - interval '45 seconds')
        or (p.status = 'disconnected' and p.disconnected_at < now() - interval '2 minutes')
  loop
    if private.sweep_room(r.room_id) then v_swept := v_swept + 1; end if;
  end loop;

  -- 2. Purge (D-S1) : salle inactive depuis 2 h, partie terminée depuis 1 h,
  --    ou plus aucun joueur connecté depuis 10 min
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

  return jsonb_build_object('swept', v_swept, 'purged', v_purged);
end $$;

-- Comptes invités abandonnés : supprimés après 30 jours sans salle (recommandation Supabase)
create or replace function private.purge_guests() returns integer
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  delete from auth.users u
   where u.is_anonymous is true
     and u.created_at < now() - interval '30 days'
     and not exists (select 1 from public.players p where p.user_id = u.id);
  get diagnostics n = row_count;
  return n;
end $$;

revoke execute on function private.sweep_all() from public, anon, authenticated;
revoke execute on function private.purge_guests() from public, anon, authenticated;

-- pg_cron : activé automatiquement si disponible (il l'est sur Supabase)
do $$ begin
  create extension if not exists pg_cron with schema pg_catalog;
exception when others then
  raise notice 'pg_cron non installé ici (%). Sur Supabase : Database → Extensions → pg_cron.', sqlerrm;
end $$;

select cron.schedule('innocence-sweep', '* * * * *', $cron$ select private.sweep_all(); $cron$);
select cron.schedule('innocence-purge-guests', '17 4 * * *', $cron$ select private.purge_guests(); $cron$);


-- ┌── 20261211000003_cards.sql
-- ════════════════════════════════════════════════════════════════════════════
-- INNOCENCE — Migration 3 : banque de cartes (366 cartes)
-- ⚠ FICHIER GÉNÉRÉ par scripts/build-sql.mjs depuis supabase/seed/cards/*.json — ne pas modifier à la main.
-- Les navigateurs ne lisent jamais cette table (ils ne doivent pas voir les cartes à venir).
-- ════════════════════════════════════════════════════════════════════════════

create table if not exists public.cards (
  id text primary key check (id ~ '^(L[1-5]-[QDS]|TB)-[0-9]{3}$'),
  level smallint not null check (level between 0 and 5),
  kind text not null check (kind in ('question', 'challenge', 'surprise', 'tiebreak')),
  format text not null check (format in ('individual', 'collective', 'nomination')),
  is_personal boolean not null default false,
  points smallint not null check (points between 0 and 3),
  text text not null check (char_length(text) between 15 and 170),
  effect jsonb,
  active boolean not null default true
);
alter table public.cards enable row level security;
revoke all on public.cards from public, anon, authenticated;

insert into public.cards (id, level, kind, format, is_personal, points, text, effect) values
  ('L1-Q-001', 1, 'question', 'individual', false, 2, 'Quel est le surnom le plus gênant qu’on t’ait jamais donné ?', null),
  ('L1-Q-002', 1, 'question', 'individual', false, 2, 'Si ta vie était un film, quel en serait le titre ?', null),
  ('L1-Q-003', 1, 'question', 'individual', false, 2, 'Quelle est la chose la plus inutile que tu sais faire parfaitement ?', null),
  ('L1-Q-004', 1, 'question', 'individual', false, 2, 'Quel plat pourrais-tu manger tous les jours sans jamais t’en lasser ?', null),
  ('L1-Q-005', 1, 'question', 'individual', false, 2, 'Quel métier rêvais-tu de faire enfant, et qu’est-ce qui t’en a éloigné ?', null),
  ('L1-Q-006', 1, 'question', 'individual', false, 2, 'Quelle chanson chantes-tu à fond quand personne ne t’écoute ?', null),
  ('L1-Q-007', 1, 'question', 'individual', false, 2, 'Si tu pouvais avoir un super-pouvoir complètement ridicule, lequel choisirais-tu ?', null),
  ('L1-Q-008', 1, 'question', 'individual', false, 2, 'Quel est le pire cadeau que tu aies reçu, et quelle tête as-tu faite ?', null),
  ('L1-Q-009', 1, 'question', 'individual', false, 2, 'Quelle mode as-tu suivie à fond et regrettes-tu aujourd’hui ?', null),
  ('L1-Q-010', 1, 'question', 'individual', false, 2, 'Quel animal te ressemble le plus, en toute honnêteté ?', null),
  ('L1-Q-011', 1, 'question', 'individual', false, 2, 'Quelle est ta plus grande catastrophe en cuisine ?', null),
  ('L1-Q-012', 1, 'question', 'individual', false, 2, 'Si tu gagnais au loto demain, quelle serait ta toute première dépense ?', null),
  ('L1-Q-013', 1, 'question', 'collective', false, 2, 'Tout le monde : quel est votre talent caché le plus étrange ?', null),
  ('L1-Q-014', 1, 'question', 'collective', false, 2, 'Tout le monde : racontez votre chute la plus mémorable en public.', null),
  ('L1-Q-015', 1, 'question', 'collective', false, 2, 'Tout le monde : quel émoji utilisez-vous beaucoup trop souvent ?', null),
  ('L1-Q-016', 1, 'question', 'collective', false, 2, 'Tout le monde : quel film avez-vous vu le plus grand nombre de fois ?', null),
  ('L1-Q-017', 1, 'question', 'collective', false, 2, 'Tout le monde : quelle est la dernière chose qui vous a fait rire aux larmes ?', null),
  ('L1-Q-018', 1, 'question', 'nomination', false, 2, 'Désigne le joueur qui survivrait le moins longtemps sur une île déserte, et explique pourquoi.', null),
  ('L1-Q-019', 1, 'question', 'nomination', false, 2, 'Désigne le joueur le plus susceptible de devenir célèbre, et dis pour quelle raison.', null),
  ('L1-Q-020', 1, 'question', 'nomination', false, 2, 'Désigne le joueur à qui tu confierais tes clés, tes plantes et ton chat pendant un mois.', null),
  ('L1-Q-021', 1, 'question', 'nomination', false, 2, 'Désigne le joueur qui rit le plus fort à ses propres blagues.', null),
  ('L1-Q-022', 1, 'question', 'individual', false, 2, 'Quel talent aimerais-tu avoir, juste pour frimer en soirée ?', null),
  ('L1-Q-023', 1, 'question', 'individual', false, 2, 'Quelle est la pire coupe de cheveux que tu aies jamais eue ?', null),
  ('L1-Q-024', 1, 'question', 'individual', false, 2, 'Si tu devais vivre une semaine dans une série, laquelle choisirais-tu ?', null),
  ('L1-Q-025', 1, 'question', 'individual', false, 2, 'Quel objet de ta maison sauverais-tu en premier en cas d’invasion de zombies ?', null),
  ('L1-Q-026', 1, 'question', 'individual', false, 2, 'Quel mot prononces-tu mal depuis toujours ?', null),
  ('L1-Q-027', 1, 'question', 'individual', false, 2, 'Comment réagis-tu quand on te fait un compliment devant tout le monde ?', null),
  ('L1-Q-028', 1, 'question', 'individual', false, 2, 'Quel est ton en-cas de minuit préféré ?', null),
  ('L1-Q-029', 1, 'question', 'individual', false, 2, 'Si tu étais un plat, lequel serais-tu, et pourquoi ?', null),
  ('L1-Q-030', 1, 'question', 'individual', false, 2, 'Quel est le pire jeu de mots que tu connaisses ?', null),
  ('L1-Q-031', 1, 'question', 'individual', false, 2, 'Quelle est la chose la plus étrange que tu aies mangée ?', null),
  ('L1-Q-032', 1, 'question', 'individual', false, 2, 'Quel personnage de dessin animé était ton modèle quand tu étais petit ?', null),
  ('L1-Q-033', 1, 'question', 'individual', false, 2, 'Quelle petite chose suffit à rendre ta journée meilleure ?', null),
  ('L1-Q-034', 1, 'question', 'collective', false, 2, 'Tout le monde : quel est votre son préféré au monde ?', null),
  ('L1-Q-035', 1, 'question', 'collective', false, 2, 'Tout le monde : quelle invention manque cruellement à l’humanité ?', null),
  ('L1-Q-036', 1, 'question', 'collective', false, 2, 'Tout le monde : quel jouet d’enfance aimeriez-vous retrouver ?', null),
  ('L1-Q-037', 1, 'question', 'collective', false, 2, 'Tout le monde : quel serait le titre de votre autobiographie ?', null),
  ('L1-Q-038', 1, 'question', 'collective', false, 2, 'Tout le monde : quelles ont été vos pires vacances, côté météo ?', null),
  ('L1-Q-039', 1, 'question', 'nomination', false, 2, 'Désigne le joueur qui ferait le meilleur présentateur télé, et explique pourquoi.', null),
  ('L1-Q-040', 1, 'question', 'nomination', false, 2, 'Désigne le joueur le plus susceptible de parler à son chat comme à un humain.', null),
  ('L1-Q-041', 1, 'question', 'nomination', false, 2, 'Désigne le joueur qui gagnerait une émission de cuisine.', null),
  ('L1-Q-042', 1, 'question', 'nomination', false, 2, 'Désigne le joueur qui pourrait se perdre dans un supermarché.', null),
  ('L1-D-001', 1, 'challenge', 'individual', false, 3, 'Imite pendant dix secondes un animal choisi par les autres joueurs.', null),
  ('L1-D-002', 1, 'challenge', 'individual', false, 3, 'Raconte ta journée d’hier comme un commentateur sportif surexcité.', null),
  ('L1-D-003', 1, 'challenge', 'individual', false, 3, 'Parle avec l’accent de ton choix pendant trente secondes, sans t’arrêter.', null),
  ('L1-D-004', 1, 'challenge', 'individual', false, 3, 'Fais deviner un film aux autres en mimant, sans un mot, en trente secondes.', null),
  ('L1-D-005', 1, 'challenge', 'individual', false, 3, 'Fredonne un air connu en remplaçant toutes les paroles par « miaou ». Les autres doivent trouver le titre.', null),
  ('L1-D-006', 1, 'challenge', 'individual', false, 3, 'Présente-toi comme si tu passais un entretien d’embauche pour devenir licorne professionnelle.', null),
  ('L1-D-007', 1, 'challenge', 'individual', false, 3, 'Fais ta meilleure imitation de la mascotte, rire compris.', null),
  ('L1-D-008', 1, 'challenge', 'collective', false, 3, 'Tout le monde : inventez une histoire ensemble, une phrase chacun, en commençant par « Il était une fois un joker… ».', null),
  ('L1-D-009', 1, 'challenge', 'individual', false, 3, 'Décris ton plat préféré comme s’il s’agissait d’une grande histoire d’amour.', null),
  ('L1-D-010', 1, 'challenge', 'individual', false, 3, 'Présente la météo de la soirée comme un journaliste très sérieux.', null),
  ('L1-D-011', 1, 'challenge', 'individual', false, 3, 'Récite l’alphabet à l’envers, le plus loin possible, en vingt secondes.', null),
  ('L1-D-012', 1, 'challenge', 'individual', false, 3, 'Invente un slogan publicitaire pour le joueur suivant dans l’ordre du jeu.', null),
  ('L1-D-013', 1, 'challenge', 'individual', false, 3, 'Fais une publicité de dix secondes pour l’objet le plus proche de toi.', null),
  ('L1-D-014', 1, 'challenge', 'individual', false, 3, 'Danse dix secondes comme si tu venais de gagner au loto.', null),
  ('L1-D-015', 1, 'challenge', 'individual', false, 3, 'Raconte un conte pour enfants en trente secondes, avec la voix d’un méchant de film.', null),
  ('L1-D-016', 1, 'challenge', 'individual', false, 3, 'Fais trois grimaces différentes : les autres choisissent la meilleure.', null),
  ('L1-D-017', 1, 'challenge', 'collective', false, 3, 'Tout le monde : mimez chacun un métier, les autres devinent.', null),
  ('L1-D-018', 1, 'challenge', 'individual', false, 3, 'Parle comme un robot jusqu’à la fin de ce tour.', null),
  ('L1-S-001', 1, 'surprise', 'collective', false, 3, 'Le vote de la mascotte : qui est le plus susceptible de se perdre même avec un GPS ?', '{"type":"vote"}'::jsonb),
  ('L1-S-002', 1, 'surprise', 'individual', false, 3, 'Vérité éclair : ta pire petite habitude, en dix secondes chrono.', '{"type":"flash","seconds":10}'::jsonb),
  ('L1-S-003', 1, 'surprise', 'individual', false, 2, 'Joker cadeau : la mascotte t’a à la bonne. Tu récupères un joker si tu en as perdu un.', '{"type":"gift_joker"}'::jsonb),
  ('L1-S-004', 1, 'surprise', 'collective', false, 2, 'Tous ensemble : faites la même grimace au même moment. Si tout le monde joue le jeu, chacun gagne.', '{"type":"together"}'::jsonb),
  ('L1-S-005', 1, 'surprise', 'individual', false, 2, 'Échange de rôle : pose la question de ton choix au joueur de ton choix. S’il répond, vous gagnez tous les deux.', '{"type":"swap"}'::jsonb),
  ('L1-S-006', 1, 'surprise', 'individual', false, 2, 'Double ou rien… sans rien : si tu relèves ta prochaine carte, tes points seront doublés.', '{"type":"double"}'::jsonb),
  ('L1-S-007', 1, 'surprise', 'collective', false, 3, 'Le vote de la mascotte : qui est le plus susceptible de rire au pire moment ?', '{"type":"vote"}'::jsonb),
  ('L1-S-008', 1, 'surprise', 'individual', false, 3, 'Vérité éclair : ton dernier fou rire, en dix secondes.', '{"type":"flash","seconds":10}'::jsonb),
  ('L1-S-009', 1, 'surprise', 'individual', false, 2, 'Joker cadeau : la mascotte est de bonne humeur. Tu récupères un joker si tu en as perdu un.', '{"type":"gift_joker"}'::jsonb),
  ('L1-S-010', 1, 'surprise', 'collective', false, 2, 'Tous ensemble : dites « Héhéhé » avec la voix de la mascotte. Si tout le monde joue le jeu, chacun gagne.', '{"type":"together"}'::jsonb),
  ('L1-S-011', 1, 'surprise', 'individual', false, 2, 'Échange de rôle : invente une question amusante pour le joueur de ton choix. S’il répond, vous gagnez tous les deux.', '{"type":"swap"}'::jsonb),
  ('L1-S-012', 1, 'surprise', 'individual', false, 2, 'Double ou rien… sans rien : réussis ta prochaine carte et tes points seront doublés.', '{"type":"double"}'::jsonb),
  ('L2-Q-001', 2, 'question', 'individual', true, 2, 'Quelle habitude bizarre caches-tu à tes proches ?', null),
  ('L2-Q-002', 2, 'question', 'individual', true, 2, 'Quel est le dernier mensonge que tu aies dit, même minuscule ?', null),
  ('L2-Q-003', 2, 'question', 'individual', false, 2, 'Quelle est la chose la plus folle que tu aies faite pour éviter de croiser quelqu’un ?', null),
  ('L2-Q-004', 2, 'question', 'individual', false, 2, 'Combien de temps tiendrais-tu sans ton téléphone, honnêtement ?', null),
  ('L2-Q-005', 2, 'question', 'individual', false, 2, 'Qu’est-ce qui t’agace chez les autres et que tu fais pourtant toi-même ?', null),
  ('L2-Q-006', 2, 'question', 'individual', false, 2, 'Quelle application ouvres-tu en premier le matin, et pourquoi celle-là ?', null),
  ('L2-Q-007', 2, 'question', 'individual', false, 2, 'Quel est le dernier achat fait sur un coup de tête que tu n’as jamais utilisé ?', null),
  ('L2-Q-008', 2, 'question', 'individual', false, 2, 'As-tu déjà fait semblant d’aimer un cadeau, un plat ou un film ? Raconte.', null),
  ('L2-Q-009', 2, 'question', 'individual', true, 2, 'Quelle est ta plus grande peur irrationnelle ?', null),
  ('L2-Q-010', 2, 'question', 'individual', true, 2, 'Quel compliment te fait vraiment plaisir, et lequel te met mal à l’aise ?', null),
  ('L2-Q-011', 2, 'question', 'individual', false, 2, 'Quelle résolution n’as-tu jamais réussi à tenir plus d’une semaine ?', null),
  ('L2-Q-012', 2, 'question', 'individual', true, 2, 'De quoi es-tu secrètement le plus fier ?', null),
  ('L2-Q-013', 2, 'question', 'collective', false, 2, 'Tout le monde : quelle habitude d’enfance avez-vous gardée ?', null),
  ('L2-Q-014', 2, 'question', 'collective', true, 2, 'Tout le monde : quelle est votre recherche internet la plus absurde de la semaine ?', null),
  ('L2-Q-015', 2, 'question', 'collective', false, 2, 'Tout le monde : quel est votre plaisir coupable préféré ?', null),
  ('L2-Q-016', 2, 'question', 'collective', false, 2, 'Tout le monde : pour quoi êtes-vous toujours en retard ?', null),
  ('L2-Q-017', 2, 'question', 'collective', false, 2, 'Tout le monde : quelle est la phrase fétiche que tout le monde associe à vous ?', null),
  ('L2-Q-018', 2, 'question', 'nomination', false, 2, 'Désigne le joueur qui ferait le pire colocataire, et explique pourquoi.', null),
  ('L2-Q-019', 2, 'question', 'nomination', false, 2, 'Désigne le joueur dont tu aimerais lire le journal intime, et dis pourquoi.', null),
  ('L2-Q-020', 2, 'question', 'nomination', false, 2, 'Désigne le joueur le plus susceptible de répondre « j’arrive » alors qu’il n’est pas encore habillé.', null),
  ('L2-Q-021', 2, 'question', 'nomination', false, 2, 'Désigne le joueur qui garde le mieux les secrets.', null),
  ('L2-Q-022', 2, 'question', 'individual', true, 2, 'Quel est le secret de famille le plus drôle que tu puisses raconter ?', null),
  ('L2-Q-023', 2, 'question', 'individual', false, 2, 'Quelle est la chose la plus enfantine que tu fais encore ?', null),
  ('L2-Q-024', 2, 'question', 'individual', false, 2, 'Combien de notifications non lues as-tu en ce moment, et pourquoi ?', null),
  ('L2-Q-025', 2, 'question', 'individual', true, 2, 'Quelle est ta plus grande manie quand tu es stressé ?', null),
  ('L2-Q-026', 2, 'question', 'individual', false, 2, 'Quand as-tu menti pour la dernière fois pour éviter une soirée ?', null),
  ('L2-Q-027', 2, 'question', 'individual', false, 2, 'Quel est ton rituel avant de dormir ?', null),
  ('L2-Q-028', 2, 'question', 'individual', false, 2, 'Sur quel sujet as-tu passé des heures sur internet récemment ?', null),
  ('L2-Q-029', 2, 'question', 'individual', false, 2, 'Quelle chose fais-tu différemment de tout le monde ?', null),
  ('L2-Q-030', 2, 'question', 'individual', false, 2, 'Quelle est la plus grosse bêtise que tu aies faite enfant ?', null),
  ('L2-Q-031', 2, 'question', 'individual', true, 2, 'Quel trait de caractère as-tu hérité de tes parents, malgré toi ?', null),
  ('L2-Q-032', 2, 'question', 'individual', false, 2, 'Qu’est-ce qui te fait perdre patience en moins de dix secondes ?', null),
  ('L2-Q-033', 2, 'question', 'individual', true, 2, 'Quel est ton moyen infaillible pour te remonter le moral ?', null),
  ('L2-Q-034', 2, 'question', 'collective', false, 2, 'Tout le monde : quel objet traînez-vous partout sans raison ?', null),
  ('L2-Q-035', 2, 'question', 'collective', false, 2, 'Tout le monde : de quel achat récent êtes-vous le plus fier ?', null),
  ('L2-Q-036', 2, 'question', 'collective', false, 2, 'Tout le monde : quelle est votre astuce de vie la plus utile ?', null),
  ('L2-Q-037', 2, 'question', 'collective', true, 2, 'Tout le monde : qui appelez-vous en premier quand il vous arrive quelque chose ?', null),
  ('L2-Q-038', 2, 'question', 'collective', true, 2, 'Tout le monde : de quoi avez-vous eu un peu honte la semaine dernière ?', null),
  ('L2-Q-039', 2, 'question', 'nomination', false, 2, 'Désigne le joueur le plus têtu, et donne un exemple.', null),
  ('L2-Q-040', 2, 'question', 'nomination', false, 2, 'Désigne le joueur qui a le plus d’applications inutiles sur son téléphone.', null),
  ('L2-Q-041', 2, 'question', 'nomination', false, 2, 'Désigne le joueur à qui tu confierais ton plus gros secret.', null),
  ('L2-Q-042', 2, 'question', 'nomination', false, 2, 'Désigne le joueur le plus susceptible d’enchaîner une série entière en une nuit.', null),
  ('L2-D-001', 2, 'challenge', 'individual', true, 3, 'Montre aux autres la dernière photo de ta galerie, ou décris-la en détail si tu préfères.', null),
  ('L2-D-002', 2, 'challenge', 'individual', true, 3, 'Lis à voix haute le dernier message que tu as envoyé, sans dire à qui.', null),
  ('L2-D-003', 2, 'challenge', 'individual', false, 3, 'Pendant trente secondes, réponds aux autres uniquement par des questions.', null),
  ('L2-D-004', 2, 'challenge', 'individual', false, 3, 'Mime ta routine du matin, en accéléré.', null),
  ('L2-D-005', 2, 'challenge', 'individual', false, 3, 'Donne trois anecdotes sur toi, dont une fausse. Les autres doivent trouver l’intruse.', null),
  ('L2-D-006', 2, 'challenge', 'individual', false, 3, 'Décris ta chambre comme un agent immobilier prêt à tout pour la vendre.', null),
  ('L2-D-007', 2, 'challenge', 'collective', false, 3, 'Tout le monde : révélez chacun un détail de votre journée que personne ici ne connaît.', null),
  ('L2-D-008', 2, 'challenge', 'individual', false, 3, 'Imite un des joueurs, avec bienveillance, jusqu’à ce que quelqu’un devine de qui il s’agit.', null),
  ('L2-D-009', 2, 'challenge', 'individual', false, 3, 'Fais une critique gastronomique très sérieuse de ton dernier repas.', null),
  ('L2-D-010', 2, 'challenge', 'individual', true, 3, 'Montre l’application la plus étrange de ton téléphone, ou décris-la.', null),
  ('L2-D-011', 2, 'challenge', 'individual', true, 3, 'Fais l’inventaire de ce que tu as dans tes poches ou ton sac en ce moment.', null),
  ('L2-D-012', 2, 'challenge', 'individual', false, 3, 'Raconte une anecdote de ton enfance en moins de trente secondes.', null),
  ('L2-D-013', 2, 'challenge', 'individual', false, 3, 'Imite ta propre voix au réveil.', null),
  ('L2-D-014', 2, 'challenge', 'individual', true, 3, 'Montre ton fond d’écran et raconte son histoire.', null),
  ('L2-D-015', 2, 'challenge', 'individual', true, 3, 'Lis tes trois dernières recherches de musique ou de vidéos, ou résume-les.', null),
  ('L2-D-016', 2, 'challenge', 'collective', false, 3, 'Tout le monde : donnez chacun votre humeur du jour sur 10, et expliquez pourquoi.', null),
  ('L2-D-017', 2, 'challenge', 'individual', false, 3, 'Explique un sujet que tu maîtrises en trente secondes, comme un professeur passionné.', null),
  ('L2-D-018', 2, 'challenge', 'individual', true, 3, 'Raconte ta dernière dispute pour un détail ridicule, façon tragédie grecque.', null),
  ('L2-S-001', 2, 'surprise', 'collective', false, 3, 'Le vote de la mascotte : qui est le plus susceptible d’oublier l’anniversaire de son meilleur ami ?', '{"type":"vote"}'::jsonb),
  ('L2-S-002', 2, 'surprise', 'individual', true, 3, 'Vérité éclair : la dernière chose que tu as cachée à quelqu’un, en dix secondes.', '{"type":"flash","seconds":10}'::jsonb),
  ('L2-S-003', 2, 'surprise', 'collective', false, 2, 'Tous ensemble : chacun avoue sa pire manie avec son téléphone. Si tout le monde participe, chacun gagne.', '{"type":"together"}'::jsonb),
  ('L2-S-004', 2, 'surprise', 'individual', false, 2, 'Échange de rôle : c’est toi qui poses une question curieuse au joueur de ton choix. S’il répond, vous gagnez tous les deux.', '{"type":"swap"}'::jsonb),
  ('L2-S-005', 2, 'surprise', 'individual', false, 2, 'Joker cadeau : la curiosité est récompensée. Tu récupères un joker si tu en as perdu un.', '{"type":"gift_joker"}'::jsonb),
  ('L2-S-006', 2, 'surprise', 'individual', false, 2, 'Double ou rien… sans rien : relève ta prochaine carte et tes points seront doublés.', '{"type":"double"}'::jsonb),
  ('L2-S-007', 2, 'surprise', 'collective', false, 3, 'Le vote de la mascotte : qui est le plus susceptible de répondre à un message trois jours plus tard ?', '{"type":"vote"}'::jsonb),
  ('L2-S-008', 2, 'surprise', 'individual', false, 3, 'Vérité éclair : ton plus vieux souvenir, en dix secondes.', '{"type":"flash","seconds":10}'::jsonb),
  ('L2-S-009', 2, 'surprise', 'collective', false, 2, 'Tous ensemble : montrez chacun votre émoji le plus utilisé. Si tout le monde joue le jeu, chacun gagne.', '{"type":"together"}'::jsonb),
  ('L2-S-010', 2, 'surprise', 'individual', false, 2, 'Échange de rôle : pose au joueur de ton choix la question que tu meurs d’envie de lui poser. S’il répond, vous gagnez tous les deux.', '{"type":"swap"}'::jsonb),
  ('L2-S-011', 2, 'surprise', 'individual', false, 2, 'Joker cadeau : ta curiosité plaît à la mascotte. Tu récupères un joker si tu en as perdu un.', '{"type":"gift_joker"}'::jsonb),
  ('L2-S-012', 2, 'surprise', 'individual', false, 2, 'Double ou rien… sans rien : réussis ta prochaine carte et tes points seront doublés.', '{"type":"double"}'::jsonb),
  ('L3-Q-001', 3, 'question', 'individual', true, 2, 'Raconte ton pire premier rendez-vous, sans rien enjoliver.', null),
  ('L3-Q-002', 3, 'question', 'individual', true, 2, 'Qu’est-ce qui te fait craquer en premier chez quelqu’un ?', null),
  ('L3-Q-003', 3, 'question', 'individual', true, 2, 'Quel est le message de drague le plus maladroit que tu aies envoyé ou reçu ?', null),
  ('L3-Q-004', 3, 'question', 'individual', true, 2, 'As-tu déjà eu un crush sur quelqu’un d’inaccessible ? Raconte, sans donner de nom.', null),
  ('L3-Q-005', 3, 'question', 'individual', true, 2, 'Quelle est ta technique de séduction, si tu en as une ?', null),
  ('L3-Q-006', 3, 'question', 'individual', true, 2, 'Préfères-tu faire le premier pas, ou qu’on le fasse pour toi ?', null),
  ('L3-Q-007', 3, 'question', 'individual', false, 2, 'Quel détail peut tout gâcher dès le premier rendez-vous ?', null),
  ('L3-Q-008', 3, 'question', 'individual', true, 2, 'Décris ton rendez-vous idéal, de la première à la dernière minute.', null),
  ('L3-Q-009', 3, 'question', 'individual', true, 2, 'Quelle est la chose la plus romantique qu’on ait faite pour toi ?', null),
  ('L3-Q-010', 3, 'question', 'individual', true, 2, 'As-tu déjà été en couple surtout pour ne pas être seul ?', null),
  ('L3-Q-011', 3, 'question', 'individual', true, 2, 'Quel est ton plus grand « red flag » amoureux… chez toi ?', null),
  ('L3-Q-012', 3, 'question', 'individual', true, 2, 'Qu’est-ce qui t’a le plus appris sur l’amour jusqu’ici ?', null),
  ('L3-Q-013', 3, 'question', 'collective', false, 2, 'Tout le monde : quel est votre langage de l’amour : les mots, les gestes, les cadeaux, le temps ou les attentions ?', null),
  ('L3-Q-014', 3, 'question', 'collective', true, 2, 'Tout le monde : à quel âge avez-vous eu votre premier vrai crush ?', null),
  ('L3-Q-015', 3, 'question', 'collective', false, 2, 'Tout le monde : quelle célébrité vous fait craquer depuis toujours ?', null),
  ('L3-Q-016', 3, 'question', 'collective', false, 2, 'Tout le monde : quelle est la phrase d’accroche la plus nulle que vous connaissez ?', null),
  ('L3-Q-017', 3, 'question', 'collective', true, 2, 'Tout le monde : quel est votre plus beau souvenir de rendez-vous ?', null),
  ('L3-Q-018', 3, 'question', 'nomination', false, 2, 'Désigne le joueur qui serait le meilleur séducteur ou la meilleure séductrice, et explique pourquoi.', null),
  ('L3-Q-019', 3, 'question', 'nomination', false, 2, 'Désigne le joueur à qui tu demanderais conseil avant un premier rendez-vous.', null),
  ('L3-Q-020', 3, 'question', 'nomination', false, 2, 'Désigne le joueur qui tombe amoureux le plus vite, d’après toi.', null),
  ('L3-Q-021', 3, 'question', 'nomination', false, 2, 'Désigne le joueur qui a le sourire le plus craquant.', null),
  ('L3-Q-022', 3, 'question', 'individual', true, 2, 'Quel compliment t’a fait le plus d’effet ?', null),
  ('L3-Q-023', 3, 'question', 'individual', true, 2, 'Qu’est-ce qui te rend jaloux en amour, même un peu ?', null),
  ('L3-Q-024', 3, 'question', 'individual', false, 2, 'Pour séduire, plutôt message vocal, SMS ou appel ?', null),
  ('L3-Q-025', 3, 'question', 'individual', true, 2, 'Quelle qualité cherches-tu avant tout chez un partenaire ?', null),
  ('L3-Q-026', 3, 'question', 'individual', true, 2, 'As-tu déjà eu un coup de cœur au premier regard ? Raconte.', null),
  ('L3-Q-027', 3, 'question', 'individual', true, 2, 'Quel est le geste le plus mignon que tu aies fait pour quelqu’un ?', null),
  ('L3-Q-028', 3, 'question', 'individual', true, 2, 'Quelle chanson te rappelle une histoire d’amour passée ?', null),
  ('L3-Q-029', 3, 'question', 'individual', true, 2, 'Combien de temps attends-tu avant de répondre à quelqu’un qui te plaît ?', null),
  ('L3-Q-030', 3, 'question', 'individual', true, 2, 'Quel est ton type, en trois mots ?', null),
  ('L3-Q-031', 3, 'question', 'individual', true, 2, 'As-tu déjà écrit une lettre ou un poème d’amour ?', null),
  ('L3-Q-032', 3, 'question', 'individual', true, 2, 'Qu’est-ce qui te fait fondre instantanément ?', null),
  ('L3-Q-033', 3, 'question', 'individual', false, 2, 'Quelle est la pire excuse qu’on t’ait donnée pour annuler un rendez-vous ?', null),
  ('L3-Q-034', 3, 'question', 'collective', false, 2, 'Tout le monde : le premier pas, plutôt par message ou en face ?', null),
  ('L3-Q-035', 3, 'question', 'collective', false, 2, 'Tout le monde : quel film d’amour vous a le plus marqués ?', null),
  ('L3-Q-036', 3, 'question', 'collective', true, 2, 'Tout le monde : quel est votre petit geste romantique préféré ?', null),
  ('L3-Q-037', 3, 'question', 'collective', true, 2, 'Tout le monde : avez-vous déjà joué les confidents pour le crush de quelqu’un d’autre ?', null),
  ('L3-Q-038', 3, 'question', 'collective', false, 2, 'Tout le monde : quel est le pire endroit pour un premier rendez-vous ?', null),
  ('L3-Q-039', 3, 'question', 'nomination', false, 2, 'Désigne le joueur qui écrirait les plus beaux messages d’amour.', null),
  ('L3-Q-040', 3, 'question', 'nomination', false, 2, 'Désigne le joueur le plus susceptible de craquer pour un serveur ou une serveuse.', null),
  ('L3-Q-041', 3, 'question', 'nomination', false, 2, 'Désigne le joueur qui serait le plus romantique en couple.', null),
  ('L3-Q-042', 3, 'question', 'nomination', false, 2, 'Désigne le joueur qui ferait le meilleur entremetteur.', null),
  ('L3-D-001', 3, 'challenge', 'individual', false, 3, 'Fais un compliment sincère à chaque joueur, une phrase chacun.', null),
  ('L3-D-002', 3, 'challenge', 'individual', false, 3, 'Déclare ta flamme à ton plat préféré, avec toute la passion dont tu es capable.', null),
  ('L3-D-003', 3, 'challenge', 'individual', true, 3, 'Lis le dernier message que tu as envoyé à une personne qui te plaît, ou résume-le si tu préfères.', null),
  ('L3-D-004', 3, 'challenge', 'individual', true, 3, 'Montre ton émoji préféré pour flirter et explique comment tu t’en sers.', null),
  ('L3-D-005', 3, 'challenge', 'individual', true, 3, 'Improvise une phrase d’accroche pour le joueur de ton choix. Bonus si elle fait rire.', null),
  ('L3-D-006', 3, 'challenge', 'individual', true, 3, 'Raconte, mise en scène comprise, comment tu aimerais qu’on te déclare sa flamme.', null),
  ('L3-D-007', 3, 'challenge', 'collective', true, 3, 'Tout le monde : notez-vous de 1 à 10 sur votre talent pour flirter, et justifiez votre note.', null),
  ('L3-D-008', 3, 'challenge', 'individual', false, 3, 'Mime en trente secondes un premier rendez-vous qui tourne mal.', null),
  ('L3-D-009', 3, 'challenge', 'individual', false, 3, 'Fais la voix off d’une scène de film romantique avec ce qui se passe autour de toi.', null),
  ('L3-D-010', 3, 'challenge', 'individual', false, 3, 'Fais une déclaration d’amour à ton téléphone.', null),
  ('L3-D-011', 3, 'challenge', 'individual', true, 3, 'Fais un compliment au joueur de ton choix, uniquement avec des émojis.', null),
  ('L3-D-012', 3, 'challenge', 'individual', true, 3, 'Décris ton crush idéal comme une fiche de personnage de jeu vidéo : atouts, charme, défauts.', null),
  ('L3-D-013', 3, 'challenge', 'individual', true, 3, 'Rejoue ton premier rendez-vous en accéléré.', null),
  ('L3-D-014', 3, 'challenge', 'individual', true, 3, 'Montre ta façon de flirter, sans retenue.', null),
  ('L3-D-015', 3, 'challenge', 'individual', false, 3, 'Invente un surnom affectueux pour chaque joueur.', null),
  ('L3-D-016', 3, 'challenge', 'collective', false, 3, 'Tout le monde : votez pour le joueur qui a le plus de style ce soir.', null),
  ('L3-D-017', 3, 'challenge', 'individual', false, 3, 'Compose un petit poème romantique de trois lignes en trente secondes, puis lis-le.', null),
  ('L3-D-018', 3, 'challenge', 'individual', false, 3, 'Lis une phrase de ton choix avec la voix la plus séduisante possible.', null),
  ('L3-S-001', 3, 'surprise', 'collective', false, 3, 'Le vote de la mascotte : qui est le plus susceptible de tomber amoureux en vacances ?', '{"type":"vote"}'::jsonb),
  ('L3-S-002', 3, 'surprise', 'individual', true, 3, 'Vérité éclair : le prénom de ton premier crush, en dix secondes.', '{"type":"flash","seconds":10}'::jsonb),
  ('L3-S-003', 3, 'surprise', 'collective', true, 2, 'Tous ensemble : racontez chacun votre premier baiser en une seule phrase. Si tout le monde participe, chacun gagne.', '{"type":"together"}'::jsonb),
  ('L3-S-004', 3, 'surprise', 'individual', false, 2, 'Échange de rôle : pose la question romantique de ton choix au joueur de ton choix. S’il répond, vous gagnez tous les deux.', '{"type":"swap"}'::jsonb),
  ('L3-S-005', 3, 'surprise', 'individual', false, 2, 'Joker cadeau : la mascotte a un faible pour toi. Tu récupères un joker si tu en as perdu un.', '{"type":"gift_joker"}'::jsonb),
  ('L3-S-006', 3, 'surprise', 'individual', false, 2, 'Double ou rien… sans rien : relève ta prochaine carte et tes points seront doublés.', '{"type":"double"}'::jsonb),
  ('L3-S-007', 3, 'surprise', 'collective', false, 3, 'Le vote de la mascotte : qui est le plus susceptible d’envoyer un message à minuit ?', '{"type":"vote"}'::jsonb),
  ('L3-S-008', 3, 'surprise', 'individual', true, 3, 'Vérité éclair : le dernier compliment que tu as fait, en dix secondes.', '{"type":"flash","seconds":10}'::jsonb),
  ('L3-S-009', 3, 'surprise', 'collective', true, 2, 'Tous ensemble : notez votre charme de ce soir de 1 à 10. Si tout le monde joue le jeu, chacun gagne.', '{"type":"together"}'::jsonb),
  ('L3-S-010', 3, 'surprise', 'individual', false, 2, 'Échange de rôle : pose au joueur de ton choix une question sur sa vie amoureuse. S’il répond, vous gagnez tous les deux.', '{"type":"swap"}'::jsonb),
  ('L3-S-011', 3, 'surprise', 'individual', false, 2, 'Joker cadeau : la mascotte a craqué pour toi. Tu récupères un joker si tu en as perdu un.', '{"type":"gift_joker"}'::jsonb),
  ('L3-S-012', 3, 'surprise', 'individual', false, 2, 'Double ou rien… sans rien : réussis ta prochaine carte et tes points seront doublés.', '{"type":"double"}'::jsonb),
  ('L4-Q-001', 4, 'question', 'individual', true, 2, 'Quelle opinion impopulaire défends-tu en secret ?', null),
  ('L4-Q-002', 4, 'question', 'individual', true, 2, 'Quelle est la situation la plus gênante que tu aies vécue devant un inconnu ?', null),
  ('L4-Q-003', 4, 'question', 'individual', true, 2, 'Qu’est-ce que tu ne pardonnerais jamais dans une relation ?', null),
  ('L4-Q-004', 4, 'question', 'individual', true, 2, 'Quel est le plus gros mensonge que tu aies dit pour te sortir d’une situation ?', null),
  ('L4-Q-005', 4, 'question', 'individual', true, 2, 'As-tu déjà regretté une rupture ? Pourquoi ?', null),
  ('L4-Q-006', 4, 'question', 'individual', true, 2, 'Quelle critique t’a vraiment touché, et pourquoi ?', null),
  ('L4-Q-007', 4, 'question', 'individual', true, 2, 'Sur quel sujet changes-tu d’avis selon la personne en face de toi ?', null),
  ('L4-Q-008', 4, 'question', 'individual', true, 2, 'Quel est ton plus grand complexe, et comment vis-tu avec ?', null),
  ('L4-Q-009', 4, 'question', 'individual', true, 2, 'Que fais-tu en cachette et n’assumerais-tu jamais en public ?', null),
  ('L4-Q-010', 4, 'question', 'individual', true, 2, 'Qu’as-tu appris de ta dernière rupture ou de ta dernière grosse déception ?', null),
  ('L4-Q-011', 4, 'question', 'individual', true, 2, 'Quelle est la chose la plus jalouse que tu aies faite ?', null),
  ('L4-Q-012', 4, 'question', 'individual', true, 2, 'À quel moment t’es-tu senti le plus vulnérable ces derniers temps ?', null),
  ('L4-Q-013', 4, 'question', 'collective', false, 2, 'Tout le monde : quel sujet évitez-vous absolument aux repas de famille ?', null),
  ('L4-Q-014', 4, 'question', 'collective', true, 2, 'Tout le monde : quel est votre plus gros défaut, sans détour ?', null),
  ('L4-Q-015', 4, 'question', 'collective', true, 2, 'Tout le monde : quand avez-vous pleuré pour la dernière fois, et pourquoi ?', null),
  ('L4-Q-016', 4, 'question', 'collective', true, 2, 'Tout le monde : jaloux, possessif ou indépendant : où vous situez-vous vraiment ?', null),
  ('L4-Q-017', 4, 'question', 'collective', false, 2, 'Tout le monde : qu’est-ce qui est surcoté selon vous, alors que tout le monde adore ?', null),
  ('L4-Q-018', 4, 'question', 'nomination', false, 2, 'Désigne le joueur le plus susceptible de lire les messages de son partenaire, et explique pourquoi.', null),
  ('L4-Q-019', 4, 'question', 'nomination', false, 2, 'Désigne le joueur dont l’avis compte le plus pour toi.', null),
  ('L4-Q-020', 4, 'question', 'nomination', false, 2, 'Désigne le joueur qui cache le mieux ses émotions.', null),
  ('L4-Q-021', 4, 'question', 'nomination', false, 2, 'Désigne le joueur avec qui tu partirais en voyage demain, et dis pourquoi.', null),
  ('L4-Q-022', 4, 'question', 'individual', true, 2, 'Quelle est la chose la plus égoïste que tu aies faite récemment ?', null),
  ('L4-Q-023', 4, 'question', 'individual', true, 2, 'Quel jugement as-tu porté sur quelqu’un et regrettes-tu aujourd’hui ?', null),
  ('L4-Q-024', 4, 'question', 'individual', true, 2, 'As-tu déjà trahi un secret ? Raconte, sans nom.', null),
  ('L4-Q-025', 4, 'question', 'individual', true, 2, 'Qu’est-ce que tu n’oses pas dire à tes parents ?', null),
  ('L4-Q-026', 4, 'question', 'individual', true, 2, 'Sur quoi as-tu changé d’avis récemment, et qu’est-ce qui t’a fait changer ?', null),
  ('L4-Q-027', 4, 'question', 'individual', true, 2, 'Quelle erreur refais-tu sans cesse ?', null),
  ('L4-Q-028', 4, 'question', 'individual', true, 2, 'Quelle est ta conviction la plus tranchée sur l’amitié ?', null),
  ('L4-Q-029', 4, 'question', 'individual', true, 2, 'As-tu déjà disparu sans prévenir d’une conversation ou d’une relation ? Pourquoi ?', null),
  ('L4-Q-030', 4, 'question', 'individual', true, 2, 'Qu’est-ce qui te met mal à l’aise chez toi-même ?', null),
  ('L4-Q-031', 4, 'question', 'individual', true, 2, 'Quand t’es-tu senti vraiment seul pour la dernière fois ?', null),
  ('L4-Q-032', 4, 'question', 'individual', false, 2, 'Quelle rumeur flatteuse aimerais-tu voir circuler sur toi ?', null),
  ('L4-Q-033', 4, 'question', 'individual', true, 2, 'Qu’est-ce que tu regrettes de ne pas avoir dit à quelqu’un ?', null),
  ('L4-Q-034', 4, 'question', 'collective', true, 2, 'Tout le monde : quelle est votre pire habitude en couple ou en amitié ?', null),
  ('L4-Q-035', 4, 'question', 'collective', false, 2, 'Tout le monde : quelle croyance de jeunesse avez-vous abandonnée ?', null),
  ('L4-Q-036', 4, 'question', 'collective', true, 2, 'Tout le monde : qu’est-ce qui vous inquiète le plus pour l’avenir ?', null),
  ('L4-Q-037', 4, 'question', 'collective', true, 2, 'Tout le monde : quel reproche vous fait-on le plus souvent ?', null),
  ('L4-Q-038', 4, 'question', 'collective', false, 2, 'Tout le monde : quelle règle de politesse trouvez-vous absurde ?', null),
  ('L4-Q-039', 4, 'question', 'nomination', false, 2, 'Désigne le joueur le plus diplomate, et explique pourquoi.', null),
  ('L4-Q-040', 4, 'question', 'nomination', false, 2, 'Désigne le joueur qui assume le mieux ses opinions.', null),
  ('L4-Q-041', 4, 'question', 'nomination', false, 2, 'Désigne le joueur à qui tu demanderais un avis honnête sur ton look.', null),
  ('L4-Q-042', 4, 'question', 'nomination', false, 2, 'Désigne le joueur le plus susceptible de tout plaquer pour partir à l’autre bout du monde.', null),
  ('L4-D-001', 4, 'challenge', 'individual', true, 3, 'Ouvre ton historique de recherche et lis à voix haute la troisième recherche.', null),
  ('L4-D-002', 4, 'challenge', 'individual', true, 3, 'Montre les trois derniers émojis que tu as utilisés et explique le contexte de chacun.', null),
  ('L4-D-003', 4, 'challenge', 'individual', true, 3, 'Raconte une anecdote gênante que personne ici ne connaît.', null),
  ('L4-D-004', 4, 'challenge', 'individual', true, 3, 'Pendant une minute, réponds sans filtre à toutes les questions des autres.', null),
  ('L4-D-005', 4, 'challenge', 'individual', true, 3, 'Présente ton dernier achat en ligne comme s’il s’agissait d’un aveu au tribunal.', null),
  ('L4-D-006', 4, 'challenge', 'individual', true, 3, 'Dis à chaque joueur une chose vraie que tu n’as jamais osé lui dire, en restant bienveillant.', null),
  ('L4-D-007', 4, 'challenge', 'collective', false, 3, 'Tout le monde : lancez chacun une opinion qui divise, puis débat express de trente secondes.', null),
  ('L4-D-008', 4, 'challenge', 'individual', true, 3, 'Montre ta dernière capture d’écran, ou explique pourquoi tu refuses.', null),
  ('L4-D-009', 4, 'challenge', 'individual', true, 3, 'Rejoue ta propre réaction quand tu reçois un message d’une personne qui te plaît.', null),
  ('L4-D-010', 4, 'challenge', 'individual', true, 3, 'Montre le dernier message reçu de ta famille, ou résume-le.', null),
  ('L4-D-011', 4, 'challenge', 'individual', false, 3, 'Défends pendant trente secondes une opinion que tu ne partages pas du tout.', null),
  ('L4-D-012', 4, 'challenge', 'individual', true, 3, 'Raconte ton plus gros fou rire au mauvais moment.', null),
  ('L4-D-013', 4, 'challenge', 'individual', true, 3, 'Résume ta pire habitude en trois mots, puis explique-la.', null),
  ('L4-D-014', 4, 'challenge', 'individual', true, 3, 'Accepte une question de chaque joueur, et réponds sans détour.', null),
  ('L4-D-015', 4, 'challenge', 'individual', true, 3, 'Montre ton temps d’écran de la semaine et commente-le.', null),
  ('L4-D-016', 4, 'challenge', 'collective', true, 3, 'Tout le monde : confiez chacun un petit plaisir dont vous avez un peu honte.', null),
  ('L4-D-017', 4, 'challenge', 'individual', true, 3, 'Raconte la dernière fois que tu as été pris la main dans le sac.', null),
  ('L4-D-018', 4, 'challenge', 'individual', false, 3, 'Fais un compliment sincère au joueur avec qui tu es le plus souvent en désaccord.', null),
  ('L4-S-001', 4, 'surprise', 'collective', false, 3, 'Le vote de la mascotte : qui ment le mieux autour de cette table ?', '{"type":"vote"}'::jsonb),
  ('L4-S-002', 4, 'surprise', 'individual', true, 3, 'Vérité éclair : ta plus grande honte de l’année, en dix secondes.', '{"type":"flash","seconds":10}'::jsonb),
  ('L4-S-003', 4, 'surprise', 'collective', true, 2, 'Tous ensemble : chacun avoue un petit secret. Si tout le monde joue le jeu, chacun gagne.', '{"type":"together"}'::jsonb),
  ('L4-S-004', 4, 'surprise', 'individual', false, 2, 'Échange de rôle : pose la question sans filtre de ton choix au joueur de ton choix. S’il répond, vous gagnez tous les deux.', '{"type":"swap"}'::jsonb),
  ('L4-S-005', 4, 'surprise', 'individual', false, 2, 'Joker cadeau : même sans filtre, la mascotte est généreuse. Tu récupères un joker si tu en as perdu un.', '{"type":"gift_joker"}'::jsonb),
  ('L4-S-006', 4, 'surprise', 'individual', false, 2, 'Double ou rien… sans rien : relève ta prochaine carte et tes points seront doublés.', '{"type":"double"}'::jsonb),
  ('L4-S-007', 4, 'surprise', 'collective', false, 3, 'Le vote de la mascotte : qui garderait le moins bien un secret ce soir ?', '{"type":"vote"}'::jsonb),
  ('L4-S-008', 4, 'surprise', 'individual', true, 3, 'Vérité éclair : ta dernière grosse colère, en dix secondes.', '{"type":"flash","seconds":10}'::jsonb),
  ('L4-S-009', 4, 'surprise', 'collective', true, 2, 'Tous ensemble : révélez votre plus grand défaut en un mot. Si tout le monde joue le jeu, chacun gagne.', '{"type":"together"}'::jsonb),
  ('L4-S-010', 4, 'surprise', 'individual', false, 2, 'Échange de rôle : pose au joueur de ton choix la question qu’il redoute. S’il répond, vous gagnez tous les deux.', '{"type":"swap"}'::jsonb),
  ('L4-S-011', 4, 'surprise', 'individual', false, 2, 'Joker cadeau : la franchise paie. Tu récupères un joker si tu en as perdu un.', '{"type":"gift_joker"}'::jsonb),
  ('L4-S-012', 4, 'surprise', 'individual', false, 2, 'Double ou rien… sans rien : réussis ta prochaine carte et tes points seront doublés.', '{"type":"double"}'::jsonb),
  ('L5-Q-001', 5, 'question', 'individual', true, 2, 'Quel message regrettes-tu le plus d’avoir envoyé ?', null),
  ('L5-Q-002', 5, 'question', 'individual', true, 2, 'Quel rêve romantique n’as-tu encore jamais réalisé ?', null),
  ('L5-Q-003', 5, 'question', 'individual', true, 2, 'Quelle est la chose la plus audacieuse que tu aies faite par amour ou par attirance ?', null),
  ('L5-Q-004', 5, 'question', 'individual', true, 2, 'Dilemme : connaître toutes les pensées de ton partenaire, ou qu’il connaisse toutes les tiennes ?', null),
  ('L5-Q-005', 5, 'question', 'individual', true, 2, 'Qu’est-ce qui te rend irrésistible, selon toi ?', null),
  ('L5-Q-006', 5, 'question', 'individual', true, 2, 'As-tu déjà été attiré par quelqu’un qui n’aurait pas dû te plaire ? Raconte, sans nom.', null),
  ('L5-Q-007', 5, 'question', 'individual', true, 2, 'Quelle limite ne franchirais-tu jamais en couple ?', null),
  ('L5-Q-008', 5, 'question', 'individual', true, 2, 'Dilemme : revivre ton premier amour, ou rencontrer le grand amour demain ?', null),
  ('L5-Q-009', 5, 'question', 'individual', true, 2, 'Quelle est la chose la plus intime que tu es prêt à partager ce soir ?', null),
  ('L5-Q-010', 5, 'question', 'individual', true, 2, 'À quel moment de ta vie t’es-tu senti le plus séduisant ?', null),
  ('L5-Q-011', 5, 'question', 'individual', true, 2, 'Dilemme : un dernier rendez-vous avec ton ex, ou un premier rendez-vous avec un inconnu parfait ?', null),
  ('L5-Q-012', 5, 'question', 'individual', true, 2, 'Qu’est-ce que tu n’as jamais osé demander à quelqu’un qui te plaisait ?', null),
  ('L5-Q-013', 5, 'question', 'collective', true, 2, 'Tout le monde : quel est le lieu le plus insolite de votre premier baiser ?', null),
  ('L5-Q-014', 5, 'question', 'collective', true, 2, 'Tout le monde : qu’est-ce qui vous attire physiquement en premier chez quelqu’un ?', null),
  ('L5-Q-015', 5, 'question', 'collective', true, 2, 'Tout le monde : jusqu’où iriez-vous pour reconquérir quelqu’un ?', null),
  ('L5-Q-016', 5, 'question', 'collective', true, 2, 'Tout le monde : quel secret êtes-vous prêt à révéler ce soir ?', null),
  ('L5-Q-017', 5, 'question', 'collective', true, 2, 'Tout le monde : coup de foudre ou amour qui se construit, à quoi croyez-vous vraiment ?', null),
  ('L5-Q-018', 5, 'question', 'nomination', true, 2, 'Désigne le joueur qui a le plus de charme selon toi, et dis ce qui te fait penser ça.', null),
  ('L5-Q-019', 5, 'question', 'nomination', false, 2, 'Désigne le joueur qui garde le secret le plus intrigant, d’après toi.', null),
  ('L5-Q-020', 5, 'question', 'nomination', true, 2, 'Désigne le joueur avec qui tu passerais une soirée sur une île déserte, et justifie ton choix.', null),
  ('L5-Q-021', 5, 'question', 'nomination', false, 2, 'Désigne le joueur le plus susceptible d’avoir une vie amoureuse secrète.', null),
  ('L5-Q-022', 5, 'question', 'individual', true, 2, 'Quel est le message le plus audacieux que tu aies envoyé à quelqu’un qui te plaisait ?', null),
  ('L5-Q-023', 5, 'question', 'individual', true, 2, 'Qu’est-ce qui te fait perdre tous tes moyens chez quelqu’un ?', null),
  ('L5-Q-024', 5, 'question', 'individual', true, 2, 'Dilemme : un amour passionné mais compliqué, ou une relation calme et sûre ?', null),
  ('L5-Q-025', 5, 'question', 'individual', true, 2, 'As-tu déjà eu des sentiments pour un ami ou une amie ? Raconte, sans nom.', null),
  ('L5-Q-026', 5, 'question', 'individual', true, 2, 'Quelle est la chose la plus folle que tu ferais pour un premier rendez-vous ?', null),
  ('L5-Q-027', 5, 'question', 'individual', true, 2, 'Quel est ton plus grand point faible en séduction ?', null),
  ('L5-Q-028', 5, 'question', 'individual', true, 2, 'Dilemme : tout savoir du passé amoureux de ton partenaire, ou n’en rien savoir ?', null),
  ('L5-Q-029', 5, 'question', 'individual', true, 2, 'Quel est le moment le plus intense que tu aies partagé avec quelqu’un, sans entrer dans les détails ?', null),
  ('L5-Q-030', 5, 'question', 'individual', true, 2, 'Quelle est ta plus grande insécurité en amour ?', null),
  ('L5-Q-031', 5, 'question', 'individual', true, 2, 'Dilemme : avouer tes sentiments au risque de perdre une amitié, ou te taire pour toujours ?', null),
  ('L5-Q-032', 5, 'question', 'individual', true, 2, 'Quel rendez-vous t’a donné des papillons dans le ventre ?', null),
  ('L5-Q-033', 5, 'question', 'individual', true, 2, 'Qu’aimerais-tu qu’on remarque chez toi sans que tu aies à le dire ?', null),
  ('L5-Q-034', 5, 'question', 'collective', true, 2, 'Tout le monde : quel est votre voyage rêvé à deux ?', null),
  ('L5-Q-035', 5, 'question', 'collective', true, 2, 'Tout le monde : le baiser parfait, c’est où et quand ?', null),
  ('L5-Q-036', 5, 'question', 'collective', true, 2, 'Tout le monde : quel est votre plus grand regret amoureux ?', null),
  ('L5-Q-037', 5, 'question', 'collective', true, 2, 'Tout le monde : quelle est la chose la plus audacieuse que vous oseriez ce soir ?', null),
  ('L5-Q-038', 5, 'question', 'collective', true, 2, 'Tout le monde : quel mot vous décrit le mieux en amour ?', null),
  ('L5-Q-039', 5, 'question', 'nomination', true, 2, 'Désigne le joueur dont tu aimerais connaître le passé amoureux.', null),
  ('L5-Q-040', 5, 'question', 'nomination', false, 2, 'Désigne le joueur le plus susceptible de faire une déclaration en public.', null),
  ('L5-Q-041', 5, 'question', 'nomination', false, 2, 'Désigne le joueur qui cache le mieux son jeu en séduction.', null),
  ('L5-Q-042', 5, 'question', 'nomination', false, 2, 'Désigne le joueur à qui tu confierais l’organisation de ton rendez-vous parfait.', null),
  ('L5-D-001', 5, 'challenge', 'individual', true, 3, 'Dilemme : montrer ta dernière recherche internet ou ta dernière photo. Choisis, et assume.', null),
  ('L5-D-002', 5, 'challenge', 'individual', true, 3, 'Fais au joueur de ton choix le compliment le plus audacieux possible, tout en restant respectueux.', null),
  ('L5-D-003', 5, 'challenge', 'individual', true, 3, 'Décris en trois mots ce que tu ressens pour la personne qui occupe tes pensées en ce moment.', null),
  ('L5-D-004', 5, 'challenge', 'individual', true, 3, 'Fais une déclaration enflammée et théâtrale au joueur suivant dans l’ordre du jeu.', null),
  ('L5-D-005', 5, 'challenge', 'individual', true, 3, 'Raconte ton souvenir le plus romantique, avec le plus de détails possible et rien d’explicite.', null),
  ('L5-D-006', 5, 'challenge', 'individual', true, 3, 'Regarde le joueur de ton choix dans les yeux pendant trente secondes, en vrai ou à la caméra, sans rire.', null),
  ('L5-D-007', 5, 'challenge', 'collective', true, 3, 'Tout le monde : révélez chacun votre plus grand « red flag » assumé.', null),
  ('L5-D-008', 5, 'challenge', 'individual', true, 3, 'Lis à voix haute la dernière note de ton téléphone, ou invente-en une plus scandaleuse.', null),
  ('L5-D-009', 5, 'challenge', 'individual', true, 3, 'Révèle quelque chose que tu n’as jamais dit à personne ici.', null),
  ('L5-D-010', 5, 'challenge', 'individual', true, 3, 'Raconte ton premier baiser comme une scène de film, en trente secondes.', null),
  ('L5-D-011', 5, 'challenge', 'individual', true, 3, 'Dis ce que tu trouves le plus séduisant chez chaque joueur, en un mot.', null),
  ('L5-D-012', 5, 'challenge', 'individual', true, 3, 'Lis le message le plus romantique de ton téléphone, ou résume-le.', null),
  ('L5-D-013', 5, 'challenge', 'individual', true, 3, 'Dilemme : révéler le prénom de ton dernier crush, ou résumer ta dernière conversation privée. Choisis, et assume.', null),
  ('L5-D-014', 5, 'challenge', 'individual', true, 3, 'Murmure une phrase énigmatique au joueur de ton choix, en vrai ou au micro.', null),
  ('L5-D-015', 5, 'challenge', 'individual', true, 3, 'Raconte le rêve le plus troublant que tu aies fait, sans rien d’explicite.', null),
  ('L5-D-016', 5, 'challenge', 'collective', true, 3, 'Tout le monde : décrivez chacun votre type en trois mots.', null),
  ('L5-D-017', 5, 'challenge', 'individual', true, 3, 'Choisis un joueur et décris votre rendez-vous parfait, purement imaginaire.', null),
  ('L5-D-018', 5, 'challenge', 'individual', true, 3, 'Révèle la question que tu redoutais le plus ce soir, et réponds-y.', null),
  ('L5-S-001', 5, 'surprise', 'collective', false, 3, 'Le vote de la mascotte : qui est le plus susceptible d’écrire à son ex ce soir ?', '{"type":"vote"}'::jsonb),
  ('L5-S-002', 5, 'surprise', 'individual', true, 3, 'Vérité éclair : ton secret le mieux gardé, en dix secondes.', '{"type":"flash","seconds":10}'::jsonb),
  ('L5-S-003', 5, 'surprise', 'collective', true, 2, 'Tous ensemble : racontez chacun votre rêve le plus étrange de ces derniers mois. Si tout le monde participe, chacun gagne.', '{"type":"together"}'::jsonb),
  ('L5-S-004', 5, 'surprise', 'individual', false, 2, 'Échange de rôle : pose la question la plus audacieuse de ton choix au joueur de ton choix. S’il répond, vous gagnez tous les deux.', '{"type":"swap"}'::jsonb),
  ('L5-S-005', 5, 'surprise', 'individual', false, 2, 'Joker cadeau : tu en auras besoin ici. Tu récupères un joker si tu en as perdu un.', '{"type":"gift_joker"}'::jsonb),
  ('L5-S-006', 5, 'surprise', 'individual', false, 2, 'Double ou rien… sans rien : relève ta prochaine carte et tes points seront doublés.', '{"type":"double"}'::jsonb),
  ('L5-S-007', 5, 'surprise', 'collective', false, 3, 'Le vote de la mascotte : qui a le plus de secrets amoureux autour de cette table ?', '{"type":"vote"}'::jsonb),
  ('L5-S-008', 5, 'surprise', 'individual', true, 3, 'Vérité éclair : la dernière personne qui t’a fait rougir, en dix secondes. Le prénom est facultatif.', '{"type":"flash","seconds":10}'::jsonb),
  ('L5-S-009', 5, 'surprise', 'collective', true, 2, 'Tous ensemble : avouez la carte que vous redoutiez le plus. Si tout le monde joue le jeu, chacun gagne.', '{"type":"together"}'::jsonb),
  ('L5-S-010', 5, 'surprise', 'individual', false, 2, 'Échange de rôle : pose la question la plus audacieuse possible au joueur de ton choix. S’il répond, vous gagnez tous les deux.', '{"type":"swap"}'::jsonb),
  ('L5-S-011', 5, 'surprise', 'individual', false, 2, 'Joker cadeau : la zone rouge est généreuse ce soir. Tu récupères un joker si tu en as perdu un.', '{"type":"gift_joker"}'::jsonb),
  ('L5-S-012', 5, 'surprise', 'individual', false, 2, 'Double ou rien… sans rien : réussis ta prochaine carte et tes points seront doublés.', '{"type":"double"}'::jsonb),
  ('TB-001', 0, 'tiebreak', 'collective', false, 0, 'Le premier qui fait rire l’autre a perdu. Les autres joueurs arbitrent.', null),
  ('TB-002', 0, 'tiebreak', 'collective', false, 0, 'Citez à tour de rôle des mots qui commencent par « in ». Le premier qui sèche a perdu.', null),
  ('TB-003', 0, 'tiebreak', 'collective', false, 0, 'Faites chacun votre meilleure imitation de la mascotte. Les autres joueurs votent.', null),
  ('TB-004', 0, 'tiebreak', 'collective', false, 0, 'Racontez chacun une blague en dix secondes. Les autres joueurs votent pour la meilleure.', null),
  ('TB-005', 0, 'tiebreak', 'collective', false, 0, 'Résumez chacun la partie en une seule phrase. Les autres joueurs votent.', null),
  ('TB-006', 0, 'tiebreak', 'collective', false, 0, 'Concours de regard : le premier qui cligne des yeux a perdu.', null)
on conflict (id) do update set
  level = excluded.level, kind = excluded.kind, format = excluded.format, is_personal = excluded.is_personal,
  points = excluded.points, text = excluded.text, effect = excluded.effect, active = true;

-- Cartes retirées des fichiers : désactivées (jamais supprimées, pour ne pas casser une partie en cours)
update public.cards set active = false where id not in ('L1-Q-001', 'L1-Q-002', 'L1-Q-003', 'L1-Q-004', 'L1-Q-005', 'L1-Q-006', 'L1-Q-007', 'L1-Q-008', 'L1-Q-009', 'L1-Q-010', 'L1-Q-011', 'L1-Q-012', 'L1-Q-013', 'L1-Q-014', 'L1-Q-015', 'L1-Q-016', 'L1-Q-017', 'L1-Q-018', 'L1-Q-019', 'L1-Q-020', 'L1-Q-021', 'L1-Q-022', 'L1-Q-023', 'L1-Q-024', 'L1-Q-025', 'L1-Q-026', 'L1-Q-027', 'L1-Q-028', 'L1-Q-029', 'L1-Q-030', 'L1-Q-031', 'L1-Q-032', 'L1-Q-033', 'L1-Q-034', 'L1-Q-035', 'L1-Q-036', 'L1-Q-037', 'L1-Q-038', 'L1-Q-039', 'L1-Q-040', 'L1-Q-041', 'L1-Q-042', 'L1-D-001', 'L1-D-002', 'L1-D-003', 'L1-D-004', 'L1-D-005', 'L1-D-006', 'L1-D-007', 'L1-D-008', 'L1-D-009', 'L1-D-010', 'L1-D-011', 'L1-D-012', 'L1-D-013', 'L1-D-014', 'L1-D-015', 'L1-D-016', 'L1-D-017', 'L1-D-018', 'L1-S-001', 'L1-S-002', 'L1-S-003', 'L1-S-004', 'L1-S-005', 'L1-S-006', 'L1-S-007', 'L1-S-008', 'L1-S-009', 'L1-S-010', 'L1-S-011', 'L1-S-012', 'L2-Q-001', 'L2-Q-002', 'L2-Q-003', 'L2-Q-004', 'L2-Q-005', 'L2-Q-006', 'L2-Q-007', 'L2-Q-008', 'L2-Q-009', 'L2-Q-010', 'L2-Q-011', 'L2-Q-012', 'L2-Q-013', 'L2-Q-014', 'L2-Q-015', 'L2-Q-016', 'L2-Q-017', 'L2-Q-018', 'L2-Q-019', 'L2-Q-020', 'L2-Q-021', 'L2-Q-022', 'L2-Q-023', 'L2-Q-024', 'L2-Q-025', 'L2-Q-026', 'L2-Q-027', 'L2-Q-028', 'L2-Q-029', 'L2-Q-030', 'L2-Q-031', 'L2-Q-032', 'L2-Q-033', 'L2-Q-034', 'L2-Q-035', 'L2-Q-036', 'L2-Q-037', 'L2-Q-038', 'L2-Q-039', 'L2-Q-040', 'L2-Q-041', 'L2-Q-042', 'L2-D-001', 'L2-D-002', 'L2-D-003', 'L2-D-004', 'L2-D-005', 'L2-D-006', 'L2-D-007', 'L2-D-008', 'L2-D-009', 'L2-D-010', 'L2-D-011', 'L2-D-012', 'L2-D-013', 'L2-D-014', 'L2-D-015', 'L2-D-016', 'L2-D-017', 'L2-D-018', 'L2-S-001', 'L2-S-002', 'L2-S-003', 'L2-S-004', 'L2-S-005', 'L2-S-006', 'L2-S-007', 'L2-S-008', 'L2-S-009', 'L2-S-010', 'L2-S-011', 'L2-S-012', 'L3-Q-001', 'L3-Q-002', 'L3-Q-003', 'L3-Q-004', 'L3-Q-005', 'L3-Q-006', 'L3-Q-007', 'L3-Q-008', 'L3-Q-009', 'L3-Q-010', 'L3-Q-011', 'L3-Q-012', 'L3-Q-013', 'L3-Q-014', 'L3-Q-015', 'L3-Q-016', 'L3-Q-017', 'L3-Q-018', 'L3-Q-019', 'L3-Q-020', 'L3-Q-021', 'L3-Q-022', 'L3-Q-023', 'L3-Q-024', 'L3-Q-025', 'L3-Q-026', 'L3-Q-027', 'L3-Q-028', 'L3-Q-029', 'L3-Q-030', 'L3-Q-031', 'L3-Q-032', 'L3-Q-033', 'L3-Q-034', 'L3-Q-035', 'L3-Q-036', 'L3-Q-037', 'L3-Q-038', 'L3-Q-039', 'L3-Q-040', 'L3-Q-041', 'L3-Q-042', 'L3-D-001', 'L3-D-002', 'L3-D-003', 'L3-D-004', 'L3-D-005', 'L3-D-006', 'L3-D-007', 'L3-D-008', 'L3-D-009', 'L3-D-010', 'L3-D-011', 'L3-D-012', 'L3-D-013', 'L3-D-014', 'L3-D-015', 'L3-D-016', 'L3-D-017', 'L3-D-018', 'L3-S-001', 'L3-S-002', 'L3-S-003', 'L3-S-004', 'L3-S-005', 'L3-S-006', 'L3-S-007', 'L3-S-008', 'L3-S-009', 'L3-S-010', 'L3-S-011', 'L3-S-012', 'L4-Q-001', 'L4-Q-002', 'L4-Q-003', 'L4-Q-004', 'L4-Q-005', 'L4-Q-006', 'L4-Q-007', 'L4-Q-008', 'L4-Q-009', 'L4-Q-010', 'L4-Q-011', 'L4-Q-012', 'L4-Q-013', 'L4-Q-014', 'L4-Q-015', 'L4-Q-016', 'L4-Q-017', 'L4-Q-018', 'L4-Q-019', 'L4-Q-020', 'L4-Q-021', 'L4-Q-022', 'L4-Q-023', 'L4-Q-024', 'L4-Q-025', 'L4-Q-026', 'L4-Q-027', 'L4-Q-028', 'L4-Q-029', 'L4-Q-030', 'L4-Q-031', 'L4-Q-032', 'L4-Q-033', 'L4-Q-034', 'L4-Q-035', 'L4-Q-036', 'L4-Q-037', 'L4-Q-038', 'L4-Q-039', 'L4-Q-040', 'L4-Q-041', 'L4-Q-042', 'L4-D-001', 'L4-D-002', 'L4-D-003', 'L4-D-004', 'L4-D-005', 'L4-D-006', 'L4-D-007', 'L4-D-008', 'L4-D-009', 'L4-D-010', 'L4-D-011', 'L4-D-012', 'L4-D-013', 'L4-D-014', 'L4-D-015', 'L4-D-016', 'L4-D-017', 'L4-D-018', 'L4-S-001', 'L4-S-002', 'L4-S-003', 'L4-S-004', 'L4-S-005', 'L4-S-006', 'L4-S-007', 'L4-S-008', 'L4-S-009', 'L4-S-010', 'L4-S-011', 'L4-S-012', 'L5-Q-001', 'L5-Q-002', 'L5-Q-003', 'L5-Q-004', 'L5-Q-005', 'L5-Q-006', 'L5-Q-007', 'L5-Q-008', 'L5-Q-009', 'L5-Q-010', 'L5-Q-011', 'L5-Q-012', 'L5-Q-013', 'L5-Q-014', 'L5-Q-015', 'L5-Q-016', 'L5-Q-017', 'L5-Q-018', 'L5-Q-019', 'L5-Q-020', 'L5-Q-021', 'L5-Q-022', 'L5-Q-023', 'L5-Q-024', 'L5-Q-025', 'L5-Q-026', 'L5-Q-027', 'L5-Q-028', 'L5-Q-029', 'L5-Q-030', 'L5-Q-031', 'L5-Q-032', 'L5-Q-033', 'L5-Q-034', 'L5-Q-035', 'L5-Q-036', 'L5-Q-037', 'L5-Q-038', 'L5-Q-039', 'L5-Q-040', 'L5-Q-041', 'L5-Q-042', 'L5-D-001', 'L5-D-002', 'L5-D-003', 'L5-D-004', 'L5-D-005', 'L5-D-006', 'L5-D-007', 'L5-D-008', 'L5-D-009', 'L5-D-010', 'L5-D-011', 'L5-D-012', 'L5-D-013', 'L5-D-014', 'L5-D-015', 'L5-D-016', 'L5-D-017', 'L5-D-018', 'L5-S-001', 'L5-S-002', 'L5-S-003', 'L5-S-004', 'L5-S-005', 'L5-S-006', 'L5-S-007', 'L5-S-008', 'L5-S-009', 'L5-S-010', 'L5-S-011', 'L5-S-012', 'TB-001', 'TB-002', 'TB-003', 'TB-004', 'TB-005', 'TB-006');


-- ┌── 20261211000004_game_engine.sql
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


-- ┌── 20261212000005_surprises_badges_final.sql
-- ════════════════════════════════════════════════════════════════════════════
-- INNOCENCE — Migration 5 : Phase 5b
--  • Effets des cartes surprises : vote, échange de rôle, double ou rien, tous ensemble
--    (vérité éclair et joker cadeau existent depuis la 5a)
--  • Fin de partie : vote du « Clown officiel », badges et bonus, départage, Roi/Reine (honorifique)
--  • Rejouer avec les mêmes joueurs
-- Règles : docs/GAME_RULES.md §9, §12, §13, §14. Ré-exécutable.
-- ════════════════════════════════════════════════════════════════════════════

-- ─── Schéma ────────────────────────────────────────────────────────────────
alter table public.turn_results drop constraint if exists turn_results_outcome_check;
alter table public.turn_results add constraint turn_results_outcome_check
  check (outcome in ('pending', 'claimed', 'success', 'rejected', 'joker', 'refusal', 'timeout', 'voted', 'joined'));

alter table public.turns add column if not exists partner_player_id uuid references public.players (id) on delete set null;

create table if not exists public.turn_votes (
  turn_id uuid not null references public.turns (id) on delete cascade,
  voter_id uuid not null references public.players (id) on delete cascade,
  target_id uuid not null references public.players (id) on delete cascade,
  primary key (turn_id, voter_id)
);

create table if not exists public.final_votes (
  room_id uuid not null references public.rooms (id) on delete cascade,
  game_number integer not null,
  kind text not null check (kind in ('clown', 'tiebreak')),
  voter_id uuid not null references public.players (id) on delete cascade,
  target_id uuid not null references public.players (id) on delete cascade,
  primary key (room_id, game_number, kind, voter_id)
);

create table if not exists public.player_badges (
  room_id uuid not null references public.rooms (id) on delete cascade,
  game_number integer not null,
  player_id uuid not null references public.players (id) on delete cascade,
  code text not null,
  rarity text not null check (rarity in ('common', 'rare', 'epic', 'legendary', 'honorary')),
  bonus smallint not null default 0 check (bonus >= 0),
  awarded_at timestamptz not null default now(),
  primary key (room_id, game_number, player_id, code)
);

alter table public.rooms add column if not exists final_vote_ends_at timestamptz;
alter table public.rooms add column if not exists results_ready boolean not null default false;
alter table public.rooms add column if not exists tiebreak_card_id text references public.cards (id);
alter table public.rooms add column if not exists tiebreak_tied uuid[];
alter table public.rooms add column if not exists tiebreak_ends_at timestamptz;
alter table public.rooms add column if not exists tiebreak_winner_id uuid;

alter table public.turn_votes enable row level security;
alter table public.final_votes enable row level security;
alter table public.player_badges enable row level security;
revoke all on public.turn_votes, public.final_votes, public.player_badges from public, anon, authenticated;

-- ─── Points : un seul chemin, qui applique « double ou rien » ──────────────
-- p_points = points de la carte ; doublés si le joueur a accepté un « double ou rien » auparavant.
create or replace function private.give(p_turn public.turns, p_player uuid, p_points int) returns int
language plpgsql set search_path = '' as $$
declare v_double boolean; v_pts int := p_points;
begin
  select coalesce((stats ->> 'double')::boolean, false) into v_double from public.players where id = p_player;
  if v_double and p_points > 0 then
    v_pts := p_points * 2;
    update public.players set stats = stats - 'double' where id = p_player;
  end if;
  update public.turn_results set outcome = 'success', points = v_pts, acted_at = coalesce(acted_at, now())
   where turn_id = p_turn.id and player_id = p_player;
  update public.players
     set score = score + v_pts,
         jokers_left = case when p_turn.effect ->> 'type' = 'gift_joker' then least(2, jokers_left + 1) else jokers_left end
   where id = p_player;
  return v_pts;
end $$;

create or replace function private.award(p_turn public.turns, p_player uuid) returns void
language plpgsql set search_path = '' as $$
begin
  perform private.give(p_turn, p_player, p_turn.points);
  -- « Double ou rien » accepté : la prochaine carte réussie rapportera le double
  if p_turn.effect ->> 'type' = 'double' then
    update public.players set stats = stats || '{"double": true}'::jsonb where id = p_player;
  end if;
end $$;

-- ─── Dépouillement des surprises collectives, juste avant la clôture du tour ─
create or replace function private.settle_surprise(p_turn_id uuid) returns void
language plpgsql set search_path = '' as $$
declare
  t public.turns;
  v_max int;
  p uuid;
begin
  select * into t from public.turns where id = p_turn_id;
  if t.effect ->> 'type' = 'vote' then
    -- Le ou les joueurs les plus désignés gagnent les points (ex æquo : tous)
    select max(n) into v_max from (select count(*) n from public.turn_votes where turn_id = t.id group by target_id) s;
    if v_max is not null then
      for p in select target_id from public.turn_votes where turn_id = t.id group by target_id having count(*) = v_max loop
        insert into public.turn_results (turn_id, player_id, outcome) values (t.id, p, 'voted')
          on conflict (turn_id, player_id) do nothing;
        perform private.give(t, p, t.points);
      end loop;
    end if;
  elsif t.effect ->> 'type' = 'together' then
    -- « Si tout le monde joue le jeu, chacun gagne » : tous les participants doivent avoir joué
    if (select count(*) from public.turn_results where turn_id = t.id) >= 2
       and not exists (select 1 from public.turn_results where turn_id = t.id and outcome <> 'joined') then
      for p in select player_id from public.turn_results where turn_id = t.id loop
        perform private.give(t, p, t.points);
      end loop;
    end if;
  end if;
end $$;

-- ─── Clôture d'un tour (remplace la 5a) : dépouillement + fin de partie avec vote final ─
create or replace function private.finish_turn(p_turn_id uuid) returns void
language plpgsql set search_path = '' as $$
declare
  t public.turns;
  v_next uuid;
  v_max int;
begin
  if not exists (select 1 from public.turns where id = p_turn_id and status <> 'resolved') then return; end if;
  perform private.settle_surprise(p_turn_id);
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
    -- Fin de partie : d'abord le vote du « Clown officiel » (25 s), puis le verdict
    update public.rooms
       set status = 'finished', finished_at = now(), current_turn_id = null,
           final_vote_ends_at = now() + interval '25 seconds', results_ready = false,
           tiebreak_card_id = null, tiebreak_tied = null, tiebreak_ends_at = null, tiebreak_winner_id = null
     where id = t.room_id;
  else
    update public.rooms set status = 'level_transition', current_turn_id = null where id = t.room_id;
  end if;
end $$;

-- Un tour se termine quand plus personne n'est attendu (« joined » et « voted » n'attendent plus)
create or replace function private.maybe_finish(p_turn_id uuid) returns void
language plpgsql set search_path = '' as $$
begin
  if not exists (select 1 from public.turn_results where turn_id = p_turn_id and outcome in ('pending', 'claimed'))
     and exists (select 1 from public.turns where id = p_turn_id and status = 'active') then
    perform private.finish_turn(p_turn_id);
  end if;
end $$;

-- ─── Actions (remplace la 5a) ──────────────────────────────────────────────
drop function if exists public.submit_action(uuid, text);
create or replace function public.submit_action(p_turn_id uuid, p_action text, p_target uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  t public.turns;
  r public.rooms;
  v_me public.players;
  v_res public.turn_results;
  v_next uuid;
  v_secs int;
  v_voters int;
  v_effect text;
  v_is_partner boolean;
begin
  select * into t from public.turns where id = p_turn_id;
  if not found then perform private.fail('TURN_NOT_FOUND'); end if;
  r := private.lock_room(t.room_id);
  v_me := private.me(t.room_id);
  select * into t from public.turns where id = p_turn_id;
  if r.current_turn_id is distinct from t.id or t.status <> 'active' then perform private.fail('TURN_OVER'); end if;
  if t.started_at > now() + interval '0.5 second' then perform private.fail('TURN_NOT_STARTED'); end if;
  if t.ends_at is not null and now() > t.ends_at + interval '1 second' then perform private.fail('TURN_OVER'); end if;

  select * into v_res from public.turn_results where turn_id = t.id and player_id = v_me.id;
  if not found then perform private.fail('NOT_YOUR_TURN'); end if;
  if v_res.outcome <> 'pending' then perform private.fail('ALREADY_PLAYED'); end if;
  v_effect := t.effect ->> 'type';
  v_is_partner := coalesce(t.partner_player_id = v_me.id, false);

  -- ── Vote de la mascotte : chacun désigne un autre joueur
  if v_effect = 'vote' and p_action in ('validate', 'vote') then
    if p_action <> 'vote' then perform private.fail('MUST_VOTE'); end if;
    if p_target is null or p_target = v_me.id
       or not exists (select 1 from public.players where id = p_target and room_id = t.room_id and status in ('connected', 'disconnected', 'absent')) then
      perform private.fail('INVALID_TARGET');
    end if;
    insert into public.turn_votes (turn_id, voter_id, target_id) values (t.id, v_me.id, p_target);
    update public.turn_results set outcome = 'voted', acted_at = now() where turn_id = t.id and player_id = v_me.id;

  -- ── Échange de rôle : le désigné choisit à qui poser sa question
  elsif v_effect = 'swap' and not v_is_partner and p_action in ('validate', 'choose') then
    if p_action <> 'choose' then perform private.fail('MUST_CHOOSE'); end if;
    if p_target is null or p_target = v_me.id
       or not exists (select 1 from public.players where id = p_target and room_id = t.room_id and status = 'connected') then
      perform private.fail('INVALID_TARGET');
    end if;
    v_secs := private.turn_seconds(r, t);
    update public.turn_results set outcome = 'joined', acted_at = now() where turn_id = t.id and player_id = v_me.id;
    insert into public.turn_results (turn_id, player_id) values (t.id, p_target)
      on conflict (turn_id, player_id) do update set outcome = 'pending', points = 0, acted_at = null;
    update public.turns set partner_player_id = p_target,
           ends_at = case when v_secs > 0 then now() + make_interval(secs => v_secs) end
     where id = t.id;
    perform private.touch(t.room_id, 'swap_chosen');
    return;

  -- ── Échange de rôle : le partenaire répond (les deux gagnent) ou passe librement
  elsif v_effect = 'swap' and v_is_partner then
    if p_action = 'validate' then
      perform private.give(t, v_me.id, t.points);
      perform private.give(t, (select player_id from public.turn_results where turn_id = t.id and outcome = 'joined' limit 1), t.points);
    elsif p_action = 'refuse' then
      update public.turn_results set outcome = 'refusal', acted_at = now() where turn_id = t.id and player_id = v_me.id;
    else
      perform private.fail('INVALID_ACTION');
    end if;

  -- ── Tous ensemble : on joue le jeu ; les points ne tombent que si tout le monde le fait
  elsif v_effect = 'together' and p_action = 'validate' then
    update public.turn_results set outcome = 'joined', acted_at = now() where turn_id = t.id and player_id = v_me.id;

  elsif p_action = 'validate' then
    if t.kind = 'challenge' and t.format <> 'collective' then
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
    if t.format <> 'collective' and t.passed_from_player_id is null and t.partner_player_id is null then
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
    if not t.is_personal then perform private.fail('NOT_PERSONAL'); end if;
    update public.turn_results set outcome = 'refusal', acted_at = now() where turn_id = t.id and player_id = v_me.id;

  else
    perform private.fail('INVALID_ACTION');
  end if;

  perform private.maybe_finish(t.id);
  perform private.touch(t.room_id);
end $$;

-- ─── Badges (GAME_RULES §12, critères adoptés le 2026-12-09) ───────────────
-- Bonus : commun +2, rare +3, épique +5. « Roi/Reine du jeu » : honorifique, sans bonus (D-G7).
-- « Bavard » dépend du chat (Phase 6) : pas encore attribué.
create or replace function private.evaluate_badges(p_room_id uuid) returns void
language plpgsql set search_path = '' as $$
declare
  r public.rooms;
  v_max_level int;
  v_last_level int;
  v_top int;
  v_clown int;
begin
  select * into r from public.rooms where id = p_room_id;
  delete from public.player_badges where room_id = p_room_id and game_number = r.game_number;
  select max(level) into v_max_level from public.turns where room_id = p_room_id and game_number = r.game_number;
  v_last_level := v_max_level;

  create temporary table if not exists _stats (
    player_id uuid, results int, successes int, fast int, challenges_won int, timeouts int, jokers int,
    smart_jokers int, collective_seen int, collective_played int, surprises_drawn int,
    last_level_results int, last_level_timeouts int, bold_results int, bold_escapes int, base int
  ) on commit drop;
  truncate _stats;

  insert into _stats
  select p.id,
         count(tr.*) filter (where tr.outcome <> 'pending'),
         count(*) filter (where tr.outcome = 'success'),
         count(*) filter (where tr.outcome = 'success' and tr.acted_at - t.started_at <= interval '5 seconds'),
         count(*) filter (where tr.outcome = 'success' and t.kind = 'challenge'),
         count(*) filter (where tr.outcome = 'timeout'),
         count(*) filter (where tr.outcome = 'joker'),
         count(*) filter (where tr.outcome = 'joker' and (t.kind = 'challenge' or t.level >= 4)),
         count(*) filter (where t.format = 'collective'),
         count(*) filter (where t.format = 'collective' and tr.outcome in ('success', 'joined', 'voted')),
         count(*) filter (where t.kind = 'surprise' and t.format = 'individual' and t.designated_player_id = p.id),
         count(*) filter (where t.level = v_last_level),
         count(*) filter (where t.level = v_last_level and tr.outcome = 'timeout'),
         count(*) filter (where t.level >= 4),
         count(*) filter (where t.level >= 4 and tr.outcome in ('joker', 'refusal')),
         p.score
    from public.players p
    left join public.turn_results tr on tr.player_id = p.id
    left join public.turns t on t.id = tr.turn_id and t.game_number = r.game_number
   where p.room_id = p_room_id and p.status in ('connected', 'disconnected', 'absent')
     and (tr.turn_id is null or t.id is not null)
   group by p.id, p.score;

  select max(base) into v_top from _stats;

  insert into public.player_badges (room_id, game_number, player_id, code, rarity, bonus)
  select p_room_id, r.game_number, s.player_id, b.code, b.rarity, b.bonus
    from _stats s
    cross join lateral (values
      ('eclair',        'common', 2, s.fast >= 5),
      ('comedien',      'common', 2, s.challenges_won >= 3),
      ('esprit_equipe', 'common', 2, s.collective_seen >= 3 and s.collective_played = s.collective_seen),
      ('chanceux',      'rare',   3, s.surprises_drawn >= 2),
      ('petit_malin',   'rare',   3, s.smart_jokers >= 2),
      ('perseverant',   'rare',   3, s.last_level_results >= 3 and s.last_level_timeouts = 0),
      ('audacieux',     'epic',   5, v_max_level >= 4 and s.bold_results >= 3 and s.bold_escapes = 0),
      ('stratege',      'epic',   5, s.jokers >= 2 and (select count(*) from _stats o where o.base > s.base) < 2),
      ('sans_faute',    'epic',   5, s.results >= 10 and s.timeouts = 0)
    ) as b(code, rarity, bonus, won)
   where b.won;

  -- « Clown officiel » : le plus désigné au vote final (ex æquo : tous)
  select max(n) into v_clown from (select count(*) n from public.final_votes
                                    where room_id = p_room_id and game_number = r.game_number and kind = 'clown' group by target_id) x;
  if v_clown is not null then
    insert into public.player_badges (room_id, game_number, player_id, code, rarity, bonus)
    select p_room_id, r.game_number, target_id, 'clown', 'rare', 3
      from public.final_votes where room_id = p_room_id and game_number = r.game_number and kind = 'clown'
     group by target_id having count(*) = v_clown
    on conflict do nothing;
  end if;
end $$;

-- Total = points de jeu + bonus des badges
create or replace function private.totals(p_room_id uuid) returns table (player_id uuid, base int, bonus int, total int)
language sql stable set search_path = '' as $$
  select p.id, p.score,
         coalesce((select sum(b.bonus) from public.player_badges b join public.rooms r on r.id = b.room_id
                    where b.room_id = p_room_id and b.game_number = r.game_number and b.player_id = p.id), 0)::int,
         p.score + coalesce((select sum(b.bonus) from public.player_badges b join public.rooms r on r.id = b.room_id
                    where b.room_id = p_room_id and b.game_number = r.game_number and b.player_id = p.id), 0)::int
    from public.players p
   where p.room_id = p_room_id and p.status in ('connected', 'disconnected', 'absent');
$$;

-- Étapes finales : vote du clown → badges → départage éventuel → Roi/Reine → résultats
create or replace function private.advance_final(p_room_id uuid) returns void
language plpgsql set search_path = '' as $$
declare
  r public.rooms;
  v_top int;
  v_tied uuid[];
  v_card text;
  v_max int;
  v_winners uuid[];
begin
  select * into r from public.rooms where id = p_room_id;

  if r.status = 'finished' and not r.results_ready and r.final_vote_ends_at is not null then
    update public.rooms set final_vote_ends_at = null where id = p_room_id;
    perform private.evaluate_badges(p_room_id);
    select max(total) into v_top from private.totals(p_room_id);
    select array_agg(player_id) into v_tied from private.totals(p_room_id) where total = v_top;
    -- Égalité en tête et au moins un arbitre connecté : mini-défi de départage (D-G10)
    if coalesce(array_length(v_tied, 1), 0) >= 2
       and exists (select 1 from public.players where room_id = p_room_id and status = 'connected' and not (id = any(v_tied))) then
      select id into v_card from public.cards where kind = 'tiebreak' and active order by random() limit 1;
      update public.rooms set status = 'tiebreak', tiebreak_card_id = v_card, tiebreak_tied = v_tied,
             tiebreak_ends_at = now() + interval '45 seconds', tiebreak_winner_id = null
       where id = p_room_id;
      return;
    end if;
    perform private.crown(p_room_id, v_tied);
    return;
  end if;

  if r.status = 'tiebreak' then
    select max(n) into v_max from (select count(*) n from public.final_votes
                                    where room_id = p_room_id and game_number = r.game_number and kind = 'tiebreak' group by target_id) x;
    select array_agg(target_id) into v_winners from (
      select target_id from public.final_votes where room_id = p_room_id and game_number = r.game_number and kind = 'tiebreak'
       group by target_id having count(*) = v_max) w;
    -- Un vainqueur unique ; sinon l'égalité persiste et le rang est partagé
    if coalesce(array_length(v_winners, 1), 0) = 1 then
      update public.rooms set tiebreak_winner_id = v_winners[1] where id = p_room_id;
      perform private.crown(p_room_id, v_winners);
    else
      perform private.crown(p_room_id, r.tiebreak_tied);
    end if;
    update public.rooms set status = 'finished' where id = p_room_id;
  end if;
end $$;

create or replace function private.crown(p_room_id uuid, p_winners uuid[]) returns void
language plpgsql set search_path = '' as $$
declare r public.rooms;
begin
  select * into r from public.rooms where id = p_room_id;
  insert into public.player_badges (room_id, game_number, player_id, code, rarity, bonus)
  select p_room_id, r.game_number, unnest(p_winners), 'roi', 'honorary', 0
  on conflict do nothing;
  update public.rooms set results_ready = true where id = p_room_id;
end $$;

-- Vote final : « clown » (tout le monde, pas pour soi) ou « tiebreak » (arbitres non concernés)
create or replace function public.final_vote(p_room_id uuid, p_kind text, p_target uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  r public.rooms := private.lock_room(p_room_id);
  v_me public.players := private.me(p_room_id);
  v_voters int;
  v_votes int;
begin
  if p_kind = 'clown' then
    if r.status <> 'finished' or r.results_ready or r.final_vote_ends_at is null then perform private.fail('VOTE_CLOSED'); end if;
    if p_target = v_me.id then perform private.fail('CANNOT_VOTE_SELF'); end if;
    if not exists (select 1 from public.players where id = p_target and room_id = p_room_id and status in ('connected', 'disconnected', 'absent')) then
      perform private.fail('INVALID_TARGET');
    end if;
  elsif p_kind = 'tiebreak' then
    if r.status <> 'tiebreak' then perform private.fail('VOTE_CLOSED'); end if;
    if v_me.id = any(r.tiebreak_tied) then perform private.fail('CANNOT_VOTE_SELF'); end if;
    if not (p_target = any(r.tiebreak_tied)) then perform private.fail('INVALID_TARGET'); end if;
  else
    perform private.fail('INVALID_ACTION');
  end if;

  insert into public.final_votes (room_id, game_number, kind, voter_id, target_id)
  values (p_room_id, r.game_number, p_kind, v_me.id, p_target)
  on conflict (room_id, game_number, kind, voter_id) do update set target_id = excluded.target_id;

  -- Tout le monde a voté : on avance sans attendre la fin du délai
  select count(*) into v_voters from public.players
   where room_id = p_room_id and status = 'connected' and (p_kind = 'clown' or not (id = any(r.tiebreak_tied)));
  select count(*) into v_votes from public.final_votes
   where room_id = p_room_id and game_number = r.game_number and kind = p_kind
     and voter_id in (select id from public.players where room_id = p_room_id and status = 'connected');
  if v_votes >= v_voters then perform private.advance_final(p_room_id); end if;
  perform private.touch(p_room_id);
end $$;

-- ─── Délais échus (remplace la 5a) : chrono, vote de défi, vote final, départage ─
create or replace function private.expire_room(p_room_id uuid) returns boolean
language plpgsql set search_path = '' as $$
declare t public.turns; r public.rooms;
begin
  select * into r from public.rooms where id = p_room_id;
  if r.status = 'finished' and not r.results_ready and r.final_vote_ends_at is not null and r.final_vote_ends_at <= now() then
    perform private.advance_final(p_room_id);
    return true;
  end if;
  if r.status = 'tiebreak' and r.tiebreak_ends_at <= now() then
    perform private.advance_final(p_room_id);
    return true;
  end if;
  select tt.* into t from public.turns tt where tt.id = r.current_turn_id;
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

-- ─── Rejouer (§14) ─────────────────────────────────────────────────────────
create or replace function public.replay_room(p_room_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare r public.rooms := private.lock_room(p_room_id); v_me public.players := private.me(p_room_id);
begin
  perform private.require_host(r, v_me);
  if r.status <> 'finished' or not r.results_ready then perform private.fail('GAME_NOT_FINISHED'); end if;
  update public.rooms
     set status = 'lobby', game_number = game_number + 1, current_turn_id = null, current_level = 1, current_turn = 1,
         finished_at = null, final_vote_ends_at = null, results_ready = false,
         tiebreak_card_id = null, tiebreak_tied = null, tiebreak_ends_at = null, tiebreak_winner_id = null
   where id = p_room_id;
  update public.players set score = 0, jokers_left = 2, times_designated = 0, is_ready = false, stats = '{}'::jsonb
   where room_id = p_room_id;
  perform private.touch(p_room_id, 'room_replay');
end $$;

-- ─── Snapshot (remplace la 5a) ─────────────────────────────────────────────
create or replace function public.get_room_snapshot(p_room_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_me public.players := private.me(p_room_id);
  v_room public.rooms;
  v_turn public.turns;
  v_game jsonb := null;
  v_final jsonb := null;
begin
  select * into v_room from public.rooms where id = p_room_id;

  if v_room.status in ('finished', 'tiebreak') then
    v_final := jsonb_build_object(
      'vote_open', v_room.status = 'finished' and not v_room.results_ready and v_room.final_vote_ends_at is not null,
      'vote_ends_at', v_room.final_vote_ends_at,
      'your_clown_vote', (select target_id from public.final_votes where room_id = p_room_id and game_number = v_room.game_number and kind = 'clown' and voter_id = v_me.id),
      'clown_votes', (select count(*) from public.final_votes where room_id = p_room_id and game_number = v_room.game_number and kind = 'clown'),
      'results_ready', v_room.results_ready,
      'badges', coalesce((select jsonb_agg(jsonb_build_object('player_id', b.player_id, 'code', b.code, 'rarity', b.rarity, 'bonus', b.bonus) order by b.bonus desc, b.code)
                            from public.player_badges b where b.room_id = p_room_id and b.game_number = v_room.game_number), '[]'::jsonb),
      'totals', coalesce((select jsonb_agg(jsonb_build_object('player_id', t.player_id, 'base', t.base, 'bonus', t.bonus, 'total', t.total))
                            from private.totals(p_room_id) t), '[]'::jsonb),
      'tiebreak', case when v_room.tiebreak_tied is null then null else jsonb_build_object(
        'text', (select text from public.cards where id = v_room.tiebreak_card_id),
        'tied', to_jsonb(v_room.tiebreak_tied),
        'ends_at', v_room.tiebreak_ends_at,
        'winner', v_room.tiebreak_winner_id,
        'votes', (select count(*) from public.final_votes where room_id = p_room_id and game_number = v_room.game_number and kind = 'tiebreak'),
        'your_vote', (select target_id from public.final_votes where room_id = p_room_id and game_number = v_room.game_number and kind = 'tiebreak' and voter_id = v_me.id)
      ) end
    );
  end if;

  if v_room.status <> 'lobby' then
    select * into v_turn from public.turns where id = v_room.current_turn_id;
    v_game := jsonb_build_object(
      'level', v_room.current_level,
      'level_size', (select count(*) from public.turns where room_id = p_room_id and game_number = v_room.game_number and level = v_room.current_level),
      'max_level', (select max(level) from public.turns where room_id = p_room_id and game_number = v_room.game_number),
      'level_validated', coalesce((select jsonb_agg(player_id) from public.level_validations
                                    where room_id = p_room_id and game_number = v_room.game_number and level = v_room.current_level), '[]'::jsonb),
      'your_double', coalesce((v_me.stats ->> 'double')::boolean, false),
      'final', v_final,
      'turn', case when v_turn.id is null then null else jsonb_build_object(
        'id', v_turn.id, 'level', v_turn.level, 'index', v_turn.turn_index, 'card_id', v_turn.card_id,
        'kind', v_turn.kind, 'format', v_turn.format, 'personal', v_turn.is_personal, 'points', v_turn.points,
        'effect', v_turn.effect ->> 'type',
        'text', case when v_turn.started_at <= now() + interval '0.3 second' then v_turn.card_text end,
        'designated', v_turn.designated_player_id, 'passed_from', v_turn.passed_from_player_id,
        'partner', v_turn.partner_player_id,
        'status', v_turn.status, 'started_at', v_turn.started_at, 'ends_at', v_turn.ends_at, 'confirm_ends_at', v_turn.confirm_ends_at,
        'results', coalesce((select jsonb_agg(jsonb_build_object('player_id', tr.player_id, 'outcome', tr.outcome, 'points', tr.points))
                               from public.turn_results tr where tr.turn_id = v_turn.id), '[]'::jsonb),
        'votes', (select count(*) from public.challenge_votes where turn_id = v_turn.id)
                 + (select count(*) from public.turn_votes where turn_id = v_turn.id),
        'your_vote', (select approved from public.challenge_votes where turn_id = v_turn.id and voter_id = v_me.id)
      ) end,
      'last', (select jsonb_build_object('id', lt.id, 'card_id', lt.card_id, 'effect', lt.effect ->> 'type',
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

-- ─── Maintenance (remplace la 5a) : votes finaux et départages oubliés inclus ─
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

  for r in
    select rm.id from public.rooms rm left join public.turns t on t.id = rm.current_turn_id
     where (t.status = 'active' and t.ends_at < now() - interval '3 seconds')
        or (t.status = 'confirming' and t.confirm_ends_at < now() - interval '3 seconds')
        or (rm.status = 'finished' and not rm.results_ready and rm.final_vote_ends_at < now() - interval '3 seconds')
        or (rm.status = 'tiebreak' and rm.tiebreak_ends_at < now() - interval '3 seconds')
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
revoke execute on function public.submit_action(uuid, text, uuid) from public, anon;
revoke execute on function public.final_vote(uuid, text, uuid) from public, anon;
revoke execute on function public.replay_room(uuid) from public, anon;
revoke execute on function public.get_room_snapshot(uuid) from public, anon;
grant execute on function public.submit_action(uuid, text, uuid) to authenticated;
grant execute on function public.final_vote(uuid, text, uuid) to authenticated;
grant execute on function public.replay_room(uuid) to authenticated;
grant execute on function public.get_room_snapshot(uuid) to authenticated;

