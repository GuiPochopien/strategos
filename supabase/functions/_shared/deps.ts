/**
 * Único ponto de dependências externas das Edge Functions.
 *
 * As regras vêm direto de `pacotes/regras`. Se a publicação no Supabase não aceitar
 * importar fora de `supabase/functions`, troque só esta linha por uma cópia em `_shared/`.
 */
export * from "../../../pacotes/regras/mod.ts";

import postgres from "npm:postgres@3.4.11";
export { postgres };
export type Sql = postgres.Sql;
export type TransactionSql = postgres.TransactionSql;

export { createClient } from "npm:@supabase/supabase-js@2.120.1";
