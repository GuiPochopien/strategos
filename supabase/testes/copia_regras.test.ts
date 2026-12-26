/**
 * A cópia das regras usada no deploy (supabase/functions/_shared/regras/) tem de ser igual à
 * fonte (pacotes/regras). Se falhar: rode `deno run --allow-read --allow-write ferramentas/copiar_regras.ts`.
 */
import { assertEquals } from "@std/assert";
import { arquivosDasRegras, moduloConfigAtual } from "../../ferramentas/copiar_regras.ts";

Deno.test("a cópia das regras para o deploy está igual a pacotes/regras", () => {
  const raiz = new URL("../../", import.meta.url);
  const naCopia = [...Deno.readDirSync(new URL("supabase/functions/_shared/regras/src/", raiz))]
    .map((e) => `src/${e.name}`);
  assertEquals(["mod.ts", ...naCopia.sort()], arquivosDasRegras(), "arquivos diferentes: rode copiar_regras.ts");
  for (const f of arquivosDasRegras()) {
    const fonte = Deno.readTextFileSync(new URL(`pacotes/regras/${f}`, raiz));
    const copia = Deno.readTextFileSync(new URL(`supabase/functions/_shared/regras/${f}`, raiz));
    assertEquals(copia === fonte, true, `${f} está desatualizado: rode ferramentas/copiar_regras.ts`);
  }
  const config = Deno.readTextFileSync(new URL("supabase/functions/_shared/regras/config_atual.ts", raiz));
  assertEquals(
    config === moduloConfigAtual(),
    true,
    "config_atual.ts desatualizado: rode ferramentas/copiar_regras.ts",
  );
});
