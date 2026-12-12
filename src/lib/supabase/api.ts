import { supabase } from './client';

/**
 * Appels au serveur (fonctions RPC de supabase/migrations). Toutes les règles sont vérifiées
 * côté serveur ; ce module ne fait que transmettre et traduire les erreurs en français.
 */

export type PlayerStatus = 'connected' | 'disconnected' | 'absent';

export interface SnapshotPlayer {
  id: string;
  nickname: string;
  avatar_id: string;
  seat: number;
  is_ready: boolean;
  status: PlayerStatus;
  score: number;
  jokers_left: number;
  is_host: boolean;
}

export interface ServerSettings {
  timer_seconds: number;
  max_level: 3 | 4 | 5;
  surprises: boolean;
}

export type Outcome = 'pending' | 'claimed' | 'success' | 'rejected' | 'joker' | 'refusal' | 'timeout' | 'voted' | 'joined';

export interface TurnResult {
  player_id: string;
  outcome: Outcome;
  points: number;
}

export interface GameTurn {
  id: string;
  level: number;
  index: number;
  card_id: string;
  kind: 'question' | 'challenge' | 'surprise';
  format: 'individual' | 'collective' | 'nomination';
  personal: boolean;
  points: number;
  effect: string | null;
  text: string | null;
  designated: string | null;
  passed_from: string | null;
  partner: string | null;
  status: 'pending' | 'active' | 'confirming' | 'resolved';
  started_at: string;
  ends_at: string | null;
  confirm_ends_at: string | null;
  results: TurnResult[];
  votes: number;
  your_vote: boolean | null;
}

export interface BadgeAward {
  player_id: string;
  code: string;
  rarity: 'common' | 'rare' | 'epic' | 'legendary' | 'honorary';
  bonus: number;
}

export interface FinalState {
  vote_open: boolean;
  vote_ends_at: string | null;
  your_clown_vote: string | null;
  clown_votes: number;
  results_ready: boolean;
  badges: BadgeAward[];
  totals: Array<{ player_id: string; base: number; bonus: number; total: number }>;
  tiebreak: { text: string; tied: string[]; ends_at: string; winner: string | null; votes: number; your_vote: string | null } | null;
}

export interface GameState {
  your_double: boolean;
  final: FinalState | null;
  level: number;
  level_size: number;
  max_level: number;
  level_validated: string[];
  turn: GameTurn | null;
  last: { id: string; card_id: string; effect: string | null; results: TurnResult[] | null } | null;
}

export interface Snapshot {
  room: {
    id: string;
    code: string;
    status: 'lobby' | 'playing' | 'level_transition' | 'tiebreak' | 'finished' | 'closed';
    settings: ServerSettings;
    host_player_id: string | null;
    game_number: number;
    current_level: number;
    current_turn: number;
    version: number;
  };
  you: string;
  server_time: string;
  game: GameState | null;
  players: SnapshotPlayer[];
}

const MESSAGES: Record<string, string> = {
  ROOM_NOT_FOUND: 'Cette salle n’existe pas ou a été fermée. Vérifie le code.',
  ROOM_FULL: 'La salle est complète : 4 joueurs maximum.',
  GAME_STARTED: 'La partie a déjà commencé. On ne peut pas rejoindre en cours de route.',
  KICKED: 'L’hôte t’a retiré de cette salle.',
  NICKNAME_TAKEN: 'Ce pseudo est déjà pris dans cette salle. Choisis-en un autre.',
  NOT_HOST: 'Seul l’hôte peut faire ça.',
  NOT_IN_ROOM: 'Tu ne fais plus partie de cette salle.',
  NOT_IN_LOBBY: 'La partie a déjà commencé.',
  AGE_REQUIRED: 'Confirme que tu as 18 ans ou plus pour jouer.',
  INVALID_NICKNAME: 'Ton pseudo doit faire entre 2 et 20 caractères.',
  INVALID_AVATAR: 'Choisis un avatar.',
  INVALID_SETTINGS: 'Ces paramètres ne sont pas valides.',
  TOO_MANY_ROOMS: 'Tu as déjà 3 salles ouvertes. Ferme-en une ou réessaie plus tard.',
  CANNOT_KICK_SELF: 'Tu ne peux pas t’expulser toi-même.',
  PLAYER_NOT_FOUND: 'Ce joueur n’est plus dans la salle.',
  NOT_AUTHENTICATED: 'Connexion impossible. Vérifie ta connexion internet et réessaie.',
  NOT_ENOUGH_PLAYERS: 'Il faut au moins 2 joueurs connectés pour lancer la partie.',
  PLAYERS_NOT_READY: 'Tout le monde doit être prêt avant de lancer la partie.',
  TURN_OVER: 'Trop tard : ce tour est terminé.',
  TURN_NOT_STARTED: 'Patience, la carte n’est pas encore révélée.',
  NOT_YOUR_TURN: 'Ce n’est pas ton tour.',
  ALREADY_PLAYED: 'Tu as déjà joué ce tour.',
  NO_JOKER_LEFT: 'Tu n’as plus de joker.',
  NOT_PERSONAL: 'Cette carte n’est pas personnelle : utilise un joker pour la passer.',
  CANNOT_VOTE_SELF: 'Tu ne peux pas voter pour ton propre défi.',
  NOT_LEVEL_END: 'Le niveau n’est pas encore terminé.',
  TURN_NOT_FOUND: 'Ce tour n’existe plus.',
  INVALID_ACTION: 'Action inconnue.',
  MUST_VOTE: 'Sur cette carte, on vote pour un joueur.',
  MUST_CHOOSE: 'Choisis d’abord à qui poser ta question.',
  INVALID_TARGET: 'Choix impossible : sélectionne un autre joueur.',
  VOTE_CLOSED: 'Le vote est terminé.',
  GAME_NOT_FINISHED: 'La partie n’est pas encore terminée.',
};

