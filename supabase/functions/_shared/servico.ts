/**
 * Casos de uso do jogo no servidor: ver o estado, prever e executar ações, entrar no round.
 *
 * Cada função recebe a conexão e o id do jogador já autenticado. As regras vêm do
 * pacote `pacotes/regras` com o config do round; aqui só há leitura, trava e gravação.
 */
import {
  acumularTurnos,
  aplicarDesgaste,
  avancarEconomia,
  bonusMuralha,
  capacidadePopulacao,
  climaDoDia,
  type Config,
  contaDoTurno,
  type Contexto,
  criarImperio,
  custoConstruir as custoConstruirProxima,
  custoDoPedido,
  custoExercicio,
  custoExplorar,
  custoExplorarNovo,
  custoMuralha,
  custoObra,
  custoTregua,
  custoTreino,
  descontoTropas,
  diaDoRound,
  diaLimiteEntrada,
  duracaoSabotagem,
  eficiencia,
  type EstadoImperio,
  executarLote,
  exerciciosRestantes,
  formacaoDaCivilizacao,
  formacoesDisponiveis,
  limiteEspioes,
  limiteExercito,
  manutencao,
  msAteProximoTurno,
  msPorTurnoEconomia,
  muralhaMaxima,
  type Pedido,
  pesoManutencao,
  pib,
  producaoDetalhada,
  provinciasLivres,
  provinciasParaExplorar,
  type Recursos,
  type Resultado,
  saldoPorTurno,
  soldados,
  type Sql,
  taxaDe,
  tetoArmazem,
  trabalho,
  treinoPorLote,
  tropasDaCivilizacao,
  turnosAtaque,
} from "./deps.ts";
import { ErroServico, pedidoInvalido, roundEncerrado, semImperio, semRoundAtivo } from "./erros.ts";
import { lerPedidoAcao, lerPedidoEntrar } from "./pedidos.ts";
import {
  aplicarMarchas,
  configPorId,
  gravarQuantidades,
  type Imperio,
  imperioDoJogador,
  listaPredefinicoes,
  type Marcha,
  medianaProvincias,
  registrarAcao,
  roundAtivo,
  salvarEstado,
} from "./repositorio.ts";
import { estadoEstratagemas } from "./servico_estratagemas.ts";
import { estadoTutorial } from "./servico_tutorial.ts";
import { aliancaDe } from "./servico_aliancas.ts";

const MS_POR_HORA = 3_600_000;

/** Duração do round em dias (inteiros). */
function diasDoRound(round: { inicio: Date; fim: Date }): number {
  return Math.round((round.fim.getTime() - round.inicio.getTime()) / (24 * MS_POR_HORA));
}

/**
 * Soma os turnos (ou a energia) que o relógio rendeu, aplica o desgaste e devolve o contexto do round para as regras.
 * Com a economia pelo relógio (decisão 39), aplica também, um a um, os turnos de produção desde a última conta, com o
 * clima de cada dia e as marchas chegando na hora delas. Não grava nada: a gravação vai junto com a próxima ação.
 */
export async function prepararImperio(sql: Sql, config: Config, imp: Imperio, agora: Date) {
  const relogio = acumularTurnos(config, imp.relogio, agora.getTime());
  const ctx = contextoNoInstante(config, imp, agora.getTime(), await medianaProvincias(sql, imp.roundId, agora));
  if (!config.economiaRelogio) {
    // Desgaste dos dias que acabaram desde o último acesso (só é gravado junto de uma ação).
    // As tropas que voltaram de um ataque chegam com o saque; as outras seguem em marcha (fora de casa).
    const marchas = aplicarMarchas(imp.estado, imp.marchas, agora);
    const estado = aplicarDesgaste(config, { ...marchas.estado, turnos: relogio.turnos }, ctx.diaDoRound);
    return { relogio, estado, ctx, entregues: marchas.entregues, aCaminho: marchas.aCaminho };
  }
  const { estado, entregues, aCaminho } = economiaAte(config, imp, agora.getTime(), ctx.medianaProvincias);
  return { relogio, estado: { ...estado, turnos: relogio.turnos }, ctx, entregues, aCaminho };
}

