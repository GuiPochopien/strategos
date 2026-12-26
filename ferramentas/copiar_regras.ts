/**
 * Copia o pacote de regras (pacotes/regras/mod.ts e src/) para supabase/functions/_shared/regras/,
 * para a publicação no Supabase levar as regras junto com a função (o deploy só empacota o que
 * está dentro de supabase/functions). A fonte continua sendo pacotes/regras: edite lá e rode
 * este script; o teste copia_regras.test.ts (supabase/testes) falha se a cópia ficar diferente.
 *
 * Uso (da raiz): deno run --allow-read --allow-write ferramentas/copiar_regras.ts
 */
const RAIZ = new URL("../", import.meta.url);
const origem = new URL("pacotes/regras/", RAIZ);
const destino = new URL("supabase/functions/_shared/regras/", RAIZ);

/** Arquivos que vão para a cópia, relativos a pacotes/regras/. */
export function arquivosDasRegras(): string[] {
  const src = [...Deno.readDirSync(new URL("src/", origem))]
    .filter((e) => e.isFile && e.name.endsWith(".ts"))
    .map((e) => `src/${e.name}`)
    .sort();
  return ["mod.ts", ...src];
}

/**
 * O game_config.json atual como módulo, para o servidor completar o config gravado de um round antigo com os blocos
 * que vieram depois (ver `completarConfig` em repositorio.ts).
 */
export function moduloConfigAtual(): string {
  const json = Deno.readTextFileSync(new URL("game_config.json", RAIZ));
  return "// deno-fmt-ignore-file\n// Cópia gerada do game_config.json atual: não editar (ferramentas/copiar_regras.ts).\n" +
    `export const CONFIG_ATUAL: Record<string, unknown> = ${JSON.stringify(JSON.parse(json))};\n`;
}

function copiar() {
  try {
    Deno.removeSync(destino, { recursive: true });
  } catch (e) {
    if (!(e instanceof Deno.errors.NotFound)) throw e;
  }
  Deno.mkdirSync(new URL("src/", destino), { recursive: true });
  for (const f of arquivosDasRegras()) {
    Deno.copyFileSync(new URL(f, origem), new URL(f, destino));
  }
  Deno.writeTextFileSync(new URL("config_atual.ts", destino), moduloConfigAtual());
  Deno.writeTextFileSync(
    new URL("LEIA-ME.md", destino),
    "# Cópia gerada: não editar\n\nCópia de `pacotes/regras` para o deploy das Edge Functions. Edite em `pacotes/regras` e rode\n" +
      "`deno run --allow-read --allow-write ferramentas/copiar_regras.ts` (da raiz).\n",
  );
  console.log(
    `${arquivosDasRegras().length} arquivos copiados para supabase/functions/_shared/regras/`,
  );
}

if (import.meta.main) copiar();
