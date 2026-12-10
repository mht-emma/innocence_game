import { useSyncExternalStore } from 'react';

/**
 * Petit magasin persistant (localStorage) pour les préférences et le profil local.
 * Lectures et écritures protégées : le stockage peut être indisponible (navigation privée, iframe).
 */
export function createStore<T extends object>(key: string, initial: T) {
  let state: T = initial;
  try {
    const raw = window.localStorage.getItem(key);
    if (raw) state = { ...initial, ...JSON.parse(raw) };
  } catch {
    /* stockage indisponible : on garde les valeurs initiales */
  }
  const listeners = new Set<() => void>();
  return {
    get: () => state,
    set(patch: Partial<T>) {
      state = { ...state, ...patch };
      try {
        window.localStorage.setItem(key, JSON.stringify(state));
      } catch {
        /* ignoré */
      }
      listeners.forEach((l) => l());
    },
    subscribe(cb: () => void) {
      listeners.add(cb);
      return () => listeners.delete(cb);
    },
  };
}

export function useStore<T extends object>(store: ReturnType<typeof createStore<T>>) {
  return useSyncExternalStore(store.subscribe, store.get, store.get);
}

/** Préférences de l'appareil (F-29). */
export const prefs = createStore('innocence.prefs', { sound: true, motion: true, haptics: true });

/**
 * Cartes déjà jouées sur cet appareil (identifiants uniquement, jamais de réponse).
 * Permet de piocher d'abord des cartes jamais vues, même dans une nouvelle salle.
 */
export const seenCards = createStore('innocence.seen', { ids: [] as string[] });

export function rememberSeen(ids: string[]) {
  const set = new Set(seenCards.get().ids);
  ids.forEach((id) => set.add(id));
  // Plafond : au-delà, on oublie les plus anciennes
  seenCards.set({ ids: [...set].slice(-1000) });
}

/** Profil local : pseudo, avatar, mode d'identité choisi (D-T2). Aucune réponse de jeu n'est stockée. */
export const profile = createStore('innocence.profile', {
  nickname: '',
  avatarId: '',
  identity: '' as '' | 'guest' | 'account',
  email: '',
  ageConfirmed: false,
});

export function applyMotionPref(motion: boolean) {
  document.documentElement.dataset.motion = motion ? 'on' : 'off';
}
