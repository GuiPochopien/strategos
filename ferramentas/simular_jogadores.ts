/**
 * Jogadores automáticos: alguns impérios jogam um round inteiro contra a função `jogo` de verdade,
 * num Postgres local (o mesmo dos testes do servidor), com o relógio adiantado de sessão em sessão.
 * Serve para ver se o crescimento faz sentido (onde trava, o que sobra ou falta), não para validar
 * fórmulas: isso é o papel do simulador e dos testes.
 *
 * A estratégia imita o perfil "equilibrado" do simulador (simround.py, Mundo.sessao): ataca só com
 * relatório de espião e vantagem estimada de 1,4; treina até 70% do limite do exército (sem passar
 * de metade da sobra de ouro em manutenção); espiões
 * em 40% das províncias; muralha até 8; exercício uma vez por dia; e na economia constrói pela
 * prioridade do simulador (fazenda se falta comida, minas, casas se a população está no limite,
 * senão mercados; e, diferente dele, mercados primeiro quando a renda de ouro está baixa), explora quando não há província livre e governa com o que sobra. Tudo passa
 * pelas rotas /previa e /acao, como o app: nada é gravado direto no banco.
 *
 * Uso (de supabase/testes, para usar o import map de lá):
 *   cd supabase/testes && deno run -A --config deno.json ../../ferramentas/simular_jogadores.ts \
 *     [--dias 14] [--sessoes 8,13,19,23] [--civs cartago,roma,egito,mongois] [--saida relatorio.md]
 * O primeiro império da lista é o "seu"; o relatório mostra a evolução dele dia a dia e o ranking final.
 */
import { parseArgs } from "jsr:@std/cli@1/parse-args";
import { criarBancoDeTeste, jsonModoAntigo } from "../supabase/testes/banco.ts";
import { criarHandler } from "../supabase/functions/_shared/http.ts";
import { criarImperiosDeTreino } from "./criar_treino.ts";

const args = parseArgs(Deno.args, {
  string: ["dias", "sessoes", "civs", "saida", "jogadores", "modo"],
});
const DIAS = Number(args.dias ?? 14);
const SESSOES = (args.sessoes ?? "8,13,19,23").split(",").map(Number);
const CIVS = (args.civs ?? "cartago,roma,egito,mongois").split(",");
const SAIDA = args.saida ?? "relatorio_simulacao.md";
/** Quantos jogadores automáticos (as civilizações se repetem em ordem). */
const N_JOGADORES = Number(args.jogadores ?? CIVS.length);
/** "relogio" (padrão: economia pelo relógio, decisões 39 a 42) ou "antigo" (turnos e governar, rounds de antes). */
const MODO = args.modo ?? "relogio";

const RAIZ = new URL("../", import.meta.url);
// tutorial obrigatório desligado: os jogadores automáticos medem o equilíbrio do jogo, não o tutorial
// (recebem as recompensas dos passos que cumprirem, em ordem)
const CONFIG = {
  ...(MODO === "antigo" ? jsonModoAntigo() : JSON.parse(Deno.readTextFileSync(new URL("game_config.json", RAIZ)))),
  tutorial_obrigatorio: false,
};
const H = 3_600_000;
const T0 = new Date(Date.UTC(2027, 0, 4, 0)); // início do round (meia-noite, para as sessões caírem nas horas pedidas)

// deno-lint-ignore no-explicit-any
type Json = any;

let agora = T0;
const sql = await criarBancoDeTeste(2);
const handler = criarHandler({
  sql,
  agora: () => agora,
  autenticar: (t) => Promise.resolve(t),
});

async function chamar(
  rota: string,
  usuario: string,
  corpo?: unknown,
): Promise<Json> {
  const r = await handler(
    new Request(`http://local/jogo/${rota}`, {
      method: "POST",
      headers: { Authorization: `Bearer ${usuario}` },
      body: JSON.stringify(corpo ?? {}),
    }),
  );
  return await r.json();
}

interface Jogador {
  usuario: string;
  nome: string;
  civ: string;
  contagem: Record<string, number>;
  dias: Json[];
}

const acao = async (j: Jogador, pedido: Record<string, unknown>) => {
  const r = await chamar("acao", j.usuario, pedido);
  const chave = `${pedido.acao}${r.ok ? "" : ` recusado (${r.motivo})`}`;
  j.contagem[chave] = (j.contagem[chave] ?? 0) + 1;
  return r;
};

