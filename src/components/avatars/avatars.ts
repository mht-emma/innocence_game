/**
 * Catalogue des 12 avatars (décision D-A4) : créatures originales de l'univers d'Innocence.
 * Chaque avatar est une combinaison de traits dessinés par <Avatar />.
 * L'identifiant (`id`) est la valeur stockée en base (`players.avatar_id`).
 */
export type EarKind = 'pointy' | 'round' | 'floppy' | 'horns' | 'antenna' | 'leaf' | 'fins' | 'tuft';
export type EyeKind = 'round' | 'sleepy' | 'dot' | 'cyclops' | 'sparkle' | 'glasses';
export type MouthKind = 'smile' | 'grin' | 'cat' | 'o' | 'tongue' | 'fang';
export type ExtraKind = 'none' | 'freckles' | 'scarf' | 'flower' | 'bow' | 'beanie' | 'stripe' | 'spots';

export interface AvatarDef {
  id: string;
  name: string;
  color: string;
  belly: string;
  ears: EarKind;
  eyes: EyeKind;
  mouth: MouthKind;
  extra: ExtraKind;
  accent: string;
}

export const AVATARS: AvatarDef[] = [
  { id: 'pistache', name: 'Pistache', color: '#9BCB6B', belly: '#F2F0C9', ears: 'leaf', eyes: 'round', mouth: 'cat', extra: 'freckles', accent: '#5E8F3A' },
  { id: 'grenadine', name: 'Grenadine', color: '#E8546B', belly: '#FCE3D8', ears: 'pointy', eyes: 'sparkle', mouth: 'fang', extra: 'bow', accent: '#F7EBD3' },
  { id: 'mochi', name: 'Mochi', color: '#F4C2C2', belly: '#FFF6EE', ears: 'round', eyes: 'dot', mouth: 'smile', extra: 'none', accent: '#E58C9C' },
  { id: 'brindille', name: 'Brindille', color: '#B48A5A', belly: '#F2DEC0', ears: 'antenna', eyes: 'glasses', mouth: 'smile', extra: 'scarf', accent: '#2EC4B6' },
  { id: 'cassis', name: 'Cassis', color: '#6B3E75', belly: '#E9D3EA', ears: 'horns', eyes: 'sleepy', mouth: 'fang', extra: 'spots', accent: '#D4A24C' },
  { id: 'nuage', name: 'Nuage', color: '#A9C8E8', belly: '#F4F8FC', ears: 'floppy', eyes: 'sleepy', mouth: 'o', extra: 'none', accent: '#6E93BC' },
  { id: 'praline', name: 'Praline', color: '#D9925B', belly: '#F8E2C6', ears: 'round', eyes: 'round', mouth: 'tongue', extra: 'beanie', accent: '#E84A7F' },
  { id: 'orage', name: 'Orage', color: '#4E6A8F', belly: '#D8E2EE', ears: 'tuft', eyes: 'cyclops', mouth: 'grin', extra: 'stripe', accent: '#F4B942' },
  { id: 'figue', name: 'Figue', color: '#8E4A6E', belly: '#F2D9E3', ears: 'fins', eyes: 'round', mouth: 'smile', extra: 'flower', accent: '#F4B942' },
  { id: 'zeste', name: 'Zeste', color: '#F2D04B', belly: '#FFF7D6', ears: 'pointy', eyes: 'dot', mouth: 'grin', extra: 'freckles', accent: '#C9861C' },
  { id: 'biscotte', name: 'Biscotte', color: '#E3B97A', belly: '#FBF0DC', ears: 'floppy', eyes: 'round', mouth: 'cat', extra: 'scarf', accent: '#C81D3A' },
  { id: 'abysse', name: 'Abysse', color: '#2D6E8E', belly: '#D6ECF2', ears: 'fins', eyes: 'sparkle', mouth: 'o', extra: 'spots', accent: '#8BEBDD' },
];

export const AVATAR_BY_ID: Record<string, AvatarDef> = Object.fromEntries(AVATARS.map((a) => [a.id, a]));

export function getAvatar(id: string | undefined): AvatarDef {
  return (id && AVATAR_BY_ID[id]) || AVATARS[0];
}