/** O contexto do round para as regras num instante (clima do dia, sabotagem e celeiros daquele momento). */
export function contextoNoInstante(config: Config, imp: Imperio, t: number, mediana: number): Contexto {
  const dia = diaDoRound((t - imp.roundInicio.getTime()) / MS_POR_HORA);
  return {
    horasDesdeEntrada: (t - imp.entradaEm.getTime()) / MS_POR_HORA,
    medianaProvincias: mediana,
    diaDoRound: dia,
    sabotado: imp.sabotadaAte !== null && t < imp.sabotadaAte.getTime(),
    celeirosCheios: imp.ativos.celeirosAte !== null && t < imp.ativos.celeirosAte,
    // o clima do dia é o mesmo para todos: conta com a semente do round (o id) e o dia
    clima: climaDoDia(config, Number(imp.roundId), dia),
  };
}

/**
 * Economia pelo relógio até `agora` (ms): os turnos de produção desde `economiaEm` (ou a entrada no round), o
 * desgaste das viradas de dia e as marchas que chegaram, cada coisa na sua hora. Serve também ao ranking e aos alvos.
 */
export function economiaAte(config: Config, imp: Imperio, agora: number, mediana: number) {
  const todas = aplicarMarchas(imp.estado, imp.marchas, new Date(-8.64e15)); // todas a caminho no começo
  const eventos = imp.marchas.filter((m) => m.voltaEm.getTime() <= agora).map((m) => ({
    em: m.voltaEm.getTime(),
    aplicar: (e: EstadoImperio): EstadoImperio => {
      const r = { ...e, recursos: { ...e.recursos }, tropas: { ...e.tropas }, tropasFora: { ...e.tropasFora } };
      for (const rec of Object.keys(r.recursos) as (keyof typeof r.recursos)[]) r.recursos[rec] += m.saque[rec] ?? 0;
      for (const [tipo, n] of Object.entries(m.tropas)) {
        r.tropas[tipo] = (r.tropas[tipo] ?? 0) + n;
        r.tropasFora[tipo] = Math.max(0, (r.tropasFora[tipo] ?? 0) - n);
      }
      return r;
    },
  }));
  const de = imp.estado.economiaEm ?? imp.entradaEm.getTime();
  const avancado = avancarEconomia(
    config,
    todas.estado,
    de,
    agora,
    (t) => contextoNoInstante(config, imp, t, mediana),
    eventos,
  );
  const dia = diaDoRound((agora - imp.roundInicio.getTime()) / MS_POR_HORA);
  const final = aplicarMarchas(imp.estado, imp.marchas, new Date(agora));
  return {
    estado: { ...aplicarDesgaste(config, avancado.estado, dia), tropasFora: final.estado.tropasFora },
    entregues: final.entregues,
    aCaminho: final.aCaminho,
  };
}

/**
 * Economia pelo relógio, para a aba Império: o saldo por turno, o teto do armazém, os trabalhadores, o custo,
 * a produção e o gasto de cada obra, e os avisos com prazo ("sua comida acaba em 7 h", "armazém de ouro cheio em 3 h").
 */
function resumoEconomia(config: Config, estado: EstadoImperio, ctx: Contexto, agora: number) {
  const conta = contaDoTurno(config, estado, ctx);
  const teto = tetoArmazem(config, estado, conta.bruta);
  const msTurno = msPorTurnoEconomia(config);
  const k = pesoManutencao(config, estado);
  const ec = config.economiaRelogio!;
  const avisos: { recurso: string; tipo: "acaba" | "cheio"; msAte: number }[] = [];
  for (const rec of Object.keys(conta.saldo) as (keyof typeof conta.saldo)[]) {
    const v = conta.saldo[rec];
    const tem = estado.recursos[rec];
    if (v < 0) avisos.push({ recurso: rec, tipo: "acaba", msAte: Math.floor(Math.max(0, tem) / -v) * msTurno });
    else if (v > 0) {
      // já cheio: msAte 0 (o app só avisa quando o armazém encheu, decisão do dono)
      const ms = tem >= teto[rec] ? 0 : Math.ceil((teto[rec] - tem) / v) * msTurno;
      avisos.push({ recurso: rec, tipo: "cheio", msAte: ms });
    }
  }
  const t = trabalho(config, estado);
  const obras = Object.keys(config.construcoes.tipos);
  return {
    saldoPorTurno: conta.saldo,
    teto,
    msPorTurno: msTurno,
    msAteProximoTurno: estado.economiaEm === undefined ? msTurno : estado.economiaEm + msTurno - agora,
    trabalho: { ...t, vagasSemGente: Math.max(0, Math.ceil(t.vagas - t.trabalhadores)) },
    pesoManutencao: k,
    obras: Object.fromEntries(obras.map((tipo) => [tipo, {
      custo: custoObra(config, estado, tipo),
      /** O que mais uma devolveria ao ser demolida (com as que existem hoje). */
      devolve: Object.fromEntries(
        Object.entries(
          custoObra(config, {
            ...estado,
            construcoes: { ...estado.construcoes, [tipo]: Math.max(0, (estado.construcoes[tipo] ?? 0) - 1) },
          }, tipo),
        )
          .map(([r, v]) => [r, Math.floor(v * ec.demolirDevolve)]),
      ),
      producao: config.construcoes.tipos[tipo].producao,
      gasto: Object.fromEntries(Object.entries(ec.manutencao[tipo] ?? {}).map(([r, v]) => [r, (v ?? 0) * k])),
    }])),
    demolirDevolve: ec.demolirDevolve,
    avisos: avisos.sort((a, b) => a.msAte - b.msAte),
  };
}

