/** Ligações reais com o Supabase (usadas só em produção; os testes injetam as suas). */
import { createClient, postgres, type Sql } from "./deps.ts";
import { ErroServico } from "./erros.ts";

function variavel(nome: string): string {
  const v = Deno.env.get(nome);
  if (!v) throw new Error(`variável de ambiente ${nome} não definida`);
  return v;
}

/**
 * Conexão direta ao Postgres (SUPABASE_DB_URL é fornecida pelo Supabase às Edge Functions).
 * `prepare: false` porque a conexão pode passar pelo pooler em modo transação.
 */
export function conectarBanco(): Sql {
  return postgres(variavel("SUPABASE_DB_URL"), { prepare: false, max: 3 });
}

/** Confere o token do usuário no Supabase Auth e devolve o id do usuário. */
export function autenticadorSupabase(): (token: string) => Promise<string> {
  const chave = Deno.env.get("SUPABASE_ANON_KEY") ??
    variavel("SUPABASE_PUBLISHABLE_KEY");
  const supabase = createClient(variavel("SUPABASE_URL"), chave, {
    auth: { persistSession: false },
  });
  return async (token) => {
    const { data, error } = await supabase.auth.getUser(token);
    if (error || !data.user) {
      throw new ErroServico(
        "nao_autenticado",
        401,
        "sessão inválida ou expirada",
      );
    }
    return data.user.id;
  };
}
