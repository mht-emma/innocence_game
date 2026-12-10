import { useEffect, useReducer, useRef, useState } from 'react';

/**
 * MOTEUR DE DÉMONSTRATION — LOCAL ET PROVISOIRE (Phase 3).
 *
 * Il fait vivre les écrans sans serveur : joueurs simulés, quelques cartes d'exemple.
 * Il applique les règles validées (barème, joker qui renvoie la carte, refus réservé aux
 * cartes personnelles, temps écoulé à 0 point sans perte de joker) pour que le PO puisse
 * juger l'expérience.
 *
 * En Phase 5, toute cette logique part côté serveur (RPC PostgreSQL) et ce fichier est supprimé.
 */

export type CardKind = 'question' | 'challenge' | 'surprise';
export type Format = 'individual' | 'collective' | 'nomination';

export interface DemoCard {
  id: string;
  level: 1 | 2 | 3 | 4 | 5;
  kind: CardKind;
  format: Format;
  text: string;
  points: 2 | 3;
  personal: boolean;
}

/** Cartes d'exemple (2 par niveau). La banque complète (~180 cartes) est une tâche à part (D-C1). */
export const DEMO_DECK: DemoCard[] = [
  { id: 'L1-Q-001', level: 1, kind: 'question', format: 'individual', text: 'Quel est le surnom le plus gênant qu’on t’ait jamais donné ?', points: 2, personal: false },
  { id: 'L1-D-001', level: 1, kind: 'challenge', format: 'individual', text: 'Imite pendant dix secondes un animal choisi par les autres joueurs.', points: 3, personal: false },
  { id: 'L2-Q-001', level: 2, kind: 'question', format: 'collective', text: 'Tout le monde : quelle habitude bizarre cachez-vous à vos proches ?', points: 2, personal: false },
  { id: 'L2-Q-002', level: 2, kind: 'question', format: 'nomination', text: 'Désigne le joueur qui ferait le pire colocataire, et explique pourquoi.', points: 2, personal: false },
  { id: 'L3-Q-001', level: 3, kind: 'question', format: 'individual', text: 'Raconte ton pire premier rendez-vous, sans rien enjoliver.', points: 2, personal: true },
  { id: 'L3-D-001', level: 3, kind: 'challenge', format: 'individual', text: 'Fais un compliment sincère à chaque joueur, une phrase chacun.', points: 3, personal: false },
  { id: 'L4-Q-001', level: 4, kind: 'question', format: 'individual', text: 'Quelle opinion impopulaire défends-tu en secret ?', points: 2, personal: true },
  { id: 'L4-S-001', level: 4, kind: 'surprise', format: 'collective', text: 'Le vote de la mascotte : qui est le plus susceptible de lire les messages d’un autre ?', points: 3, personal: false },
  { id: 'L5-Q-001', level: 5, kind: 'question', format: 'individual', text: 'Quel message regrettes-tu le plus d’avoir envoyé ?', points: 2, personal: true },
  { id: 'L5-D-001', level: 5, kind: 'challenge', format: 'individual', text: 'Dilemme : montrer ta dernière recherche internet ou ta dernière photo. Choisis, et assume.', points: 3, personal: true },
];

export const FORMAT_LABEL: Record<Format, string> = {
  individual: 'Individuelle',
  collective: 'Collective',
  nomination: 'Avec nomination',
};

export interface DemoPlayer {
  id: string;
  nickname: string;
  avatarId: string;
  isHost: boolean;
  ready: boolean;
  status: 'connected' | 'disconnected' | 'absent';
  score: number;
  jokers: number;
  designations: number;
  isYou: boolean;
}

export interface Settings {
  timer: number; // secondes, 0 = sans chrono
  maxLevel: 3 | 4 | 5;
  surprises: boolean;
}

export type Outcome = 'success' | 'joker' | 'refusal' | 'timeout';

export interface TurnState {
  card: DemoCard;
  targetId: string | null; // null = carte collective
  passedFromId: string | null;
  endsAt: number | null;
  totalSeconds: number;
  acted: Record<string, Outcome>;
}

export interface Flash {
  key: number;
  text: string;
  tone: 'good' | 'neutral';
}

export interface DemoState {
  phase: 'lobby' | 'intro' | 'turn' | 'levelEnd' | 'finished';
  players: DemoPlayer[];
  settings: Settings;
  deck: DemoCard[];
  cardIndex: number;
  turn: TurnState | null;
  levelReady: string[];
  flash: Flash | null;
}

const BOTS: Array<Pick<DemoPlayer, 'nickname' | 'avatarId'>> = [
  { nickname: 'Léa', avatarId: 'grenadine' },
  { nickname: 'Yanis', avatarId: 'orage' },
  { nickname: 'Inès', avatarId: 'figue' },
];

type Action =
  | { type: 'botJoin' }
  | { type: 'botReady' }
  | { type: 'toggleReady' }
  | { type: 'settings'; patch: Partial<Settings> }
  | { type: 'start' }
  | { type: 'beginLevel' }
  | { type: 'act'; playerId: string; outcome: Outcome }
  | { type: 'timeout' }
  | { type: 'nextTurn' }
  | { type: 'levelReady'; playerId: string }
  | { type: 'finish' }
  | { type: 'replay' }
  | { type: 'toggleDisconnect'; playerId: string };

