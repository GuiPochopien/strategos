/**
 * Único ponto de dependências externas das Edge Functions.
 *
 * As regras vêm da cópia de `pacotes/regras` em `_shared/regras/` (o deploy no Supabase só
 * empacota o que está dentro de `supabase/functions`). A fonte é `pacotes/regras`: depois de
 * mudar uma regra, rode `ferramentas/copiar_regras.ts`; o teste copia_regras.test.ts confere.
 */
export * from "./regras/mod.ts";
export { CONFIG_ATUAL } from "./regras/config_atual.ts";

import postgres from "npm:postgres@3.4.11";
export { postgres };
export type Sql = postgres.Sql;
export type TransactionSql = postgres.TransactionSql;

export { createClient } from "npm:@supabase/supabase-js@2.120.1";