/** Tenta o lote; se for recusado (falta recurso, limite), tenta com a metade, até 1. */
async function emLote(
  j: Jogador,
  pedido: Record<string, unknown>,
  n: number,
): Promise<number> {
  for (let k = Math.floor(n); k >= 1; k = Math.floor(k / 2)) {
    const r = await chamar("acao", j.usuario, { ...pedido, n: k });
    if (r.ok) {
      j.contagem[String(pedido.acao)] = (j.contagem[String(pedido.acao)] ?? 0) +
        1;
      return k;
    }
    if (r.motivo === "turnos_insuficientes" && k === 1) break;
  }
  return 0;
}

const MIX: Record<string, number> = {
  infantaria: 0.4,
  arqueiros: 0.3,
  cavalaria: 0.2,
  lanceiros: 0.1,
};
const LIMIAR_ATAQUE = 1.4;

async function sessao(j: Jogador, diaDoRound: number) {
  let e = await chamar("estado", j.usuario);
  const recarregar = async () => (e = await chamar("estado", j.usuario));

  // tutorial: recebe o que já foi cumprido
  // (em ordem, como o servidor exige: para no primeiro passo ainda não cumprido)
  for (const p of e.tutorial?.passos ?? []) {
    if (p.recebido) continue;
    if (!p.cumprido) break;
    if (!(await acao(j, { acao: "tutorial", passo: p.passo })).ok) break; // ex.: sem província livre
  }
  // sem predefinição de defesa: todas as tropas defendem, sem formação (decisão 31)
  await recarregar();

  // --- militar: um ataque por sessão, só com relatório de espião e vantagem estimada ---
  const protegido = new Date(e.protegidoAte) > agora;
  const soldados = e.derivados.militar.soldados as number;
  if (!protegido && soldados > 0 && (e.estado.tropas.espioes ?? 0) > 0) {
    const { alvos } = await chamar("alvos", j.usuario);
    const candidatos = (alvos as Json[])
      .filter((a) => a.noAlcance && !a.protegido && !a.emTregua)
      .sort((a, b) => b.provincias - a.provincias)
      .slice(0, 3);
    for (const alvo of candidatos) {
      if (e.estado.turnos < e.derivados.combate.turnosAtaque + 2) break;
      let defesa = alvo.espionagem?.relatorio?.forcaDefesaEstimada as
        | number
        | undefined;
      if (defesa === undefined) {
        const r = await acao(j, { acao: "espionar", alvo: alvo.id });
        if (!r.ok || !r.relatorio.sucesso) continue;
        defesa = r.relatorio.forcaDefesaEstimada;
      }
      await recarregar();
      const tropas: Record<string, number> = {};
      for (const t of Object.keys(MIX)) {
        if ((e.estado.tropas[t] ?? 0) > 0) tropas[t] = e.estado.tropas[t];
      }
      const pedido = {
        acao: "atacar",
        alvo: alvo.id,
        tipo: "invasao",
        tropas,
        formacao: null,
      };
      const previa = await chamar("previa", j.usuario, pedido);
      if (
        !previa.ok ||
        previa.forcaAtaqueEstimada / Math.max(defesa!, 1e-9) < LIMIAR_ATAQUE
      ) continue;
      const r = await acao(j, pedido);
      if (r.ok) {
        j.contagem[r.relatorio.atacanteVenceu ? "vitórias" : "derrotas"] =
          (j.contagem[r.relatorio.atacanteVenceu ? "vitórias" : "derrotas"] ??
            0) + 1;
        break;
      }
    }
    await recarregar();
  }

  // treino até 70% do limite do exército, no mix; espiões em 40% das províncias
  // ...mas sem passar do que a renda sustenta: a manutenção nova fica em até metade da sobra de ouro
  const m = e.derivados.militar;
  const sobra = Math.max(0, e.derivados.producaoPorTurno.ouro);
  const manutMedia = Object.entries(MIX).reduce(
    (s, [t, f]) => s + f * CONFIG.tropas.tipos[t].manut_ouro,
    0,
  );
  const falta = Math.floor(
    Math.min(m.limiteExercito * 0.7 - m.soldados, (sobra * 0.5) / manutMedia),
  );
  if (falta > 0) {
    for (const [tipo, f] of Object.entries(MIX)) {
      const n = Math.floor(falta * f);
      if (n >= 1) await emLote(j, { acao: "treinar", tipo }, n);
    }
  }
  await recarregar();
  const faltaEspioes = Math.floor(
    e.estado.provincias * 0.4 - (e.estado.tropas.espioes ?? 0),
  );
  if (faltaEspioes >= 1) {
    await emLote(j, { acao: "treinar", tipo: "espioes" }, faltaEspioes);
  }
  await recarregar();
  while (e.estado.muralha < 8) {
    const r = await chamar("acao", j.usuario, {
      acao: "reforcar_muralha",
      n: 1,
    });
    if (!r.ok) break;
    j.contagem.reforcar_muralha = (j.contagem.reforcar_muralha ?? 0) + 1;
    await recarregar();
  }
  if (e.derivados.militar.exercicio.restantesHoje > 0) {
    await acao(j, { acao: "exercicio", n: 1 });
  }

  // estratagemas: fortificar quando tiver um guardado
  await recarregar();
  if (
    (e.estratagemas?.disponiveis ?? 0) > 0 &&
    !e.estratagemas.ativos.fortificadoAte
  ) {
    await acao(j, { acao: "estratagema", tipo: "fortificar" });
  }

  // --- economia (prioridade do simulador) ---
  for (let guarda = 0; guarda < 200; guarda++) {
    await recarregar();
    const est = e.estado, d = e.derivados;
    const relogio = d.economia !== null && d.economia !== undefined;
    if (!relogio && est.turnos < 1) break;
    const c = est.construcoes as Record<string, number>;
    let tipo = "mercado";
    if (d.producaoPorTurno.comida < 0 || est.recursos.comida < 400) {
      tipo = "fazenda";
    } // diferente do simulador: com pouca renda de ouro, mercado antes de tudo (senão a manutenção
    // das tropas do tutorial pode deixar o ouro negativo para sempre)
    else if (d.producaoPorTurno.ouro < 10 + 0.5 * est.provincias) {
      tipo = "mercado";
    } else if ((c.mina ?? 0) < Math.max(2, 0.12 * est.provincias)) {
      tipo = "mina";
    } else if (
      est.populacao > d.capacidadePopulacao * 0.9 &&
      (c.casa ?? 0) < 0.3 * est.provincias
    ) tipo = "casa";
    // economia pelo relógio: cada obra tem o seu custo, em qualquer recurso, e não gasta turnos
    const custo: Record<string, number> = relogio ? d.economia.obras[tipo].custo : d.custoConstruir;
    const podeConstruir = Math.min(
      d.provinciasLivres,
      ...Object.entries(custo).filter(([, v]) => v > 0).map(([r, v]) => Math.floor(est.recursos[r] / v)),
      relogio ? Infinity : est.turnos,
    );
    if (podeConstruir >= 1) {
      if (
        await emLote(j, { acao: "construir", tipo }, Math.min(podeConstruir, 5))
      ) continue;
    }
    const explorar = d.custoExplorar;
    if (
      (relogio || est.turnos >= 2) && est.recursos.ouro >= explorar.ouro &&
      est.recursos.comida >= (explorar.comida ?? 0)
    ) {
      if (await emLote(j, { acao: "explorar" }, 1)) continue;
    }
    // economia pelo relógio: a produção anda sozinha, é só esperar a próxima sessão
    if (relogio) break;
    // governa em lotes pequenos, para voltar a construir assim que o dinheiro der
    if (!(await emLote(j, { acao: "governar" }, Math.min(est.turnos, 6)))) {
      break;
    }
  }
  void diaDoRound;
}

