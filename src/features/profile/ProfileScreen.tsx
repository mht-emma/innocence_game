import { useState } from 'react';
import { LuArrowLeft, LuCheck, LuMail, LuUserRound } from 'react-icons/lu';
import { Avatar } from '../../components/avatars/Avatar';
import { AVATARS } from '../../components/avatars/avatars';
import { Button, IconButton } from '../../components/ui/Button';
import { TextField } from '../../components/ui/Controls';
import { navigate, useLocation } from '../../lib/router';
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

  const nickOk = nickname.trim().length >= 2 && nickname.trim().length <= 20;
  const emailOk = identity === 'guest' || /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);
  const valid = nickOk && emailOk && age;

  const submit = () => {
    setTouched(true);
    if (!valid) return;
    profile.set({ nickname: nickname.trim(), avatarId, identity, email: identity === 'account' ? email : '', ageConfirmed: true });
    const code = query.get('suite') === 'rejoindre' && query.get('code') ? query.get('code')! : randomCode();
    navigate(`/salle/${code}`);
  };

  const selected = AVATARS.find((a) => a.id === avatarId)!;

  return (
    <main className="screen profile">
      <div className="topbar">
        <IconButton label="Retour" onClick={() => navigate(query.get('suite') === 'rejoindre' ? '/rejoindre' : '/')}>
          <LuArrowLeft />
        </IconButton>
      </div>

      <form
        className="stack"
        noValidate
        onSubmit={(e) => {
          e.preventDefault();
          submit();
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
              hint="Démo : l’envoi du lien de connexion sera branché en Phase 4. Seul ton email est conservé, jamais tes réponses."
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

        <Button type="submit" variant="turquoise" size="lg" block>
          {query.get('suite') === 'rejoindre' ? 'Entrer dans la salle' : 'Créer la salle'}
        </Button>
      </form>
    </main>
  );
}
