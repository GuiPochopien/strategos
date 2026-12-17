/**
 * Cria um banco de teste do zero: stub do Supabase + todas as migrações, em ordem.
 *
 * Precisa de um Postgres local. Padrão: postgres://postgres:postgres@localhost:5432/postgres
 * (mude com a variável DATABASE_URL).
 */
import postgres from "postgres";

const URL_ADMIN = Deno.env.get("DATABASE_URL") ?? "postgres://postgres:postgres@localhost:5432/postgres";
const NOME_BANCO = "strategos_teste";

export type Sql = ReturnType<typeof postgres>;

export async function criarBancoDeTeste(conexoes = 1): Promise<Sql> {
  const admin = postgres(URL_ADMIN, { max: 1, onnotice: () => {} });
  await admin.unsafe(`drop database if exists ${NOME_BANCO} with (force)`);
  await admin.unsafe(`create database ${NOME_BANCO}`);
  await admin.end();

  const url = new URL(URL_ADMIN);
  url.pathname = `/${NOME_BANCO}`;
  const sql = postgres(url.toString(), { max: conexoes, onnotice: () => {} });

  await sql.unsafe(Deno.readTextFileSync(new URL("./stub_supabase.sql", import.meta.url)));
  const pasta = new URL("../migrations/", import.meta.url);
  const migracoes = [...Deno.readDirSync(pasta)].map((e) => e.name).filter((n) => n.endsWith(".sql")).sort();
  for (const nome of migracoes) {
    try {
      await sql.unsafe(Deno.readTextFileSync(new URL(nome, pasta)));
    } catch (e) {
      throw new Error(`migração ${nome} falhou: ${(e as Error).message}`);
    }
  }
  return sql;
}

/** Roda `fn` como o app rodaria: papel `authenticated` (ou `anon`) com o JWT do usuário. */
export async function comoApp<T>(
  sql: Sql,
  usuario: string | null,
  fn: (tx: Sql) => Promise<T>,
): Promise<T> {
  let resultado: T;
  await sql.begin(async (tx) => {
    const claims = usuario ? JSON.stringify({ sub: usuario, role: "authenticated" }) : "";
    await tx.unsafe(`set local role ${usuario ? "authenticated" : "anon"}`);
    await tx`select set_config('request.jwt.claims', ${claims}, true)`;
    resultado = await fn(tx as unknown as Sql);
  });
  return resultado!;
}
