import { assertEquals, assertRejects } from "@std/assert";
import { criarBancoDeTeste } from "./banco.ts";
import { criarRound } from "../../ferramentas/criar_round.ts";

const CONFIG = JSON.parse(Deno.readTextFileSync(new URL("../../game_config.json", import.meta.url)));

Deno.test("criar round: duração do config e reaproveitamento da versão do config", async () => {
  const sql = await criarBancoDeTeste();
  try {
    const inicio = new Date(Date.UTC(2027, 0, 10, 12));
    const a = await criarRound(sql, CONFIG, { nome: "Alfa 1", inicio, alfa: true, ativar: true });
    assertEquals(a.fim.getTime() - inicio.getTime(), 14 * 24 * 3_600_000);
    const b = await criarRound(sql, CONFIG, { nome: "Round 1", inicio, alfa: false, ativar: false });
    assertEquals(b.fim.getTime() - inicio.getTime(), 30 * 24 * 3_600_000);
    assertEquals(b.configId, a.configId);
    assertEquals((await sql`select count(*)::int as n from config_regras`)[0].n, 1);
    // segundo round ativo é recusado pelo banco
    await assertRejects(() => criarRound(sql, CONFIG, { nome: "X", inicio, alfa: true, ativar: true }));
    // config inválido não é gravado
    await assertRejects(() =>
      criarRound(sql, { ...CONFIG, turnos: {} }, { nome: "Y", inicio, alfa: true, ativar: false })
    );
    assertEquals((await sql`select count(*)::int as n from config_regras`)[0].n, 1);
  } finally {
    await sql.end();
  }
});
