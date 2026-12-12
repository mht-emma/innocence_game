import { useCallback, useEffect, useRef, useState } from 'react';
import type { RealtimeChannel } from '@supabase/supabase-js';
import { supabase } from '../supabase/client';
import { api, type Snapshot } from '../supabase/api';

/**
 * Synchronisation d'une salle (docs/REALTIME_SYSTEM.md) :
 *  1. on charge l'état complet (snapshot) ;
 *  2. on écoute le canal privé « room:<id> » : à chaque événement du serveur, on recharge l'état ;
 *  3. Presence donne l'indicateur « connecté » instantané ; le signal de vie (heartbeat, 15 s)
 *     reste la vérité du serveur pour la déconnexion, l'absence et le transfert d'hôte ;
 *  4. au retour au premier plan ou du réseau : resynchronisation complète.
 * Le client ne calcule jamais l'état lui-même : il affiche ce que dit le serveur.
 */
export type LiveEnd = { kind: 'closed' | 'kicked' | 'gone'; message: string } | null;

/**
 * Réponse écrite éphémère (D-P10, option B) : diffusée aux joueurs de la salle par le canal
 * temps réel, jamais écrite en base, oubliée au changement de tour.
 */
export interface LiveAnswer {
  turnId: string;
  playerId: string;
  text: string;
}

const HEARTBEAT_MS = 15_000;

export function useLiveRoom(roomId: string | null, playerId: string | null) {
  const [snapshot, setSnapshot] = useState<Snapshot | null>(null);
  const [online, setOnline] = useState<Set<string>>(new Set());
  const [connected, setConnected] = useState(false);
  const [ended, setEnded] = useState<LiveEnd>(null);
  // Décalage entre l'horloge du serveur et celle du téléphone (chrono identique pour tous)
  const [clockOffset, setClockOffset] = useState(0);
  const [answers, setAnswers] = useState<LiveAnswer[]>([]);
  const channelRef = useRef<RealtimeChannel | null>(null);
  const addAnswer = useCallback((a: LiveAnswer) => {
    const text = String(a.text ?? '').slice(0, 280);
    if (!a.turnId || !a.playerId) return;
    // Une réponse par joueur et par tour (la dernière remplace la précédente) ; on ne garde que le tour courant
    setAnswers((prev) => [...prev.filter((x) => x.turnId === a.turnId && x.playerId !== a.playerId), ...(text.trim() ? [{ ...a, text }] : [])]);
  }, []);
  const version = useRef(0);
  const loading = useRef<Promise<void> | null>(null);
  const again = useRef(false);

  const load = useCallback(async () => {
    if (!roomId) return;
    // Un seul chargement à la fois ; si un événement arrive pendant, on recharge juste après
    if (loading.current) {
      again.current = true;
      return loading.current;
    }
    loading.current = (async () => {
      do {
        again.current = false;
        try {
          const sent = Date.now();
          const s = await api.snapshot(roomId);
          const received = Date.now();
          // Heure serveur ≈ milieu de l'aller-retour
          setClockOffset(Date.parse(s.server_time) - (sent + received) / 2);
          if (s.room.version >= version.current) {
            version.current = s.room.version;
            setSnapshot(s);
          }
        } catch (e) {
          const code = (e as { code?: string }).code;
          if (code === 'KICKED') setEnded({ kind: 'kicked', message: 'L’hôte t’a retiré de cette salle.' });
          else if (code === 'NOT_IN_ROOM' || code === 'ROOM_NOT_FOUND') setEnded({ kind: 'gone', message: 'Cette salle n’existe plus.' });
        }
      } while (again.current);
      loading.current = null;
    })();
    return loading.current;
  }, [roomId]);

  useEffect(() => {
    if (!supabase || !roomId || !playerId) return;
    let channel: RealtimeChannel | null = null;
    let cancelled = false;

    (async () => {
      await load();
      // Autorisation Realtime : le jeton de session accompagne l'abonnement au canal privé
      await supabase!.realtime.setAuth();
      if (cancelled) return;
      channel = supabase!
        .channel(`room:${roomId}`, { config: { private: true, presence: { key: playerId } } })
        .on('broadcast', { event: '*' }, (msg: { event: string; payload?: Record<string, unknown> }) => {
          if (msg.event === 'answer') {
            const p = msg.payload ?? {};
            addAnswer({ turnId: String(p.turn_id ?? ''), playerId: String(p.player_id ?? ''), text: String(p.text ?? '') });
            return;
          }
          if (msg.event === 'room_closed') {
            setEnded({ kind: 'closed', message: msg.payload?.reason === 'closed_by_host' ? 'L’hôte a fermé la salle.' : 'La salle a été fermée.' });
            return;
          }
          if (msg.event === 'player_kicked' && msg.payload?.player_id === playerId) {
            setEnded({ kind: 'kicked', message: 'L’hôte t’a retiré de cette salle.' });
            return;
          }
          const v = Number(msg.payload?.version ?? 0);
          if (!v || v > version.current) void load();
        })
        .on('presence', { event: 'sync' }, () => {
          setOnline(new Set(Object.keys(channel?.presenceState() ?? {})));
        });
      channelRef.current = channel;
      channel.subscribe(async (status: string) => {
        if (status === 'SUBSCRIBED') {
          setConnected(true);
          await channel?.track({ since: Date.now() });
          void load();
        } else if (status === 'CHANNEL_ERROR' || status === 'TIMED_OUT' || status === 'CLOSED') {
          setConnected(false);
        }
      });
    })();

    // Signal de vie : maintient « connecté » côté serveur et déclenche le contrôle des absents
    const beat = async () => {
      try {
        const v = await api.heartbeat(roomId);
        if (v > version.current) void load();
      } catch (e) {
        const code = (e as { code?: string }).code;
        if (code === 'KICKED') setEnded({ kind: 'kicked', message: 'L’hôte t’a retiré de cette salle.' });
        else if (code === 'NOT_IN_ROOM' || code === 'ROOM_NOT_FOUND') setEnded({ kind: 'gone', message: 'Cette salle n’existe plus.' });
      }
    };
    void beat();
    const timer = window.setInterval(beat, HEARTBEAT_MS);
    const onVisible = () => {
      if (document.visibilityState === 'visible') {
        void beat();
        void load();
      }
    };
    const onOnline = () => {
      void beat();
      void load();
    };
    document.addEventListener('visibilitychange', onVisible);
    window.addEventListener('online', onOnline);

    return () => {
      cancelled = true;
      window.clearInterval(timer);
      document.removeEventListener('visibilitychange', onVisible);
      window.removeEventListener('online', onOnline);
      channelRef.current = null;
      if (channel) void supabase!.removeChannel(channel);
    };
  }, [roomId, playerId, load, addAnswer]);

  const sendAnswer = useCallback(
    (turnId: string, text: string) => {
      if (!playerId) return;
      const clean = text.slice(0, 280);
      addAnswer({ turnId, playerId, text: clean });
      void channelRef.current?.send({ type: 'broadcast', event: 'answer', payload: { turn_id: turnId, player_id: playerId, text: clean } });
    },
    [playerId, addAnswer],
  );

  return { snapshot, online, connected, ended, clockOffset, reload: load, answers, sendAnswer };
}