/**
 * O que a próxima virada de dia vai tirar do império, para o aviso de desgaste:
 * as próprias regras aplicadas ao dia seguinte, comparadas com o estado de agora.
 */
function proximoDesgaste(config: Config, estado: EstadoImperio, dia: number, inicioRound: Date, agora: Date) {
  const depois = aplicarDesgaste(config, estado, dia + 1);
  return {
    msAteVirada: inicioRound.getTime() + (dia + 1) * 24 * MS_POR_HORA - agora.getTime(),
    prestigio: depois.prestigio - estado.prestigio,
    muralha: depois.muralha - estado.muralha,
    moral: depois.moral - estado.moral,
  };
}

function descreverFormacao(config: Config, nome: string) {
  const f = config.formacoes[nome];
  return {
    id: nome,
    civilizacao: f.civilizacao,
    custoOuroPorSoldado: f.custoOuroPorSoldado,
    efeitos: f.efeitos,
    requisitos: f.requisitos,
    // para que lado a formação serve (os textos da escolha da civilização: "Só na defesa")
    ataque: f.civilizacao === null || formacaoDaCivilizacao(config, f.civilizacao, "ataque") === nome,
    defesa: f.civilizacao === null || formacaoDaCivilizacao(config, f.civilizacao, "defesa") === nome,
  };
}

function arredondarParaBaixo(r: Record<string, number>): Record<string, number> {
  return Object.fromEntries(Object.entries(r).map(([k, v]) => [k, Math.floor(v)]));
}

/**
 * Round ativo, civilizações disponíveis e se o jogador pode entrar.
 * Serve a tela de entrada do app, antes de o jogador ter império.
 */
export async function infoRound(sql: Sql, jogadorId: string, agora: Date) {
  const round = await roundAtivo(sql);
  if (!round) throw semRoundAtivo();
  const config = await configPorId(sql, round.config_id);
  const [jogador] = await sql`select nome_exibicao from jogadores where id = ${jogadorId}`;
  const [imp] = await sql`select id from imperios where round_id = ${round.id} and jogador_id = ${jogadorId}`;
  const dias = Math.floor((agora.getTime() - round.inicio.getTime()) / (24 * MS_POR_HORA));
  return {
    round: { id: round.id, nome: round.nome, inicio: round.inicio.toISOString(), fim: round.fim.toISOString() },
    jogador: jogador ? { nomeExibicao: jogador.nome_exibicao as string } : null,
    temImperio: Boolean(imp),
    podeEntrar: !imp && agora < round.fim && dias <= diaLimiteEntrada(config, diasDoRound(round)),
    civilizacoes: Object.entries(config.civilizacoes).map(([id, c]) => ({
      id,
      nome: c.nome,
      bonus: c.bonus,
      penalidade: c.penalidade,
      // turnos que um ataque gasta com esta civilização (Mongóis mais barato; montanha à parte)
      custoAtaque: turnosAtaque(config, id),
      formacoes: Object.keys(config.formacoes)
        .filter((n) => config.formacoes[n].civilizacao === id)
        .map((n) => descreverFormacao(config, n)),
    })),
    // valores normais, para a tela comparar (ex.: "muralha até o nível 25 (normal: 20)")
    padroes: { muralhaNivelMaximo: config.muralha.nivelMaximo, turnosAtaque: config.acoesTurnos.atacar },
  };
}