function buildDeck(s: Settings) {
  return DEMO_DECK.filter((c) => c.level <= s.maxLevel && (s.surprises || c.kind !== 'surprise'));
}

/** Désignation équilibrée : parmi les joueurs connectés les moins désignés (GAME_RULES §6). */
function pickTarget(players: DemoPlayer[], exclude: string[] = []): string | null {
  const pool = players.filter((p) => p.status === 'connected' && !exclude.includes(p.id));
  if (!pool.length) return null;
  const min = Math.min(...pool.map((p) => p.designations));
  const lowest = pool.filter((p) => p.designations === min);
  return lowest[Math.floor(Math.random() * lowest.length)].id;
}

function startTurn(state: DemoState, index: number): DemoState {
  const card = state.deck[index];
  const collective = card.format === 'collective';
  const targetId = collective ? null : pickTarget(state.players);
  const secs = state.settings.timer === 0 ? 0 : card.kind === 'challenge' ? state.settings.timer * 2 : state.settings.timer;
  return {
    ...state,
    phase: 'turn',
    cardIndex: index,
    flash: null,
    players: state.players.map((p) => (p.id === targetId ? { ...p, designations: p.designations + 1 } : p)),
    turn: { card, targetId, passedFromId: null, endsAt: secs ? Date.now() + secs * 1000 : null, totalSeconds: secs, acted: {} },
  };
}

function concerned(state: DemoState): string[] {
  const t = state.turn;
  if (!t) return [];
  if (t.targetId) return [t.targetId];
  return state.players.filter((p) => p.status === 'connected').map((p) => p.id);
}

function reducer(state: DemoState, action: Action): DemoState {
  switch (action.type) {
    case 'botJoin': {
      if (state.players.length >= 4) return state;
      const bot = BOTS[state.players.length - 1];
      return {
        ...state,
        players: [...state.players, { id: `bot-${state.players.length}`, ...bot, isHost: false, ready: false, status: 'connected', score: 0, jokers: 2, designations: 0, isYou: false }],
      };
    }
    case 'botReady': {
      const idx = state.players.findIndex((p) => !p.isYou && !p.ready);
      if (idx < 0) return state;
      return { ...state, players: state.players.map((p, i) => (i === idx ? { ...p, ready: true } : p)) };
    }
    case 'toggleReady':
      return { ...state, players: state.players.map((p) => (p.isYou ? { ...p, ready: !p.ready } : p)) };
    case 'settings':
      return { ...state, settings: { ...state.settings, ...action.patch } };
    case 'start':
      return { ...state, phase: 'intro', deck: buildDeck(state.settings), cardIndex: 0, turn: null };
    case 'beginLevel':
      return startTurn({ ...state, levelReady: [] }, state.cardIndex);
    case 'act': {
      const t = state.turn;
      if (!t || t.acted[action.playerId] || !concerned(state).includes(action.playerId)) return state;
      const player = state.players.find((p) => p.id === action.playerId);
      if (!player) return state;
      if (action.outcome === 'refusal' && !t.card.personal) return state;
      if (action.outcome === 'joker' && player.jokers <= 0) return state;

      let players = state.players;
      let flash: Flash;
      if (action.outcome === 'joker') {
        players = players.map((p) => (p.id === player.id ? { ...p, jokers: p.jokers - 1 } : p));
        // Renvoi de la carte à un autre joueur, une seule fois (D-G1)
        if (t.targetId && !t.passedFromId) {
          const next = pickTarget(players, [player.id]);
          if (next) {
            const nextName = players.find((p) => p.id === next)?.nickname;
            return {
              ...state,
              players: players.map((p) => (p.id === next ? { ...p, designations: p.designations + 1 } : p)),
              turn: { ...t, targetId: next, passedFromId: player.id, acted: {}, endsAt: t.totalSeconds ? Date.now() + t.totalSeconds * 1000 : null },
              flash: { key: Date.now(), text: `${player.nickname} joue un joker. La carte passe à ${nextName}.`, tone: 'neutral' },
            };
          }
        }
        flash = { key: Date.now(), text: `${player.nickname} joue un joker.`, tone: 'neutral' };
      } else if (action.outcome === 'success') {
        players = players.map((p) => (p.id === player.id ? { ...p, score: p.score + t.card.points } : p));
        flash = { key: Date.now(), text: `+${t.card.points} pour ${player.nickname}`, tone: 'good' };
      } else {
        flash = { key: Date.now(), text: `${player.nickname} passe son tour. Aucun souci.`, tone: 'neutral' };
      }
      const acted = { ...t.acted, [player.id]: action.outcome };
      return { ...state, players, turn: { ...t, acted }, flash };
    }
    case 'timeout': {
      const t = state.turn;
      if (!t) return state;
      const acted = { ...t.acted };
      concerned(state).forEach((id) => {
        if (!acted[id]) acted[id] = 'timeout';
      });
      return { ...state, turn: { ...t, acted, endsAt: null }, flash: { key: Date.now(), text: 'Temps écoulé. 0 point, jokers conservés.', tone: 'neutral' } };
    }
    case 'nextTurn': {
      const next = state.cardIndex + 1;
      if (next >= state.deck.length) return { ...state, phase: 'finished', turn: null };
      if (state.deck[next].level !== state.deck[state.cardIndex].level) {
        return { ...state, phase: 'levelEnd', cardIndex: next, turn: null, levelReady: [] };
      }
      return startTurn(state, next);
    }
    case 'levelReady': {
      const levelReady = state.levelReady.includes(action.playerId) ? state.levelReady : [...state.levelReady, action.playerId];
      const needed = state.players.filter((p) => p.status === 'connected').map((p) => p.id);
      if (needed.every((id) => levelReady.includes(id))) return { ...state, phase: 'intro', levelReady: [] };
      return { ...state, levelReady };
    }
    case 'finish':
      return { ...state, phase: 'finished', turn: null };
    case 'replay':
      return {
        ...state,
        phase: 'lobby',
        turn: null,
        cardIndex: 0,
        players: state.players.map((p) => ({ ...p, score: 0, jokers: 2, designations: 0, ready: p.isYou ? false : true })),
      };
    case 'toggleDisconnect':
      return {
        ...state,
        players: state.players.map((p) => (p.id === action.playerId ? { ...p, status: p.status === 'connected' ? 'disconnected' : 'connected' } : p)),
      };
  }
}

