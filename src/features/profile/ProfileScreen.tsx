import { useState } from 'react';
import { LuArrowLeft, LuCheck, LuMail, LuUserRound } from 'react-icons/lu';
import { Avatar } from '../../components/avatars/Avatar';
import { AVATARS } from '../../components/avatars/avatars';
import { Button, IconButton } from '../../components/ui/Button';
import { TextField } from '../../components/ui/Controls';
import { navigate, useLocation } from '../../lib/router';
import { api, ensureSession, GameError, linkOrSignInEmail } from '../../lib/supabase/api';
import { isLive } from '../../lib/supabase/client';
import { profile, useStore } from '../../lib/storage';
import { CODE_ALPHABET } from './JoinScreen';

function randomCode() {
  return Array.from({ length: 6 }, () => CODE_ALPHABET[Math.floor(Math.random() * CODE_ALPHABET.length)]).join('');
}

/**
 * E2 + E3 : confirmation d'âge (D-P1), choix invité ou compte (D-T2), pseudo et avatar.
 */
export function ProfileScreen() {
  const { query } = useLocation();
  const p = useStore(profile);
  const [nickname, setNickname] = useState(p.nickname);
  const [avatarId, setAvatarId] = useState(p.avatarId || AVATARS[Math.floor(Math.random() * AVATARS.length)].id);
  const [identity, setIdentity] = useState<'guest' | 'account'>(p.identity || 'guest');
  const [email, setEmail] = useState(p.email);
  const [age, setAge] = useState(p.ageConfirmed);
  const [touched, setTouched] = useState(false);
  const [busy, setBusy] = useState(false);
  const [serverError, setServerError] = useState<string | null>(null);
  const [mailSent, setMailSent] = useState<{ email: string; kind: 'linked' | 'sign_in'; next: string } | null>(null);

  const nickOk = nickname.trim().length >= 2 && nickname.trim().length <= 20;
  const emailOk = identity === 'guest' || /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);
  const valid = nickOk && emailOk && age;

  const suite = query.get('suite');

  const submit = async () => {
    setTouched(true);
    setServerError(null);
    if (!valid) return;
    const nick = nickname.trim();
    profile.set({ nickname: nick, avatarId, identity, email: identity === 'account' ? email : '', ageConfirmed: true });

    // Démo locale (serveur non configuré, ou démo demandée)
    if (suite === 'demo') {
      navigate('/demo');
      return;
    }
    if (!isLive) {
      navigate(suite === 'rejoindre' && query.get('code') ? `/salle/${query.get('code')}` : `/salle/${randomCode()}`);
      return;
    }

    setBusy(true);
    try {
      await ensureSession();
      let next = '/';
      if (suite === 'rejoindre' && query.get('code')) {
        next = `/salle/${query.get('code')}`;
      } else {
        const room = await api.createRoom(nick, avatarId, true);
        next = `/salle/${room.code}`;
      }
      if (identity === 'account' && email) {
        // Compte facultatif (D-T2) : on n'attend pas le clic sur le lien pour jouer
        const kind = await linkOrSignInEmail(email.trim());
        setMailSent({ email: email.trim(), kind, next });
        return;
      }
      navigate(next);
    } catch (e) {
      setServerError(e instanceof GameError ? e.message : 'Une erreur est survenue. Réessaie.');
    } finally {
      setBusy(false);
    }
  };

  if (mailSent) {
    return (
      <main className="screen profile center-screen">
        <Avatar id={avatarId} size={120} />
        <h1 className="page-title">Vérifie ta boîte mail</h1>
        <p className="muted" style={{ maxWidth: '36ch' }}>
          {mailSent.kind === 'linked'
            ? `Un lien de confirmation a été envoyé à ${mailSent.email}. Clique dessus pour activer ton compte. En attendant, tu peux déjà jouer : ta place est gardée.`
            : `Un compte existe déjà avec ${mailSent.email}. Ouvre le lien reçu sur ce téléphone pour te connecter. Tu peux aussi continuer en invité.`}
        </p>
        <Button variant="turquoise" size="lg" block onClick={() => navigate(mailSent.next)}>
          Continuer vers la salle
        </Button>
      </main>
    );
  }

  const selected = AVATARS.find((a) => a.id === avatarId)!;

  return (
    <main className="screen profile">
      <div className="topbar">
        <IconButton label="Retour" onClick={() => navigate(suite === 'rejoindre' ? '/rejoindre' : '/')}>
          <LuArrowLeft />
        </IconButton>
      </div>

      <form
        className="stack"
        noValidate
        onSubmit={(e) => {
          e.preventDefault();
          void submit();
        }}
      >
        <div className="profile__hero">
          <Avatar id={avatarId} size={120} />
          <div>
            <h1 className="page-title">{nickname.trim() || 'Qui es-tu ?'}</h1>
            <p className="muted">{selected.name} te va bien.</p>
          </div>
        </div>

        <TextField
          label="Ton pseudo"
          value={nickname}
          maxLength={20}
          onChange={(e) => setNickname(e.target.value)}
          placeholder="Comment les autres te verront"
          error={touched && !nickOk ? 'Entre 2 et 20 caractères.' : undefined}
          autoComplete="nickname"
        />

        <fieldset className="avatar-picker">
          <legend className="field__label">Ton avatar</legend>
          <div className="avatar-picker__grid">
            {AVATARS.map((a) => (
              <button
                key={a.id}
                type="button"
                className={`avatar-picker__item ${a.id === avatarId ? 'is-on' : ''}`}
                aria-pressed={a.id === avatarId}
                aria-label={a.name}
                onClick={() => setAvatarId(a.id)}
              >
                <Avatar id={a.id} size={56} />
              </button>
            ))}
          </div>
        </fieldset>

        <fieldset className="identity">
          <legend className="field__label">Comment veux-tu jouer ?</legend>
          <div className="identity__options">
            <button type="button" className={`identity__opt ${identity === 'guest' ? 'is-on' : ''}`} aria-pressed={identity === 'guest'} onClick={() => setIdentity('guest')}>
              <LuUserRound aria-hidden="true" />
              <span className="identity__name">En invité</span>
              <span className="identity__desc">Sans email. Tu es reconnu sur cet appareil uniquement.</span>
            </button>
            <button type="button" className={`identity__opt ${identity === 'account' ? 'is-on' : ''}`} aria-pressed={identity === 'account'} onClick={() => setIdentity('account')}>
              <LuMail aria-hidden="true" />
              <span className="identity__name">Avec un compte</span>
              <span className="identity__desc">Un lien de connexion par email. Tu retrouves ta place depuis n’importe quel appareil.</span>
            </button>
          </div>
          {identity === 'account' && (
            <TextField
              label="Ton email"
              type="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              placeholder="toi@exemple.fr"
              autoComplete="email"
              error={touched && !emailOk ? 'Cette adresse ne semble pas valide.' : undefined}
              hint={isLive ? "Tu recevras un lien de connexion. Seul ton email est conservé, jamais tes réponses." : "Démo : aucun email n’est envoyé. Seul ton email serait conservé, jamais tes réponses."}
            />
          )}
        </fieldset>

        <label className={`age-check ${touched && !age ? 'is-error' : ''}`}>
          <input type="checkbox" checked={age} onChange={(e) => setAge(e.target.checked)} />
          <span className="age-check__box" aria-hidden="true">
            <LuCheck />
          </span>
          <span>
            <strong>J’ai 18 ans ou plus.</strong> Certaines cartes parlent de relations et d’intimité. Tu peux refuser toute carte personnelle, sans pénalité.
          </span>
        </label>

        {serverError && (
          <p className="lobby__error" role="alert">
            {serverError}
          </p>
        )}
        <Button type="submit" variant="turquoise" size="lg" block loading={busy}>
          {busy ? 'Connexion…' : suite === 'rejoindre' ? 'Entrer dans la salle' : suite === 'demo' ? 'Lancer la démo' : 'Créer la salle'}
        </Button>
      </form>
    </main>
  );
}