export class GameError extends Error {
  constructor(
    public code: string,
    message: string,
  ) {
    super(message);
  }
}

function toGameError(err: unknown): GameError {
  const raw = err instanceof Error ? err.message : typeof err === 'object' && err && 'message' in err ? String((err as { message: unknown }).message) : String(err);
  const code = Object.keys(MESSAGES).find((c) => raw.includes(c));
  if (code) return new GameError(code, MESSAGES[code]);
  if (/anonymous sign-ins are disabled/i.test(raw)) return new GameError('ANON_DISABLED', 'La connexion invité n’est pas encore activée sur le serveur (Supabase → Authentication → Sign In / Providers → Anonymous).');
  if (/fetch|network|Failed to fetch|NetworkError/i.test(raw)) return new GameError('NETWORK', 'Connexion au serveur impossible. Vérifie ta connexion internet et réessaie.');
  return new GameError('UNKNOWN', 'Une erreur inattendue est survenue. Réessaie dans un instant.');
}

function client() {
  if (!supabase) throw new GameError('NOT_CONFIGURED', 'Le serveur n’est pas configuré.');
  return supabase;
}

async function rpc<T>(fn: string, args: Record<string, unknown>): Promise<T> {
  const { data, error } = await client().rpc(fn, args);
  if (error) throw toGameError(error);
  return data as T;
}

/** Garantit une session : celle d'un compte, ou à défaut une session invité (D-T2). */
export async function ensureSession() {
  const sb = client();
  const { data } = await sb.auth.getSession();
  if (data.session) return data.session;
  const { data: anon, error } = await sb.auth.signInAnonymously();
  if (error || !anon.session) throw toGameError(error ?? 'NOT_AUTHENTICATED');
  return anon.session;
}

/**
 * Option « avec un compte » (D-T2) :
 * - si l'email correspond déjà à un compte → lien de connexion (autre appareil) ;
 * - sinon → l'email est rattaché à la session invité actuelle, qui devient un compte après
 *   clic sur le lien. L'identifiant ne change pas : le joueur garde sa place.
 */
export async function linkOrSignInEmail(email: string): Promise<'linked' | 'sign_in'> {
  const sb = client();
  const redirect = `${window.location.origin}/`;
  const signIn = await sb.auth.signInWithOtp({ email, options: { shouldCreateUser: false, emailRedirectTo: redirect } });
  if (!signIn.error) return 'sign_in';
  await ensureSession();
  const { error } = await sb.auth.updateUser({ email }, { emailRedirectTo: redirect });
  if (error) {
    if (/rate limit/i.test(error.message)) throw new GameError('RATE_LIMIT', 'Trop d’emails envoyés. Réessaie dans quelques minutes, ou joue en invité.');
    throw toGameError(error);
  }
  return 'linked';
}

export const api = {
  createRoom: (nickname: string, avatarId: string, ageConfirmed: boolean) =>
    rpc<{ room_id: string; code: string; player_id: string }>('create_room', { p_nickname: nickname, p_avatar_id: avatarId, p_age_confirmed: ageConfirmed }),
  joinRoom: (code: string, nickname: string, avatarId: string, ageConfirmed: boolean) =>
    rpc<{ room_id: string; code: string; player_id: string; rejoined: boolean }>('join_room', {
      p_code: code,
      p_nickname: nickname,
      p_avatar_id: avatarId,
      p_age_confirmed: ageConfirmed,
    }),
  snapshot: (roomId: string) => rpc<Snapshot>('get_room_snapshot', { p_room_id: roomId }),
  heartbeat: (roomId: string) => rpc<number>('heartbeat', { p_room_id: roomId }),
  setReady: (roomId: string, ready: boolean) => rpc<void>('set_ready', { p_room_id: roomId, p_ready: ready }),
  updateSettings: (roomId: string, settings: ServerSettings) => rpc<void>('update_settings', { p_room_id: roomId, p_settings: settings }),
  kick: (roomId: string, playerId: string) => rpc<void>('kick_player', { p_room_id: roomId, p_player_id: playerId }),
  leave: (roomId: string) => rpc<void>('leave_room', { p_room_id: roomId }),
  close: (roomId: string) => rpc<void>('close_room', { p_room_id: roomId }),
  startGame: (roomId: string, seen: string[]) => rpc<void>('start_game', { p_room_id: roomId, p_seen: seen }),
  act: (turnId: string, action: 'validate' | 'joker' | 'refuse' | 'vote' | 'choose', target?: string) =>
    rpc<void>('submit_action', { p_turn_id: turnId, p_action: action, p_target: target ?? null }),
  finalVote: (roomId: string, kind: 'clown' | 'tiebreak', target: string) => rpc<void>('final_vote', { p_room_id: roomId, p_kind: kind, p_target: target }),
  replay: (roomId: string) => rpc<void>('replay_room', { p_room_id: roomId }),
  vote: (turnId: string, approved: boolean) => rpc<void>('vote_challenge', { p_turn_id: turnId, p_approved: approved }),
  resolveTimeout: (roomId: string) => rpc<boolean>('resolve_timeout', { p_room_id: roomId }),
  validateLevel: (roomId: string) => rpc<void>('validate_level', { p_room_id: roomId }),
};

export { toGameError };
