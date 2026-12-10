import { useState } from 'react';
import { LuArrowLeft } from 'react-icons/lu';
import { Button, IconButton } from '../../components/ui/Button';
import { TextField } from '../../components/ui/Controls';
import { MascotSays } from '../../components/ui/GameBits';
import { navigate } from '../../lib/router';

/** Alphabet des codes de salle : sans 0/O/1/I pour éviter les confusions (DATABASE_SCHEMA). */
export const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

export function JoinScreen() {
  const [code, setCode] = useState('');
  const [error, setError] = useState('');

  const onChange = (v: string) => {
    setError('');
    setCode(
      v
        .toUpperCase()
        .split('')
        .filter((c) => CODE_ALPHABET.includes(c))
        .join('')
        .slice(0, 6),
    );
  };

  const submit = () => {
    if (code.length !== 6) {
      setError('Le code fait 6 caractères. Demande-le à l’hôte de la salle.');
      return;
    }
    navigate(`/profil?suite=rejoindre&code=${code}`);
  };

  return (
    <main className="screen">
      <div className="topbar">
        <IconButton label="Retour" onClick={() => navigate('/')}>
          <LuArrowLeft />
        </IconButton>
      </div>
      <form
        className="stack join"
        onSubmit={(e) => {
          e.preventDefault();
          submit();
        }}
      >
        <h1 className="page-title">Rejoindre une salle</h1>
        <MascotSays expression="wink">Un code, et je t’ouvre la porte.</MascotSays>
        <TextField
          label="Code de la salle"
          value={code}
          onChange={(e) => onChange(e.target.value)}
          placeholder="Ex. K7QM3P"
          autoComplete="off"
          autoCapitalize="characters"
          inputMode="text"
          className="field--code"
          error={error}
          hint="Tu peux aussi ouvrir directement le lien d’invitation."
        />
        <Button type="submit" variant="turquoise" size="lg" block>
          Continuer
        </Button>
      </form>
    </main>
  );
}