/** Marchas de volta ainda a caminho, com o alvo e o tipo do ataque, da que chega antes à que chega depois. */
async function marchasACaminho(sql: Sql, marchas: Marcha[]) {
  if (marchas.length === 0) return [];
  const batalhas = await sql`
    select b.id::text as id, b.tipo, d.id::text as alvo_id, d.nome as alvo_nome
    from batalhas b join imperios d on d.id = b.defensor_id
    where b.id in ${sql(marchas.map((m) => m.batalhaId))}`;
  const porId = new Map(batalhas.map((b) => [b.id as string, b]));
  return marchas.map((m) => {
    const b = porId.get(m.batalhaId);
    return {
      id: m.id,
      batalhaId: m.batalhaId,
      tipo: b?.tipo ?? null,
      alvo: b ? { id: b.alvo_id, nome: b.alvo_nome } : null,
      voltaEm: m.voltaEm.toISOString(),
      tropas: m.tropas,
      saque: m.saque,
    };
  });
}

/** Estado do império para a tela, com os números derivados já calculados pelo servidor. */
export async function obterEstado(sql: Sql, jogadorId: string, agora: Date) {
  const imp = await imperioDoJogador(sql, jogadorId, false);
  if (!imp) throw semImperio();
  const config = await configPorId(sql, imp.configId);
  const { relogio, estado, ctx, aCaminho } = await prepararImperio(sql, config, imp, agora);
  const custoConstruir = custoConstruirProxima(config, estado);
  return {
    imperio: {
      id: imp.id,
      nome: imp.nome,
      civilizacao: estado.civilizacao,
      civilizacaoNome: config.civilizacoes[estado.civilizacao]?.nome ?? estado.civilizacao,
      terreno: estado.terreno,
    },
    round: {
      id: imp.roundId,
      nome: imp.roundNome,
      inicio: imp.roundInicio.toISOString(),
      fim: imp.roundFim.toISOString(),
    },
    protegidoAte: imp.protegidoAte.toISOString(),
    treguaAte: imp.treguaAte && imp.treguaAte > agora ? imp.treguaAte.toISOString() : null,
    sabotadaAte: imp.sabotadaAte && imp.sabotadaAte > agora ? imp.sabotadaAte.toISOString() : null,
    formacaoDefesa: imp.formacaoDefesa,
    elo: imp.elo,
    tutorial: await estadoTutorial(sql, config, imp.id),
    estratagemas: await estadoEstratagemas(sql, config, imp, agora),
    marchas: await marchasACaminho(sql, aCaminho),
    predefinicoes: listaPredefinicoes(config, imp),
    defesaAtiva: imp.defesaAtiva,
    // a formação própria da civilização para cada papel (null se ela não tem ou não serve para o papel)
    formacaoCivilizacao: {
      ataque: formacaoDaCivilizacao(config, imp.estado.civilizacao, "ataque"),
      defesa: formacaoDaCivilizacao(config, imp.estado.civilizacao, "defesa"),
    },
    // a montagem da civilização (decisão 34): as tropas em casa que entram no cartão dela, para atacar e defender
    tropasCivilizacao: {
      ataque: tropasDaCivilizacao(config, imp.estado.civilizacao, "ataque", estado.tropas),
      defesa: tropasDaCivilizacao(config, imp.estado.civilizacao, "defesa", estado.tropas),
    },
    formacoesGerais: config.combate.formacoesGerais,
    // decisão 35: a aliança do império (id, nome, sigla e cargo), ou null
    alianca: await aliancaDe(sql, imp.id),
    estado,
    derivados: {
      provinciasLivres: provinciasLivres(estado),
      capacidadePopulacao: capacidadePopulacao(config, estado),
      producaoPorTurno: saldoPorTurno(config, estado, ctx),
      /** A conta da produção de um turno, linha por linha (a soma de cada recurso é producaoPorTurno). */
      producaoDetalhada: config.economiaRelogio
        ? { fator: eficiencia(config, estado.provincias), linhas: contaDoTurno(config, estado, ctx).linhas }
        : producaoDetalhada(config, estado, ctx),
      /** Economia pelo relógio (decisão 39): saldo, armazém, trabalhadores, obras e avisos; null nos rounds antigos. */
      economia: config.economiaRelogio ? resumoEconomia(config, estado, ctx, agora.getTime()) : null,
      /** Energia (decisão 40): o contador `turnos` do império é a energia; null nos rounds antigos. */
      energia: config.energia
        ? {
          maximo: config.energia.maximo,
          porHora: config.energia.porHora,
          acoes: config.energia.acoes,
          treinoPorTurno: config.energia.treinoPorTurno,
          treinoCrescimento: config.energia.treinoCrescimento,
        }
        : null,
      /** Decisão 42: até quando o império parece fraco para os espiões, ou null. */
      fracoAte: imp.fracoAte && imp.fracoAte > agora ? imp.fracoAte.toISOString() : null,
      turnosPorHora: config.turnos.porHora,
      // só o clima de hoje (o de amanhã é surpresa) e os efeitos de cada clima, para o app montar os textos
      clima: {
        dia: ctx.diaDoRound,
        hoje: ctx.clima,
        efeitos: config.climaDoDia,
      },
      imposto: {
        taxa: taxaDe(config, estado),
        padrao: config.populacao.taxaPadrao,
        minima: config.populacao.taxaMinima,
        maxima: config.populacao.taxaMaxima,
        passo: config.populacao.taxaPasso,
        ajustavel: config.populacao.taxaAjustavel,
        efeito: config.populacao.efeitoTaxa,
        fator: config.populacao.impostoFator,
      },
      custoConstruir,
      custoExplorar: config.economiaRelogio
        ? { ...custoExplorarNovo(config, estado), turnos: config.explorar.turnos }
        : { ouro: custoExplorar(config, provinciasParaExplorar(config, estado)), turnos: config.explorar.turnos },
      tiposConstrucao: Object.keys(config.construcoes.tipos),
      turnosMaximo: config.turnos.maximoAcumulado,
      moralMaximo: config.moral.maximo,
      // PIB (decisão 48): na economia pelo relógio, o saldo líquido de um turno em valor de ouro
      riquezaPorTurno: pib(config, estado),
      msAteProximoTurno: msAteProximoTurno(config, relogio, agora.getTime()),
      desgaste: proximoDesgaste(config, estado, ctx.diaDoRound, imp.roundInicio, agora),
      militar: {
        soldados: soldados(estado),
        limiteExercito: Math.floor(limiteExercito(config, estado)),
        // decisão 50: o limite próprio dos espiões (null no modo antigo, sem limite)
        limiteEspioes: Number.isFinite(limiteEspioes(config, estado))
          ? Math.floor(limiteEspioes(config, estado))
          : null,
        tiposTropa: Object.keys(config.tropas),
        custoTreino: Object.fromEntries(Object.keys(config.tropas).map((t) => [t, custoTreino(config, estado, t)])),
        /** Cada lote de turnos de treino forma até `porLote` unidades e gasta `turnos`. */
        treino: { porLote: Math.floor(treinoPorLote(config, estado)), turnos: config.acoesTurnos.treinar },
        /** Desconto atual do quartel no ouro das tropas e o que ele seria com mais um quartel. */
        descontoTropas: { atual: descontoTropas(config, estado), comMaisUm: descontoTropas(config, estado, 1) },
        desercaoPorTurno: config.treino.desercaoSemOuroFracaoPorTurno,
        muralha: {
          maximo: muralhaMaxima(config, estado.civilizacao),
          custoProximo: { pedra: custoMuralha(config, estado.muralha), turnos: config.acoesTurnos.reforcar_muralha },
          bonus: bonusMuralha(config, estado.muralha),
          bonusProximo: bonusMuralha(config, estado.muralha + 1),
          manutencaoPedra: manutencao(config, estado).muralha.pedra,
          /** Pedra por turno que mais um nível custaria de manutenção. */
          manutencaoPorNivel: estado.provincias * config.muralha.manutencaoPedraPorNivelPorProvincia,
          derrotaPerdeNiveis: config.muralha.derrotaPerdeNiveis,
        },
        exercicio: {
          custo: { ouro: custoExercicio(config, estado), turnos: config.acoesTurnos.exercicio },
          moral: config.exercicio.moral,
          restantesHoje: exerciciosRestantes(config, estado, ctx.diaDoRound),
        },
      },
      combate: {
        turnosAtaque: turnosAtaque(config, estado.civilizacao),
        turnosEspionar: config.acoesTurnos.espionar,
        sabotagem: {
          turnos: config.acoesTurnos.sabotar,
          corteProducao: config.espionagem.sabotagem.corteProducao,
          duracaoHoras: duracaoSabotagem(config, estado),
        },
        comidaMarchaPorSoldado: config.combate.comidaMarchaPorSoldado,
        /** Formações que a civilização pode usar, com os efeitos do config para exibir. */
        formacoes: {
          ataque: formacoesDisponiveis(config, estado.civilizacao, "ataque").map((n) => descreverFormacao(config, n)),
          defesa: formacoesDisponiveis(config, estado.civilizacao, "defesa").map((n) => descreverFormacao(config, n)),
        },
        tregua: { custo: custoTregua(config, estado), duracaoHoras: config.tregua.duracaoHoras },
      },
    },
    /** Valores inteiros para exibir (recursos e população arredondados para baixo). */
    exibir: { recursos: arredondarParaBaixo(estado.recursos), populacao: Math.floor(estado.populacao) },
  };
}

