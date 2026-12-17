// Edge Function `jogo`: ver ../_shared/http.ts para as rotas.
import { criarHandler } from "../_shared/http.ts";
import { autenticadorSupabase, conectarBanco } from "../_shared/supabase.ts";

Deno.serve(criarHandler({ sql: conectarBanco(), autenticar: autenticadorSupabase() }));
