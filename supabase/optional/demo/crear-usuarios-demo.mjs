// =============================================================================
// LATIDO · Datos DEMO (paso 1/2): crea las 10 cuentas de dueños de negocios DEMO
// -----------------------------------------------------------------------------
// Uso (desde Backend/):   node supabase/optional/demo/crear-usuarios-demo.mjs
// Luego (paso 2/2):       supabase.cmd db query --linked -f supabase/optional/demo/seed_demo.sql
// Borrar todo DEMO:       supabase.cmd db query --linked -f supabase/optional/demo/borrar_demo.sql
//
// Requiere SUPABASE_URL y SUPABASE_SECRET_KEY en Backend/.env (nunca en Git).
// Las cuentas usan el dominio reservado example.com: no se envía ningún email.
// Es idempotente: si la cuenta ya existe, la reutiliza.
// =============================================================================
import fs from 'node:fs';
import path from 'node:path';

const envPath = path.resolve(process.cwd(), '.env');
const env = Object.fromEntries(
  fs.readFileSync(envPath, 'utf8')
    .split(/\r?\n/)
    .filter(l => /^[A-Z0-9_]+=/.test(l))
    .map(l => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1).trim()])
);

const URL = (process.env.SUPABASE_URL || env.SUPABASE_URL || '').replace(/\/+$/, '');
const KEY = process.env.SUPABASE_SECRET_KEY || env.SUPABASE_SECRET_KEY;
if (!URL || !KEY) {
  console.error('Faltan SUPABASE_URL o SUPABASE_SECRET_KEY en Backend/.env');
  process.exit(1);
}

export const DEMO_PASSWORD = 'Demo-Latido-2026';
const OWNERS = [
  ['demo01.latido@example.com', 'Valeria Aroma'],
  ['demo02.latido@example.com', 'Vito Russo'],
  ['demo03.latido@example.com', 'Martín Levels'],
  ['demo04.latido@example.com', 'Paula Polar'],
  ['demo05.latido@example.com', 'Facundo Filo'],
  ['demo06.latido@example.com', 'Carolina Esquina'],
  ['demo07.latido@example.com', 'Sergio Salud'],
  ['demo08.latido@example.com', 'Lucía Mirador'],
  ['demo09.latido@example.com', 'Bruno Burbuja'],
  ['demo10.latido@example.com', 'Inés Visión']
];

const headers = { apikey: KEY, Authorization: `Bearer ${KEY}`, 'Content-Type': 'application/json' };

async function findUser(email) {
  for (let page = 1; page <= 10; page++) {
    const res = await fetch(`${URL}/auth/v1/admin/users?page=${page}&per_page=200`, { headers });
    const json = await res.json();
    const users = json.users || [];
    const hit = users.find(u => u.email?.toLowerCase() === email);
    if (hit) return hit;
    if (users.length < 200) return null;
  }
  return null;
}

let created = 0;
for (const [email, fullName] of OWNERS) {
  const existing = await findUser(email);
  if (existing) {
    console.log(`= ya existe  ${email}`);
    continue;
  }
  const res = await fetch(`${URL}/auth/v1/admin/users`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ email, password: DEMO_PASSWORD, email_confirm: true, user_metadata: { full_name: fullName } })
  });
  if (!res.ok) {
    console.error(`✘ ${email}: ${res.status} ${await res.text()}`);
    process.exitCode = 1;
    continue;
  }
  created++;
  console.log(`✔ creada     ${email}`);
}
console.log(`\nCuentas DEMO nuevas: ${created} · contraseña: ${DEMO_PASSWORD}`);
