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
