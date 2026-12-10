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
