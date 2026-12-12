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
