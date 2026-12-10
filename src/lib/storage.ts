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
export const prefs = createStore('innocence.prefs', { sound: true, motion: true });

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