export type RespostaAcao =
  & { confirmada: boolean; pedido: Pedido | null }
  & (Resultado | { ok: false; motivo: "pedido_invalido"; mensagem: string; maximoPossivel: 0 })
  // recusa por falta de turnos ou de recursos: quanto o pedido inteiro custaria (checklist do reteste)
  & { custoPedido?: { turnos: number; recursos: Recursos } | null };

/**
 * Prévia (`confirmar = false`) ou execução (`confirmar = true`) de uma ação em lote.
 *
 * A execução roda numa transação com a linha do império travada (FOR UPDATE): duas
 * ações simultâneas do mesmo império rodam uma depois da outra, cada uma vendo o
 * estado deixado pela anterior. Toda ação confirmada fica em `acoes`, aceita ou não.
 */
export async function acaoEmLote(
  sql: Sql,
  jogadorId: string,
  corpo: unknown,
  agora: Date,
  confirmar: boolean,
): Promise<RespostaAcao> {
  const executar = async (tx: Sql): Promise<RespostaAcao> => {
    const imp = await imperioDoJogador(tx, jogadorId, confirmar);
    if (!imp) throw semImperio();
    if (agora >= imp.roundFim) throw roundEncerrado();
    const config = await configPorId(tx, imp.configId);
    const { relogio, estado, ctx, entregues } = await prepararImperio(tx, config, imp, agora);

    let pedido: Pedido | null = null;
    let resultado: RespostaAcao;
    try {
      pedido = lerPedidoAcao(corpo);
      resultado = { confirmada: confirmar, pedido, ...executarLote(config, estado, ctx, pedido) };
      if (
        !resultado.ok && (resultado.motivo === "turnos_insuficientes" || resultado.motivo.endsWith("_insuficiente"))
      ) {
        resultado.custoPedido = custoDoPedido(config, estado, ctx, pedido);
      }
    } catch (e) {
      if (!(e instanceof ErroServico) || e.codigo !== "pedido_invalido") throw e;
      resultado = {
        confirmada: confirmar,
        pedido: null,
        ok: false,
        motivo: "pedido_invalido",
        mensagem: e.message,
        maximoPossivel: 0,
      };
    }
    if (!confirmar) return resultado;

    const antes = { estado, relogio };
    if (resultado.ok) await salvarEstado(tx, imp.id, resultado.estado, relogio.calculadosEm, entregues);
    await registrarAcao(tx, {
      roundId: imp.roundId,
      imperioId: imp.id,
      jogadorId,
      configId: imp.configId,
      tipo: pedido?.acao ?? "invalida",
      pedido: corpo ?? null,
      aceita: resultado.ok,
      resultado: resultado.ok
        ? { custo: resultado.custo, producao: resultado.producao, turnosGastos: resultado.turnosGastos }
        : { motivo: resultado.motivo, mensagem: resultado.mensagem, maximoPossivel: resultado.maximoPossivel },
      turnosGastos: resultado.ok ? resultado.turnosGastos : 0,
      estadoAntes: antes,
      em: agora,
      estadoDepois: resultado.ok
        ? { estado: resultado.estado, relogio: { ...relogio, turnos: resultado.estado.turnos } }
        : null,
    });
    return resultado;
  };

  if (!confirmar) return await executar(sql);
  return await sql.begin((tx) => executar(tx as unknown as Sql)) as RespostaAcao;
}