export function useDemoGame(you: { nickname: string; avatarId: string }) {
  const [state, dispatch] = useReducer(reducer, undefined, () => ({
    phase: 'lobby' as const,
    players: [{ id: 'you', nickname: you.nickname, avatarId: you.avatarId, isHost: true, ready: false, status: 'connected' as const, score: 0, jokers: 2, designations: 0, isYou: true }],
    settings: { timer: 30, maxLevel: 5 as const, surprises: true },
    deck: [],
    cardIndex: 0,
    turn: null,
    levelReady: [],
    flash: null,
  }));

  // Lobby : les amis simulés arrivent puis se déclarent prêts
  useEffect(() => {
    if (state.phase !== 'lobby') return;
    const timers = [
      setTimeout(() => dispatch({ type: 'botJoin' }), 1200),
      setTimeout(() => dispatch({ type: 'botJoin' }), 2600),
      setTimeout(() => dispatch({ type: 'botReady' }), 3400),
      setTimeout(() => dispatch({ type: 'botJoin' }), 4200),
      setTimeout(() => dispatch({ type: 'botReady' }), 5200),
      setTimeout(() => dispatch({ type: 'botReady' }), 6000),
    ];
    return () => timers.forEach(clearTimeout);
  }, [state.phase]);

  // Tour : les joueurs simulés agissent ; fin de tour quand tout le monde a agi
  const turn = state.turn;
  useEffect(() => {
    if (state.phase !== 'turn' || !turn) return;
    const ids = turn.targetId ? [turn.targetId] : state.players.filter((p) => p.status === 'connected').map((p) => p.id);
    const pending = ids.filter((id) => !turn.acted[id]);
    if (pending.length === 0) {
      const t = setTimeout(() => dispatch({ type: 'nextTurn' }), 1500);
      return () => clearTimeout(t);
    }
    const timers = pending
      .filter((id) => id.startsWith('bot-'))
      .map((id, i) => setTimeout(() => dispatch({ type: 'act', playerId: id, outcome: Math.random() < 0.85 ? 'success' : turn.card.personal ? 'refusal' : 'success' }), 1800 + i * 700));
    return () => timers.forEach(clearTimeout);
  }, [state.phase, turn, state.players]);

  // Fin de niveau : les joueurs simulés valident
  useEffect(() => {
    if (state.phase !== 'levelEnd') return;
    const bots = state.players.filter((p) => !p.isYou && p.status === 'connected' && !state.levelReady.includes(p.id));
    const timers = bots.map((b, i) => setTimeout(() => dispatch({ type: 'levelReady', playerId: b.id }), 900 + i * 600));
    return () => timers.forEach(clearTimeout);
  }, [state.phase, state.levelReady, state.players]);

  return { state, dispatch };
}

/** Horloge locale pour le compte à rebours (en Phase 5 : corrigée du décalage serveur). */
export function useCountdown(endsAt: number | null, onExpire: () => void) {
  const [now, setNow] = useState(() => Date.now());
  const fired = useRef<number | null>(null);
  const cb = useRef(onExpire);
  cb.current = onExpire;
  useEffect(() => {
    if (!endsAt) return;
    const id = setInterval(() => setNow(Date.now()), 200);
    return () => clearInterval(id);
  }, [endsAt]);
  const remaining = endsAt ? Math.max(0, (endsAt - now) / 1000) : 0;
  useEffect(() => {
    if (endsAt && remaining <= 0 && fired.current !== endsAt) {
      fired.current = endsAt;
      cb.current();
    }
  }, [endsAt, remaining]);
  return remaining;
}

