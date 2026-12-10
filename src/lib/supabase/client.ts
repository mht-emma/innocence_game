import { createClient, type SupabaseClient } from '@supabase/supabase-js';

/**
 * Client Supabase. Si les variables d'environnement sont absentes (développement local,
 * déploiement pas encore configuré), l'application reste en mode démo : `supabase` vaut null.
 * Seule la clé publique « anon » est utilisée ici ; la sécurité repose sur les règles de la base.
 */
const url = import.meta.env.VITE_SUPABASE_URL;
const key = import.meta.env.VITE_SUPABASE_ANON_KEY;

export const supabase: SupabaseClient | null =
  url && key
    ? createClient(url, key, {
        auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true },
        realtime: { params: { eventsPerSecond: 10 } },
      })
    : null;

/** true = vrai multijoueur via Supabase ; false = démo locale. */
export const isLive = supabase !== null;
