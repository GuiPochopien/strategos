/**
 * Economia pelo relógio, energia e engano no servidor (decisões 39 a 42), contra um Postgres local: a produção anda
 * sozinha ao ler, ler não grava, demolir, dispensar e parecer fraco com prévia, histórico e recusa clara, dois pedidos
 * ao mesmo tempo não pagam nem produzem duas vezes, e um império ausente 30 dias carrega rápido e fica no armazém.
 */
import { assert, assertEquals, assertFalse } from "@std/assert";
import { criarBancoDeTeste, type Sql } from "./banco.ts";
import { criarHandler } from "../functions/_shared/http.ts";
import { ErroServico } from "../functions/_shared/erros.ts";
import { criarImperiosDeTreino } from "../../ferramentas/criar_treino.ts";

const CONFIG_JSON = JSON.parse(Deno.readTextFileSync(new URL("../../game_config.json", import.meta.url)));
const H = 3_600_000;
const T0 = new Date(Date.UTC(2026, 11, 1, 12));

// deno-lint-ignore no-explicit-any
type Json = any;

Deno.test("economia pelo relógio no servidor", async (t) => {
  const sql: Sql = await criarBancoDeTeste(4);
  let agora = new Date(T0.getTime() + 2 * H);
  const handler = criarHandler({
    sql,
    agora: () => agora,
    autenticar: async (token) => {
      if (!/^[0-9a-f-]{36}$/.test(token)) throw new ErroServico("nao_autenticado", 401, "token inválido");
      return await Promise.resolve(token);
    },
  });
  const chamar = async (rota: string, usuario: string, corpo?: unknown): Promise<Json> => {
    const r = await handler(
      new Request(`http://local/jogo/${rota}`, {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${usuario}` },
        body: corpo === undefined ? undefined : JSON.stringify(corpo),
      }),
    );
    const b = await r.json();
    if (r.status !== 200 && r.status !== 201) throw new Error(`${rota}: ${r.status} ${JSON.stringify(b)}`);
    return b;
  };
  const acao = (u: string, corpo: unknown) => chamar("acao", u, corpo);
  const previa = (u: string, corpo: unknown) => chamar("previa", u, corpo);
  const novoUsuario = async (email: string) =>
    (await sql`insert into auth.users (email) values (${email}) returning id`)[0].id as string;
  const linha = async (id: string) => (await sql`select * from imperios where id = ${id}`)[0];
  const entrar = async (u: string, nome: string, civilizacao = "bizancio") =>
    (await chamar("entrar", u, { nomeExibicao: nome, nomeImperio: nome, civilizacao })).imperioId as string;

  try {
    const [cfg] = await sql`
      insert into config_regras (versao, conteudo) values ('v0.4', ${sql.json(CONFIG_JSON)}) returning id`;
    const [round] = await sql`
      insert into rounds (nome, config_id, inicio, fim, estado)
      values ('Relógio', ${cfg.id}, ${T0}, ${new Date(T0.getTime() + 60 * 24 * H)}, 'ativo') returning id::text`;
    const ana = await novoUsuario("ana@teste");
    const anaId = await entrar(ana, "Ana");
    const [t12] = await criarImperiosDeTreino(sql, round.id, [12]);

    await t.step("entrada: energia cheia, economia contando desde agora", async () => {
      const l = await linha(anaId);
      assertEquals(l.turnos, CONFIG_JSON.energia.inicial);
      assertEquals(l.economia_em.getTime(), agora.getTime());
      const e = await chamar("estado", ana);
      assert(e.derivados.economia, "o /estado traz a economia");
      assertEquals(e.derivados.energia.maximo, CONFIG_JSON.energia.maximo);
      assertEquals(e.derivados.custoExplorar.turnos, CONFIG_JSON.energia.acoes.explorar);
    });

    await t.step("sem tutorial: as recompensas de todos os passos entram na criação do império", async () => {
      const e = await chamar("estado", ana);
      assert(e.tutorial.passos.every((p: Json) => p.recebido), JSON.stringify(e.tutorial.passos));
      assertEquals(e.estado.construcoes.mina, 1);
      assertEquals(e.estado.tropas.infantaria, 50);
      const [h] = await sql`select tipo, aceita from acoes where imperio_id = ${anaId} and tipo = 'pular_tutorial'`;
      assertEquals([h.tipo, h.aceita], ["pular_tutorial", true]);
      const pular = await previa(ana, { acao: "pular_tutorial" });
      assertEquals([pular.ok, pular.motivo], [false, "tutorial_concluido"]);
    });

    await t.step("a produção anda sozinha ao ler, e ler não grava nada", async () => {
      const antes = await chamar("estado", ana);
      const gravado = await linha(anaId);
      agora = new Date(agora.getTime() + 2 * H); // 6 turnos de economia
      const depois = await chamar("estado", ana);
      const saldo = antes.derivados.economia.saldoPorTurno;
      for (const r of ["ouro", "comida"] as const) {
        if (saldo[r] > 0) assert(depois.estado.recursos[r] > antes.estado.recursos[r], r);
      }
      const ainda = await linha(anaId);
      assertEquals([ainda.ouro, ainda.economia_em.getTime()], [gravado.ouro, gravado.economia_em.getTime()]);
    });

    await t.step("governar não existe mais; construir gasta 1 turno por obra", async () => {
      const g = await previa(ana, { acao: "governar", n: 5 });
      assertEquals([g.ok, g.motivo], [false, "pedido_invalido"]);
      const energia = (await chamar("estado", ana)).estado.turnos;
      const r = await acao(ana, { acao: "construir", tipo: "fazenda", n: 1 });
      assert(r.ok, r.mensagem);
      assertEquals(r.turnosGastos, CONFIG_JSON.energia.acoes.construir);
      assert(r.saldoPorTurnoDepois, "a resposta traz o saldo por turno depois");
      assertEquals((await chamar("estado", ana)).estado.turnos, energia - CONFIG_JSON.energia.acoes.construir);
      // a gravação leva a economia até o último turno inteiro
      const l = await linha(anaId);
      assert(l.economia_em.getTime() <= agora.getTime());
      assert(agora.getTime() - l.economia_em.getTime() < H / 3);
    });

    await t.step("demolir: prévia, ação, histórico e recusa clara", async () => {
      const e = await chamar("estado", ana);
      const fazendas = e.estado.construcoes.fazenda;
      const p = await previa(ana, { acao: "demolir", tipo: "fazenda", n: 1 });
      assert(p.ok, p.mensagem);
      assert(p.custo.ouro < 0, "demolir devolve recursos (custo negativo)");
      const r = await acao(ana, { acao: "demolir", tipo: "fazenda", n: 1 });
      assert(r.ok);
      assertEquals((await chamar("estado", ana)).estado.construcoes.fazenda, fazendas - 1);
      const sem = await previa(ana, { acao: "demolir", tipo: "quartel", n: 1 });
      assertEquals([sem.ok, sem.motivo], [false, "sem_construcao"]);
      const [h] = await sql`select tipo, aceita from acoes where imperio_id = ${anaId} order by id desc limit 1`;
      assertEquals([h.tipo, h.aceita], ["demolir", true]);
    });

    await t.step("dispensar: imediato e sem custo; recusa sem tropas", async () => {
      // o tutorial pulado deu 50 infantarias, que enchem o exército (10% da população)
      const tinha = (await chamar("estado", ana)).estado.tropas.infantaria;
      const cheio = await previa(ana, { acao: "treinar", tropas: { infantaria: 10 } });
      assertEquals([cheio.ok, cheio.motivo], [false, "limite_exercito"]);
      const r = await acao(ana, { acao: "dispensar", tipo: "infantaria", n: 4 });
      assert(r.ok, r.mensagem);
      assertEquals(r.turnosGastos, 0);
      assertEquals((await chamar("estado", ana)).estado.tropas.infantaria, tinha - 4);
      const sem = await previa(ana, { acao: "dispensar", tipo: "cavalaria", n: 1 });
      assertEquals([sem.ok, sem.motivo], [false, "sem_tropas"]);
    });

    await t.step("parecer fraco: gasta energia, fica no /estado, o espião não sabe", async () => {
      const bia = await novoUsuario("bia@teste");
      const biaId = await entrar(bia, "Bia", "roma");
      const energia = (await linha(biaId)).turnos;
      const p = await previa(bia, { acao: "parecer_fraco" });
      assertEquals([p.ok, p.energiaGasta], [true, CONFIG_JSON.energia.acoes.parecer_fraco]);
      const r = await acao(bia, { acao: "parecer_fraco" });
      assert(r.ok, r.mensagem);
      assertEquals((await linha(biaId)).turnos, energia - CONFIG_JSON.energia.acoes.parecer_fraco);
      assert((await chamar("estado", bia)).derivados.fracoAte);
      const outra = await previa(bia, { acao: "parecer_fraco" });
      assertEquals([outra.ok, outra.motivo], [false, "ja_ativo"]);
      // um espião da Ana espiona a Bia: o relatório nunca diz se foi enganado
      assert((await acao(ana, { acao: "treinar", tropas: { espioes: 5 } })).ok); // até o limite próprio (decisão 50)
      const esp = await acao(ana, { acao: "espionar", alvo: biaId });
      if (esp.ok) assertEquals(esp.relatorio?.enganado, undefined);
      const rel = await chamar("relatorios", ana);
      for (const e of rel.espionagens) assertEquals(e.relatorio?.enganado, undefined);
    });

    await t.step("energia: atacar gasta a energia do config", async () => {
      const energia = (await chamar("estado", ana)).estado.turnos;
      const p = await previa(ana, { acao: "atacar", alvo: t12, tipo: "saque", tropas: { infantaria: 20 } });
      if (p.ok) {
        assert(p.turnosGastos > 0 && p.turnosGastos <= energia);
      } else {
        // sem energia suficiente, a recusa fala em turnos (o nome da energia no jogo)
        assert(/turnos/.test(p.mensagem), p.mensagem);
      }
    });

    await t.step("decisão 50: em trégua pode atacar (a trégua acaba); o treino conta como jogador", async () => {
      await sql`update imperios set tregua_ate = ${new Date(agora.getTime() + H)} where id = ${anaId}`;
      const esp = await previa(ana, { acao: "espionar", alvo: t12 });
      assertEquals([esp.ok, esp.encerraTregua], [true, true], JSON.stringify(esp));
      const atk = await previa(ana, { acao: "atacar", alvo: t12, tipo: "saque", tropas: { infantaria: 1 } });
      assertEquals([atk.ok, atk.encerraTregua], [true, true], JSON.stringify(atk));
      // os espiões têm limite próprio
      const demais = await previa(ana, { acao: "treinar", tropas: { espioes: 10 } });
      assertEquals(demais.motivo, "limite_espioes");
      await sql`update imperios set tregua_ate = null where id = ${anaId}`;
    });

    await t.step("dois pedidos ao mesmo tempo não pagam nem produzem duas vezes", async () => {
      const [u1, u2] = [await novoUsuario("c1@teste"), await novoUsuario("c2@teste")];
      const [i1, i2] = [await entrar(u1, "Ciro"), await entrar(u2, "Dario")];
      // os dois começam iguais (mesma civilização, mesma hora de entrada)
      await sql`update imperios set terreno = (select terreno from imperios where id = ${i1}) where id = ${i2}`;
      await sql`update imperios set ouro = 5000, pedra = 5000, ferro = 5000, comida = 5000 where id in (${i1}, ${i2})`;
      agora = new Date(agora.getTime() + 3 * H);
      const pedido = { acao: "construir", tipo: "mina", n: 1 };
      // um em seguida do outro num, os dois ao mesmo tempo no outro
      await acao(u1, pedido);
      await acao(u1, pedido);
      await Promise.all([acao(u2, pedido), acao(u2, pedido)]);
      const [a, b] = [await linha(i1), await linha(i2)];
      for (const r of ["ouro", "comida", "pedra", "ferro"]) assertEquals(Number(a[r]), Number(b[r]), r);
      assertEquals(a.economia_em.getTime(), b.economia_em.getTime());
    });

    await t.step("ausente 30 dias: carrega rápido e fica no armazém", async () => {
      agora = new Date(agora.getTime() + 30 * 24 * H);
      const inicio = performance.now();
      const e = await chamar("estado", ana);
      const ms = performance.now() - inicio;
      assert(ms < 2000, `o /estado levou ${ms.toFixed(0)} ms`);
      const teto = e.derivados.economia.teto;
      for (const r of ["ouro", "comida", "pedra", "ferro"]) {
        assert(e.estado.recursos[r] <= Math.max(teto[r], 0) + 1e-6, `${r} ${e.estado.recursos[r]} > ${teto[r]}`);
      }
      // o ranking também calcula todos até agora
      const inicioR = performance.now();
      await chamar("ranking", ana);
      assert(performance.now() - inicioR < 5000);
    });
  } finally {
    await sql.end();
  }
});
