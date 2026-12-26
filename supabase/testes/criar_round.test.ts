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
    // ativar outro round encerra o ativo de antes (no banco, só um ativo por vez)
    const x = await criarRound(sql, CONFIG, { nome: "X", inicio, alfa: true, ativar: true });
    const estados = await sql`select id::text as id, estado from rounds order by id`;
    assertEquals(estados.map((r) => r.estado), ["encerrado", "preparando", "ativo"]);
    assertEquals(estados[2].id, x.roundId);
    // config inválido não é gravado
    await assertRejects(() =>
      criarRound(sql, { ...CONFIG, turnos: {} }, { nome: "Y", inicio, alfa: true, ativar: false })
    );
    assertEquals((await sql`select count(*)::int as n from config_regras`)[0].n, 1);
  } finally {
    await sql.end();
  }
});

Deno.test("criar round de teste acelerado: ajustes só na cópia do config deste round", async () => {
  const sql = await criarBancoDeTeste();
  try {
    const inicio = new Date(Date.UTC(2027, 0, 10, 12));
    const r = await criarRound(sql, CONFIG, {
      nome: "Teste",
      inicio,
      alfa: true,
      ativar: true,
      ajustes: { turnosPorHora: 30, dias: 3, protecaoHoras: 2 },
    });
    assertEquals(r.fim.getTime() - inicio.getTime(), 3 * 24 * 3_600_000);
    const [c] = await sql`select versao, conteudo from config_regras where id = ${r.configId}`;
    assertEquals(c.versao, `${CONFIG._versao}-teste`);
    assertEquals(c.conteudo.turnos.por_hora, 30);
    assertEquals(c.conteudo.turnos.maximo_acumulado, 1080); // as mesmas 36 h de acúmulo
    assertEquals(c.conteudo.inicio.protecao_horas, 2);
    assertEquals(CONFIG.turnos.por_hora, 3); // o original não muda
    await assertRejects(() =>
      criarRound(sql, CONFIG, { nome: "Z", inicio, alfa: true, ativar: false, ajustes: { dias: 0 } })
    );
  } finally {
    await sql.end();
  }
});
