// Génère la migration des cartes et le fichier d'installation tout-en-un.
// Usage : node scripts/build-sql.mjs
//  • supabase/migrations/20261211000003_cards.sql  (table + 366 cartes, depuis supabase/seed/cards/*.json)
//  • supabase/INSTALL.sql                          (toutes les migrations, à coller dans l'éditeur SQL de Supabase)
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';

const root = new URL('../supabase/', import.meta.url);
const q = (v) => (v === null || v === undefined ? 'null' : `'${String(v).replace(/'/g, "''")}'`);

const cards = readdirSync(new URL('seed/cards/', root))
  .filter((f) => f.endsWith('.json'))
  .sort()
  .flatMap((f) => JSON.parse(readFileSync(new URL(`seed/cards/${f}`, root), 'utf8')).cards);

const rows = cards.map(
  (c) =>
    `  (${q(c.id)}, ${c.level}, ${q(c.kind)}, ${q(c.format)}, ${c.personal}, ${c.points}, ${q(c.text)}, ${c.effect ? `${q(JSON.stringify(c.effect))}::jsonb` : 'null'})`,
);

const cardsSql = `-- ════════════════════════════════════════════════════════════════════════════
-- INNOCENCE — Migration 3 : banque de cartes (${cards.length} cartes)
-- ⚠ FICHIER GÉNÉRÉ par scripts/build-sql.mjs depuis supabase/seed/cards/*.json — ne pas modifier à la main.
-- Les navigateurs ne lisent jamais cette table (ils ne doivent pas voir les cartes à venir).
-- ════════════════════════════════════════════════════════════════════════════

create table if not exists public.cards (
  id text primary key check (id ~ '^(L[1-5]-[QDS]|TB)-[0-9]{3}$'),
  level smallint not null check (level between 0 and 5),
  kind text not null check (kind in ('question', 'challenge', 'surprise', 'tiebreak')),
  format text not null check (format in ('individual', 'collective', 'nomination')),
  is_personal boolean not null default false,
  points smallint not null check (points between 0 and 3),
  text text not null check (char_length(text) between 15 and 170),
  effect jsonb,
  active boolean not null default true
);
alter table public.cards enable row level security;
revoke all on public.cards from public, anon, authenticated;

insert into public.cards (id, level, kind, format, is_personal, points, text, effect) values
${rows.join(',\n')}
on conflict (id) do update set
  level = excluded.level, kind = excluded.kind, format = excluded.format, is_personal = excluded.is_personal,
  points = excluded.points, text = excluded.text, effect = excluded.effect, active = true;

-- Cartes retirées des fichiers : désactivées (jamais supprimées, pour ne pas casser une partie en cours)
update public.cards set active = false where id not in (${cards.map((c) => q(c.id)).join(', ')});
`;
writeFileSync(new URL('migrations/20261211000003_cards.sql', root), cardsSql);

const migrations = readdirSync(new URL('migrations/', root)).filter((f) => f.endsWith('.sql')).sort();
const bundle =
  `-- ════════════════════════════════════════════════════════════════════════════
-- INNOCENCE — INSTALLATION COMPLÈTE DE LA BASE (à coller dans Supabase → SQL Editor → Run)
-- ⚠ FICHIER GÉNÉRÉ par scripts/build-sql.mjs — contient, dans l'ordre : ${migrations.join(', ')}
-- Ré-exécutable sans risque : coller la version la plus récente après chaque mise à jour.
-- ════════════════════════════════════════════════════════════════════════════

` + migrations.map((f) => `-- ┌── ${f}\n${readFileSync(new URL(`migrations/${f}`, root), 'utf8')}\n`).join('\n');
writeFileSync(new URL('INSTALL.sql', root), bundle);
console.log(`Migration des cartes : ${cards.length} cartes. INSTALL.sql : ${migrations.length} migrations, ${(bundle.length / 1024).toFixed(0)} Ko.`);