/**
 * Entra no round ativo: cria o perfil do jogador (na primeira vez) e o império,
 * com o estado inicial do config do round e terreno sorteado pelo servidor.
 */
export async function entrarNoRound(
  sql: Sql,
  jogadorId: string,
  corpo: unknown,
  agora: Date,
  sortear: (n: number) => number = (n) => Math.floor(Math.random() * n),
) {
  const pedido = lerPedidoEntrar(corpo);
  return await sql.begin(async (txRaw) => {
    const tx = txRaw as unknown as Sql;
    const round = await roundAtivo(tx);
    if (!round) throw semRoundAtivo();
    if (agora >= round.fim) throw roundEncerrado();
    const config = await configPorId(tx, round.config_id);

    const [jogador] = await tx`select id from jogadores where id = ${jogadorId}`;
    if (!jogador) {
      if (!pedido.nomeExibicao) throw pedidoInvalido('na primeira entrada, informe "nomeExibicao"');
      await comNomeUnico(() =>
        tx`insert into jogadores (id, nome_exibicao) values (${jogadorId}, ${pedido.nomeExibicao})`
      );
    }
    const [existente] = await tx`select id from imperios where round_id = ${round.id} and jogador_id = ${jogadorId}`;
    if (existente) throw new ErroServico("ja_tem_imperio", 409, "você já tem um império neste round");

    const terreno = config.terrenos[sortear(config.terrenos.length)];
    const novo = criarImperio(config, {
      civilizacao: pedido.civilizacao,
      terreno,
      horasDesdeInicioRound: (agora.getTime() - round.inicio.getTime()) / MS_POR_HORA,
      diasDoRound: diasDoRound(round),
    });
    if (!novo.ok) throw new ErroServico(novo.motivo, novo.motivo === "entrada_encerrada" ? 409 : 400, novo.mensagem);
    const e = novo.estado;

    const [imp] = await comNomeUnico(() =>
      tx`
      insert into imperios (round_id, jogador_id, nome, civilizacao, terreno, provincias, provincias_max,
                            ouro, comida, pedra, ferro, populacao, moral, prestigio, elo, turnos,
                            turnos_calculados_em, entrada_em, protegido_ate, bonus_tardio, desgaste_dia)
      values (${round.id}, ${jogadorId}, ${pedido.nomeImperio}, ${e.civilizacao}, ${e.terreno}, ${e.provincias},
              ${e.provinciasMax}, ${e.recursos.ouro}, ${e.recursos.comida}, ${e.recursos.pedra}, ${e.recursos.ferro},
              ${e.populacao}, ${e.moral}, ${e.prestigio}, ${novo.elo}, ${e.turnos}, ${agora}, ${agora},
              ${new Date(agora.getTime() + novo.protecaoHoras * MS_POR_HORA)}, ${e.bonusTardio}, ${e.desgasteDia})
      returning id::text`
    );
    // economia pelo relógio: a produção começa a contar na entrada
    if (config.economiaRelogio) await tx`update imperios set economia_em = ${agora} where id = ${imp.id}`;
    await gravarQuantidades(tx, "imperio_construcoes", imp.id, e.construcoes);
    await gravarQuantidades(tx, "imperio_tropas", imp.id, e.tropas);
    await registrarAcao(tx, {
      roundId: round.id,
      imperioId: imp.id,
      jogadorId,
      configId: round.config_id,
      tipo: "entrar",
      pedido: corpo,
      aceita: true,
      resultado: { diasPassados: novo.diasPassados },
      turnosGastos: 0,
      estadoAntes: {},
      em: agora,
      estadoDepois: { estado: e, relogio: { turnos: e.turnos, calculadosEm: agora.getTime() } },
    });
    return { imperioId: imp.id, terreno };
  });
}

/** Converte violação de nome único em erro claro para o app. */
async function comNomeUnico<T>(f: () => Promise<T>): Promise<T> {
  try {
    return await f();
  } catch (e) {
    const err = e as { code?: string; constraint_name?: string };
    if (err.code === "23505" && /nome/.test(err.constraint_name ?? "")) {
      throw new ErroServico("nome_em_uso", 409, "esse nome já está em uso");
    }
    throw e;
  }
}