async function foto(j: Jogador, dia: number, ranking: Json) {
  const e = await chamar("estado", j.usuario);
  const est = e.estado;
  const construcoes = Object.values(est.construcoes as Record<string, number>)
    .reduce((s, n) => s + n, 0);
  j.dias.push({
    dia,
    provincias: est.provincias,
    construcoes,
    livres: e.derivados.provinciasLivres,
    ouro: Math.floor(est.recursos.ouro),
    comida: Math.floor(est.recursos.comida),
    pedra: Math.floor(est.recursos.pedra),
    populacao: Math.floor(est.populacao),
    soldados: e.derivados.militar.soldados,
    espioes: est.tropas.espioes ?? 0,
    muralha: est.muralha,
    prestigio: Math.floor(est.prestigio),
    riqueza: Math.floor(e.derivados.riquezaPorTurno),
    posicao: ranking.dominio?.voce?.posicao ?? "-",
    elo: Math.round(e.elo),
    turnos: est.turnos,
  });
}

try {
  const [cfg] = await sql`
    insert into config_regras (versao, conteudo) values ('v0.3', ${sql.json(CONFIG)}) returning id`;
  const [round] = await sql`
    insert into rounds (nome, config_id, inicio, fim, estado)
    values ('Simulação', ${cfg.id}, ${T0}, ${new Date(
    T0.getTime() + (DIAS + 1) * 24 * H,
  )}, 'ativo')
    returning id::text`;
  await criarImperiosDeTreino(sql, round.id);

  agora = new Date(T0.getTime() + 1 * H);
  const jogadores: Jogador[] = [];
  for (let k = 0; k < N_JOGADORES; k++) {
    const civ = CIVS[k % CIVS.length];
    const [u] = await sql`insert into auth.users (email) values (${`bot${k}@teste`}) returning id`;
    const nome = k === 0 ? `Você (${civ})` : `Bot ${k} (${civ})`;
    const r = await chamar("entrar", u.id, {
      nomeExibicao: nome,
      nomeImperio: nome,
      civilizacao: civ,
    });
    if (!r.imperioId) throw new Error(`entrar: ${JSON.stringify(r)}`);
    jogadores.push({ usuario: u.id, nome, civ, contagem: {}, dias: [] });
  }

  const inicio = performance.now();
  for (let dia = 0; dia < DIAS; dia++) {
    for (const hora of SESSOES) {
      agora = new Date(T0.getTime() + (dia * 24 + hora) * H);
      for (const j of jogadores) {
        await sessao(j, dia);
      }
    }
    agora = new Date(T0.getTime() + (dia * 24 + 23.9) * H);
    // o ranking calcula todos os impérios: com muitos jogadores, só a foto do primeiro leva a posição
    const rankingDoDia = await chamar("ranking", jogadores[0].usuario);
    for (const [k, j] of jogadores.entries()) {
      await foto(j, dia + 1, k === 0 ? rankingDoDia : {});
    }
    console.log(
      `dia ${dia + 1} de ${DIAS} (${((performance.now() - inicio) / 1000).toFixed(0)} s)`,
    );
  }

  // --- relatório ---
  const voce = jogadores[0];
  const colunas: [string, string][] = [
    ["dia", "Dia"],
    ["provincias", "Prov."],
    ["construcoes", "Constr."],
    ["livres", "Livres"],
    ["ouro", "Ouro"],
    ["comida", "Comida"],
    ["pedra", "Pedra"],
    ["populacao", "Pop."],
    ["soldados", "Soldados"],
    ["espioes", "Espiões"],
    ["muralha", "Muralha"],
    ["prestigio", "Prestígio"],
    ["riqueza", "Riqueza/turno"],
    ["posicao", "Domínio"],
    ["elo", "ELO"],
  ];
  const tabela = (j: Jogador) =>
    [
      `| ${colunas.map((c) => c[1]).join(" | ")} |`,
      `|${colunas.map(() => "---:").join("|")}|`,
      ...j.dias.map((d) => `| ${colunas.map(([k]) => d[k]).join(" | ")} |`),
    ].join("\n");
  const ranking = await chamar("ranking", voce.usuario);
  const linhas = [
    `# Simulação: ${DIAS} dias, ${N_JOGADORES} jogadores automáticos (${
      MODO === "antigo" ? "regras antigas" : "economia pelo relógio"
    })`,
    "",
    `Sessões por dia às ${SESSOES.map((h) => `${h}h`).join(", ")}. Estratégia "equilibrado" do simulador, jogando`,
    "pelas rotas do servidor real (Postgres local). Alvos: os impérios de treino e os outros jogadores.",
    "",
    `## ${voce.nome}: fim de cada dia`,
    "",
    tabela(voce),
    "",
    "## Ranking final (Domínio)",
    "",
    "| Pos. | Império | Domínio |",
    "|---:|---|---:|",
    ...(ranking.dominio.lista as Json[]).slice(0, 12).map((l) =>
      `| ${l.posicao} | ${l.nome} | ${Math.round(l.valor)} |`
    ),
    "",
    "## Os outros jogadores no último dia",
    "",
    "| Jogador | Prov. | Constr. | Soldados | Prestígio | Riqueza/turno |",
    "|---|---:|---:|---:|---:|---:|",
    ...jogadores.slice(0, 20).map((j) => {
      const d = j.dias.at(-1);
      return `| ${j.nome} | ${d.provincias} | ${d.construcoes} | ${d.soldados} | ${d.prestigio} | ${d.riqueza} |`;
    }),
    "",
    "## Ações aceitas e recusadas (todos os dias)",
    "",
    ...jogadores.slice(0, 20).map((j) =>
      `- **${j.nome}**: ${
        Object.entries(j.contagem).sort((a, b) => b[1] - a[1]).map(([k, n]) => `${k} ${n}`).join(", ")
      }`
    ),
    "",
  ];
  Deno.writeTextFileSync(SAIDA, linhas.join("\n"));
  console.log(`relatório em ${SAIDA}`);
} finally {
  await sql.end();
}
