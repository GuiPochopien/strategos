/**
 * Ações em lote: governar N, construir N, explorar N, reforçar a muralha N níveis,
 * exercício militar N vezes e treinar N unidades de um tipo de tropa. Também a taxa de
 * imposto (n = pontos percentuais), que não gasta turnos.
 *
 * A mesma função serve para a prévia (o app mostra o custo antes de confirmar) e
 * para a execução no servidor: ela é pura, recebe o estado e devolve o estado novo.
 *
 * O lote é tudo ou nada. Se um passo não puder ser feito (falta ouro, pedra,
 * turnos ou província livre), nada é aplicado e o resultado diz quantos passos
 * caberiam (`maximoPossivel`), para o app oferecer esse número.
 *
 * Cada passo paga o custo e depois gasta os turnos da ação, e cada turno gasto
 * rende produção (ver economia.ts). Por isso o custo de explorar sobe dentro do
 * próprio lote e os recursos disponíveis mudam de um passo para o outro.
 */
import { arredondar, type Config, fatorCiv, RECURSOS, type Recursos, TIPO_ESPIAO } from "./config.ts";
import {
  custoExplorar,
  gastarContador,
  producaoTurno,
  provinciasLivres,
  provinciasParaExplorar,
  zeroRecursos,
} from "./economia.ts";
import { clonar, type Contexto, type EstadoImperio } from "./estado.ts";
import { contaDoTurno, custoExplorarNovo, economia } from "./economia_relogio.ts";

export type Pedido =
  | { acao: "governar"; n: number }
  | { acao: "construir"; tipo: string; n: number }
  | { acao: "explorar"; n: number }
  | { acao: "reforcar_muralha"; n: number }
  | { acao: "exercicio"; n: number }
  | { acao: "treinar"; tipo: string; n: number }
  /** Vários tipos de tropa de uma vez (`n` é o total de unidades). */
  | { acao: "treinar"; tropas: Record<string, number>; n: number }
  | { acao: "imposto"; n: number }
  /** Economia pelo relógio: demolir N obras do tipo (devolve parte do custo) e dispensar N tropas do tipo. */
  | { acao: "demolir"; tipo: string; n: number }
  | { acao: "dispensar"; tipo: string; n: number };

const ACOES = [
  "governar",
  "construir",
  "explorar",
  "reforcar_muralha",
  "exercicio",
  "treinar",
  "imposto",
  "demolir",
  "dispensar",
];

export type MotivoRecusa =
  | "pedido_invalido"
  | "turnos_insuficientes"
  | "ouro_insuficiente"
  | "comida_insuficiente"
  | "sem_construcao"
  | "sem_tropas"
  | "pedra_insuficiente"
  | "ferro_insuficiente"
  | "sem_provincia_livre"
  | "muralha_no_maximo"
  | "limite_diario"
  | "limite_exercito"
  | "limite_espioes"
  | "taxa_invalida";

export interface ResultadoOk {
  ok: true;
  estado: EstadoImperio;
  /** Total pago pelas ações (sem contar a produção dos turnos gastos). */
  custo: Recursos;
  /** Variação líquida dos recursos causada pelos turnos gastos. */
  producao: Recursos;
  turnosGastos: number;
  /** Ouro por turno gasto depois da ação (negativo: o exército custa mais que a renda e vai desertar). */
  ouroPorTurnoDepois: number;
  /** Saldo de cada recurso por turno depois da ação (no modo novo, o turno de relógio). */
  saldoPorTurnoDepois: Recursos;
}

export interface ResultadoRecusado {
  ok: false;
  motivo: MotivoRecusa;
  mensagem: string;
  /** Quantos passos do lote caberiam (0 se nem o primeiro). */
  maximoPossivel: number;
}

export type Resultado = ResultadoOk | ResultadoRecusado;

/** Soldados do exército (todas as tropas menos os espiões). */
/** Soldados do império (sem espiões), os em marcha incluídos: o limite do exército conta todos. */
export function soldados(estado: EstadoImperio): number {
  let total = 0;
  for (const [tipo, q] of [...Object.entries(estado.tropas), ...Object.entries(estado.tropasFora ?? {})]) {
    if (tipo !== TIPO_ESPIAO) total += q;
  }
  return total;
}

/** Nível máximo da muralha para a civilização (Bizâncio tem um valor próprio). */
export function muralhaMaxima(config: Config, civilizacao: string): number {
  return config.civilizacoes[civilizacao]?.valores["muralha_nivel_maximo"] ?? config.muralha.nivelMaximo;
}

/** Exercícios já feitos no dia do round dado. */
function exerciciosNoDia(e: EstadoImperio, dia: number): number {
  return e.exercicios?.dia === dia ? e.exercicios.quantidade : 0;
}

/** Exercícios que ainda cabem no dia do round dado. */
export function exerciciosRestantes(config: Config, e: EstadoImperio, dia: number): number {
  return Math.max(0, config.exercicio.porDia - exerciciosNoDia(e, dia));
}

/** Pedra para subir a muralha do nível atual para o próximo. */
export function custoMuralha(config: Config, nivelAtual: number): number {
  // Preço por nível vezes o nível novo (decisão do dono, como no simulador).
  return config.muralha.custoPedraPorNivel * (nivelAtual + 1);
}

/** Ouro de um exercício militar (por soldado do exército, sem espiões). */
export function custoExercicio(config: Config, e: EstadoImperio): number {
  return arredondar(config, config.exercicio.ouroPorSoldado * soldados(e));
}

/** Máximo de soldados (sem espiões) para a população atual. */
export function limiteExercito(config: Config, e: EstadoImperio): number {
  const ec = config.economiaRelogio;
  // economia pelo relógio: uma fração da população mais as vagas dos quartéis
  if (ec) {
    return e.populacao * ec.exercito.fracaoPopulacao + ec.exercito.vagasPorQuartel * (e.construcoes["quartel"] ?? 0);
  }
  return e.populacao * config.treino.limiteExercitoFracaoPopulacao;
}

/** Decisão 50: máximo de espiões para a população atual (sem limite no modo antigo). */
export function limiteEspioes(config: Config, e: EstadoImperio): number {
  const ec = config.economiaRelogio;
  return ec ? e.populacao * ec.espioes.fracaoPopulacao : Infinity;
}

function recusaLimiteEspioes(limite: number): string {
  return `você pode ter até ${Math.floor(limite)} espiões (fração da população)`;
}

/** Custo de um passo da ação no estado atual (ações feitas passo a passo). */
function custoPasso(
  config: Config,
  e: EstadoImperio,
  pedido: Exclude<Pedido, { acao: "treinar" } | { acao: "imposto" } | { acao: "demolir" } | { acao: "dispensar" }>,
): { custo: Recursos; turnos: number } {
  const custo = zeroRecursos();
  switch (pedido.acao) {
    case "governar":
      return { custo, turnos: config.acoesTurnos.governar };
    case "construir":
      return { custo: custoObra(config, e, pedido.tipo), turnos: config.construcoes.custo.turnos };
    case "explorar":
      // economia pelo relógio: com o bloco energia, explorar gasta `energia.acoes.explorar` por província (decisão 45)
      if (config.economiaRelogio) {
        return { custo: custoExplorarNovo(config, e), turnos: config.energia ? config.explorar.turnos : 0 };
      }
      custo.ouro = custoExplorar(config, provinciasParaExplorar(config, e));
      return { custo, turnos: config.explorar.turnos };
    case "reforcar_muralha":
      custo.pedra = custoMuralha(config, e.muralha);
      return { custo, turnos: config.acoesTurnos.reforcar_muralha };
    case "exercicio":
      custo.ouro = custoExercicio(config, e);
      return { custo, turnos: config.acoesTurnos.exercicio };
  }
}

/**
 * Custo da próxima construção: o do config (ouro com o fator da civilização), crescendo com as
 * construções que o império já tem, para o crescimento ficar mais difícil com o tempo.
 */
export function custoConstruir(config: Config, e: EstadoImperio): { ouro: number; pedra: number; turnos: number } {
  const c = config.construcoes.custo;
  let n = 0;
  for (const q of Object.values(e.construcoes)) n += q;
  if (config.economiaRelogio) {
    // modo novo: cada obra tem o seu custo (custoObra); este é o do mercado, só para a forma antiga da resposta
    const r = custoObra(config, e, Object.keys(config.construcoes.tipos)[0]);
    return { ouro: r.ouro, pedra: r.pedra, turnos: 0 };
  }
  return {
    ouro: arredondar(
      config,
      c.ouro * fatorCiv(config, e.civilizacao, "custo_construcoes") * (1 + n * c.crescimento.ouroPorConstrucao),
    ),
    pedra: arredondar(config, c.pedra * (1 + n * c.crescimento.pedraPorConstrucao)),
    turnos: c.turnos,
  };
}

/**
 * Custo da próxima obra do tipo: no modo novo, o custo do tipo no bloco `economia_relogio`, crescendo
 * `custo_crescimento_por_construcao` por obra que o império já tem, em todos os recursos (com o fator de custo da
 * civilização); no modo antigo, o mesmo para todas (ouro e pedra de `custoConstruir`).
 */
export function custoObra(config: Config, e: EstadoImperio, tipo: string): Recursos {
  const r = zeroRecursos();
  const ec = config.economiaRelogio;
  if (!ec) {
    const c = custoConstruir(config, e);
    r.ouro = c.ouro;
    r.pedra = c.pedra;
    return r;
  }
  let n = 0;
  for (const q of Object.values(e.construcoes)) n += q;
  const fator = fatorCiv(config, e.civilizacao, "custo_construcoes") * (1 + n * ec.custoCrescimentoPorConstrucao);
  for (const rec of RECURSOS) r[rec] = arredondar(config, (ec.custos[tipo]?.[rec] ?? 0) * fator);
  return r;
}

/**
 * Desconto no ouro das tropas pelas construções que o dão (quartel), com retorno decrescente:
 * `maximo × n / (n + metadeEm)`. Com mais de um tipo de construção com desconto, vale o maior.
 * Com `extras`, calcula como se houvesse essas unidades a mais (para mostrar o ganho do próximo quartel).
 */
export function descontoTropas(config: Config, e: EstadoImperio, extras = 0): number {
  // economia pelo relógio: o quartel dá vagas no exército, não desconto
  if (config.economiaRelogio) return 0;
  let desconto = 0;
  for (const [construcao, c] of Object.entries(config.construcoes.tipos)) {
    if (!c.descontoTropas) continue;
    const n = (e.construcoes[construcao] ?? 0) + extras;
    if (n > 0) desconto = Math.max(desconto, c.descontoTropas.maximo * n / (n + c.descontoTropas.metadeEm));
  }
  return desconto;
}

/**
 * Custo de treinar uma unidade. O fator da civilização (custo_tropas) e o desconto do
 * quartel valem para o ouro das tropas do exército; espiões pagam o preço do config
 * (o simulador também não aplicava o fator de civilização aos espiões).
 */
export function custoTreino(config: Config, e: EstadoImperio, tipo: string): Recursos {
  const custo = zeroRecursos();
  for (const rec of RECURSOS) custo[rec] = config.tropas[tipo].custo[rec] ?? 0;
  if (tipo !== TIPO_ESPIAO) {
    custo.ouro *= fatorCiv(config, e.civilizacao, "custo_tropas") * (1 - descontoTropas(config, e));
  }
  for (const rec of RECURSOS) custo[rec] = arredondar(config, custo[rec]);
  return custo;
}

/** Quantas unidades cabem num lote de turnos de treino. */
export function treinoPorLote(config: Config, e: EstadoImperio): number {
  // economia pelo relógio: o lote é `energia.treino_por_turno` (sem ele, treinar não tem lote)
  if (config.economiaRelogio) return config.energia?.treinoPorTurno ?? 1e12;
  return Math.max(1, e.populacao * config.treino.maxFracaoPopulacaoPorTurno);
}

/**
 * Turnos para treinar `n` unidades. Decisão 50: com `energia.treino_crescimento`, cada lote de `treinoPorLote` paga
 * 1 + (soldados que o exército já tem naquele ponto) ÷ crescimento, contando a partir do exército atual (em casa e em
 * marcha). A soma dos lotes é k × (1 + (a + (n − L)/2) ÷ S): começa igual ao custo fixo e cresce com o exército.
 * Como o custo depende só de onde o exército começa e termina, dispensar para treinar de novo nunca compensa.
 */
export function turnosTreino(config: Config, e: EstadoImperio, n: number): number {
  const porLote = treinoPorLote(config, e);
  const porTurno = config.acoesTurnos.treinar;
  const S = config.economiaRelogio ? config.energia?.treinoCrescimento ?? null : null;
  if (!S || n <= 0) return Math.ceil(n / porLote) * porTurno;
  const lotes = n / porLote;
  const meio = soldados(e) + Math.max(0, (n - porLote) / 2);
  return Math.ceil(lotes * (1 + meio / S) * porTurno - 1e-9);
}

/** O maior n cujo treino cabe nos turnos que o império tem. */
function maximoPelosTurnos(config: Config, e: EstadoImperio): number {
  let baixo = 0, alto = Math.max(1, Math.ceil(e.turnos * treinoPorLote(config, e)));
  while (baixo < alto) {
    const meio = Math.ceil((baixo + alto) / 2);
    if (turnosTreino(config, e, meio) <= e.turnos) baixo = meio;
    else alto = meio - 1;
  }
  return baixo;
}

function recusar(motivo: MotivoRecusa, mensagem: string, maximoPossivel: number): ResultadoRecusado {
  return { ok: false, motivo, mensagem, maximoPossivel };
}

function validarPedido(config: Config, pedido: Pedido): string | null {
  if (!Number.isInteger(pedido.n) || pedido.n < 1) return "a quantidade deve ser um inteiro maior que zero";
  if (!ACOES.includes(pedido.acao)) return "ação desconhecida";
  if ((pedido.acao === "construir" || pedido.acao === "demolir") && !(pedido.tipo in config.construcoes.tipos)) {
    return `construção desconhecida: ${pedido.tipo}`;
  }
  if (pedido.acao === "treinar" && "tropas" in pedido) {
    let total = 0;
    for (const [tipo, q] of Object.entries(pedido.tropas)) {
      if (!(tipo in config.tropas)) return `tropa desconhecida: ${tipo}`;
      if (!Number.isInteger(q) || q < 0) return "a quantidade de cada tropa deve ser um inteiro não negativo";
      total += q;
    }
    if (total !== pedido.n) return "o total não confere com as tropas pedidas";
  } else if ((pedido.acao === "treinar" || pedido.acao === "dispensar") && !(pedido.tipo in config.tropas)) {
    return `tropa desconhecida: ${pedido.tipo}`;
  }
  return null;
}

/**
 * Quanto o pedido inteiro custaria (turnos e recursos), sem olhar o que o império tem: para a recusa por falta de
 * turnos ou de recursos dizer o custo junto com o que falta (checklist do reteste). null se o pedido seria recusado
 * por outro motivo mesmo com turnos e recursos à vontade.
 */
export function custoDoPedido(
  config: Config,
  estado: EstadoImperio,
  ctx: Contexto,
  pedido: Pedido,
): { turnos: number; recursos: Recursos } | null {
  const farto = clonar(estado);
  farto.turnos = 1e12;
  for (const rec of RECURSOS) farto.recursos[rec] = 1e12;
  const r = executarLote(config, farto, ctx, pedido);
  return r.ok ? { turnos: r.turnosGastos, recursos: r.custo } : null;
}

export function executarLote(config: Config, estado: EstadoImperio, ctx: Contexto, pedido: Pedido): Resultado {
  const invalido = validarPedido(config, pedido);
  if (invalido) return recusar("pedido_invalido", invalido, 0);
  if (pedido.acao === "treinar" && "tropas" in pedido) return treinarVarios(config, estado, ctx, pedido.tropas);
  if (pedido.acao === "treinar") return treinar(config, estado, ctx, pedido);
  if (pedido.acao === "imposto") return definirImposto(config, estado, ctx, pedido.n);
  if (pedido.acao === "governar" && config.economiaRelogio) {
    return recusar("pedido_invalido", "a produção agora anda sozinha pelo relógio: governar não existe mais", 0);
  }
  if ((pedido.acao === "demolir" || pedido.acao === "dispensar") && !config.economiaRelogio) {
    return recusar("pedido_invalido", "ação desconhecida", 0);
  }
  if (pedido.acao === "demolir") return demolir(config, estado, ctx, pedido.tipo, pedido.n);
  if (pedido.acao === "dispensar") return dispensar(config, estado, ctx, pedido.tipo, pedido.n);

  let e = estado;
  const custoTotal = zeroRecursos();
  let turnosGastos = 0;

  for (let feitos = 0; feitos < pedido.n; feitos++) {
    const { custo, turnos } = custoPasso(config, e, pedido);
    if (e.turnos < turnos) {
      return recusar("turnos_insuficientes", `faltam turnos: cada passo gasta ${turnos}, restam ${e.turnos}`, feitos);
    }
    // Só confere o que o passo custa: com o ouro já negativo (manutenção maior que a renda, como o
    // simulador permite), governar e outras ações sem custo continuam possíveis.
    for (const rec of RECURSOS) {
      if (custo[rec] > 0 && e.recursos[rec] < custo[rec]) {
        return recusar(
          `${rec}_insuficiente` as MotivoRecusa,
          `falta ${rec}: o passo ${feitos + 1} custa ${Math.ceil(custo[rec])}`,
          feitos,
        );
      }
    }
    if (pedido.acao === "construir" && provinciasLivres(e) < 1) {
      return recusar("sem_provincia_livre", "não há província livre para construir", feitos);
    }
    if (pedido.acao === "reforcar_muralha" && e.muralha >= muralhaMaxima(config, e.civilizacao)) {
      return recusar("muralha_no_maximo", `a muralha já está no nível máximo (${e.muralha})`, feitos);
    }
    if (pedido.acao === "exercicio" && exerciciosRestantes(config, e, ctx.diaDoRound) < 1) {
      return recusar(
        "limite_diario",
        `o exercício pode ser feito ${config.exercicio.porDia} vez(es) por dia; volte amanhã`,
        feitos,
      );
    }

    // paga o custo e aplica o efeito da ação...
    const novo = clonar(e);
    for (const rec of RECURSOS) {
      novo.recursos[rec] -= custo[rec];
      custoTotal[rec] += custo[rec];
    }
    if (pedido.acao === "construir") {
      novo.construcoes[pedido.tipo] = (novo.construcoes[pedido.tipo] ?? 0) + 1;
      novo.prestigio += config.prestigio.construir;
    } else if (pedido.acao === "explorar") {
      novo.provinciasMax = Math.max(novo.provinciasMax, novo.provincias + 1);
      novo.provincias += 1;
      novo.prestigio += config.prestigio.explorar;
    } else if (pedido.acao === "reforcar_muralha") {
      novo.muralha += 1;
    } else if (pedido.acao === "exercicio") {
      novo.moral = Math.min(config.moral.maximo, novo.moral + config.exercicio.moral);
      novo.diaAcaoMilitar = ctx.diaDoRound;
      novo.exercicios = { dia: ctx.diaDoRound, quantidade: exerciciosNoDia(e, ctx.diaDoRound) + 1 };
    }
    // ...e depois gasta os turnos, que rendem produção.
    e = gastarContador(config, novo, ctx, turnos);
    turnosGastos += turnos;
  }

  const producao = zeroRecursos();
  for (const rec of RECURSOS) producao[rec] = e.recursos[rec] - estado.recursos[rec] + custoTotal[rec];
  return {
    ok: true,
    estado: e,
    custo: custoTotal,
    producao,
    turnosGastos,
    ouroPorTurnoDepois: ouroPorTurno(config, e, ctx),
    saldoPorTurnoDepois: saldoPorTurno(config, e, ctx),
  };
}

/** Saldo de cada recurso num turno: o turno de relógio no modo novo, o turno gasto no antigo. */
export function saldoPorTurno(config: Config, e: EstadoImperio, ctx: Contexto): Recursos {
  return config.economiaRelogio ? contaDoTurno(config, e, ctx).saldo : producaoTurno(config, e, ctx).liquida;
}

function ouroPorTurno(config: Config, e: EstadoImperio, ctx: Contexto): number {
  return saldoPorTurno(config, e, ctx).ouro;
}

/** Resultado de uma ação sem turnos nem produção (imposto, demolir, dispensar). */
function semTurnos(config: Config, e: EstadoImperio, ctx: Contexto, custo: Recursos): ResultadoOk {
  return {
    ok: true,
    estado: e,
    custo,
    producao: zeroRecursos(),
    turnosGastos: 0,
    ouroPorTurnoDepois: ouroPorTurno(config, e, ctx),
    saldoPorTurnoDepois: saldoPorTurno(config, e, ctx),
  };
}

/**
 * Demolir N obras do tipo (economia pelo relógio): cada uma devolve `demolir_devolve` do custo atual dela (o de
 * construir mais uma, com as obras que ainda existem) e a província fica livre. O custo vem negativo (é devolução).
 */
function demolir(config: Config, estado: EstadoImperio, ctx: Contexto, tipo: string, n: number): Resultado {
  const tem = estado.construcoes[tipo] ?? 0;
  if (n > tem) {
    return recusar("sem_construcao", `você tem ${tem} ${tipo === "casa" ? "casas" : tipo}(s) para demolir`, tem);
  }
  const porObra = config.acoesTurnos["demolir"] ?? 0;
  const turnos = porObra * n;
  if (estado.turnos < turnos) {
    return recusar(
      "turnos_insuficientes",
      `faltam turnos: cada demolição gasta ${porObra}, restam ${estado.turnos}`,
      porObra > 0 ? Math.floor(estado.turnos / porObra) : tem,
    );
  }
  const e = gastarContador(config, estado, ctx, turnos);
  const custo = zeroRecursos();
  // a construção deu prestígio; demolir tira (decisão 48: construir e demolir não compra prestígio)
  e.prestigio = Math.max(0, e.prestigio - config.prestigio.construir * n);
  for (let i = 0; i < n; i++) {
    e.construcoes[tipo] -= 1;
    const atual = custoObra(config, e, tipo);
    for (const rec of RECURSOS) {
      const volta = arredondar(config, atual[rec] * economia(config).demolirDevolve);
      e.recursos[rec] += volta;
      custo[rec] -= volta;
    }
  }
  return { ...semTurnos(config, e, ctx, custo), turnosGastos: turnos };
}

/** Dispensar N tropas do tipo (economia pelo relógio): na hora, sem custo e sem devolução; o soldado volta a trabalhar. */
function dispensar(config: Config, estado: EstadoImperio, ctx: Contexto, tipo: string, n: number): Resultado {
  const tem = estado.tropas[tipo] ?? 0;
  if (n > tem) return recusar("sem_tropas", `você tem ${tem} em casa para dispensar`, tem);
  const e = clonar(estado);
  e.tropas[tipo] = tem - n;
  return semTurnos(config, e, ctx, zeroRecursos());
}

/**
 * Muda a taxa de imposto (`pontos` percentuais, ex.: 25 = 25%). Não gasta turnos nem recursos;
 * o efeito (mais ou menos ouro, moral e crescimento) vem nos turnos seguintes.
 */
function definirImposto(config: Config, estado: EstadoImperio, ctx: Contexto, pontos: number): Resultado {
  const p = config.populacao;
  const taxa = pontos / 100;
  const passos = (taxa - p.taxaMinima) / p.taxaPasso;
  if (!p.taxaAjustavel) return recusar("taxa_invalida", "a taxa de imposto é fixa neste round", 0);
  if (taxa < p.taxaMinima - 1e-9 || taxa > p.taxaMaxima + 1e-9 || Math.abs(passos - Math.round(passos)) > 1e-9) {
    const pct = (v: number) => Math.round(v * 100);
    return recusar(
      "taxa_invalida",
      `a taxa vai de ${pct(p.taxaMinima)}% a ${pct(p.taxaMaxima)}%, de ${pct(p.taxaPasso)} em ${pct(p.taxaPasso)}`,
      0,
    );
  }
  const e = clonar(estado);
  e.taxa = taxa;
  return semTurnos(config, e, ctx, zeroRecursos());
}

/**
 * Treinar N unidades de um tipo. Diferente das outras ações, é um passo só: paga tudo,
 * forma as unidades e gasta um lote de turnos para cada `treinoPorLote` unidades
 * (como no simulador). Soldados do exército ficam limitados a uma fração da população;
 * espiões não contam nesse limite.
 */
function treinar(
  config: Config,
  estado: EstadoImperio,
  ctx: Contexto,
  pedido: { tipo: string; n: number },
): Resultado {
  const { tipo, n } = pedido;
  const custoUnidade = custoTreino(config, estado, tipo);
  // Maior N possível por cada limite, para o app oferecer quando o pedido não cabe.
  const limites: { motivo: MotivoRecusa; maximo: number; mensagem: string }[] = [
    {
      motivo: "turnos_insuficientes",
      maximo: maximoPelosTurnos(config, estado),
      mensagem: `faltam turnos: este treino gasta ${turnosTreino(config, estado, n)}, restam ${estado.turnos}`,
    },
  ];
  for (const rec of RECURSOS) {
    if (custoUnidade[rec] > 0) {
      limites.push({
        motivo: `${rec}_insuficiente` as MotivoRecusa,
        maximo: Math.floor(Math.max(0, estado.recursos[rec]) / custoUnidade[rec]),
        mensagem: `falta ${rec}: cada unidade custa ${Math.ceil(custoUnidade[rec] * 100) / 100}`,
      });
    }
  }
  if (tipo !== TIPO_ESPIAO) {
    const limite = limiteExercito(config, estado);
    limites.push({
      motivo: "limite_exercito",
      maximo: Math.max(0, Math.floor(limite - soldados(estado))),
      mensagem: `o exército pode ter até ${Math.floor(limite)} soldados (fração da população)`,
    });
  } else {
    const limite = limiteEspioes(config, estado);
    limites.push({
      motivo: "limite_espioes",
      maximo: Math.max(0, Math.floor(limite - (estado.tropas[TIPO_ESPIAO] ?? 0))),
      mensagem: recusaLimiteEspioes(limite),
    });
  }
  const maximo = Math.min(...limites.map((l) => l.maximo));
  if (n > maximo) {
    const l = limites.find((l) => l.maximo < n)!;
    return recusar(l.motivo, l.mensagem, maximo);
  }

  const custo = zeroRecursos();
  const novo = clonar(estado);
  for (const rec of RECURSOS) {
    custo[rec] = custoUnidade[rec] * n;
    novo.recursos[rec] -= custo[rec];
  }
  novo.tropas[tipo] = (novo.tropas[tipo] ?? 0) + n;
  const turnosGastos = turnosTreino(config, estado, n);
  const e = gastarContador(config, novo, ctx, turnosGastos);

  const producao = zeroRecursos();
  for (const rec of RECURSOS) producao[rec] = e.recursos[rec] - estado.recursos[rec] + custo[rec];
  return {
    ok: true,
    estado: e,
    custo,
    producao,
    turnosGastos,
    ouroPorTurnoDepois: ouroPorTurno(config, e, ctx),
    saldoPorTurnoDepois: saldoPorTurno(config, e, ctx),
  };
}

/**
 * Treinar vários tipos de tropa de uma vez (decisão do dono): paga tudo, forma as unidades e gasta um lote de
 * turnos para cada `treinoPorLote` unidades do total, como se fosse um tipo só. Com um tipo só, é `treinar`.
 */
function treinarVarios(
  config: Config,
  estado: EstadoImperio,
  ctx: Contexto,
  pedido: Record<string, number>,
): Resultado {
  const tipos = Object.entries(pedido).filter(([, q]) => q > 0);
  if (tipos.length === 1) return treinar(config, estado, ctx, { tipo: tipos[0][0], n: tipos[0][1] });
  const total = tipos.reduce((s, [, q]) => s + q, 0);
  const turnosGastos = turnosTreino(config, estado, total);
  if (estado.turnos < turnosGastos) {
    return recusar(
      "turnos_insuficientes",
      `faltam turnos: este treino gasta ${turnosGastos}, restam ${estado.turnos}`,
      0,
    );
  }
  const custo = zeroRecursos();
  for (const [tipo, q] of tipos) {
    const unidade = custoTreino(config, estado, tipo);
    for (const rec of RECURSOS) custo[rec] += unidade[rec] * q;
  }
  for (const rec of RECURSOS) {
    if (custo[rec] > Math.max(0, estado.recursos[rec]) + 1e-9) {
      return recusar(`${rec}_insuficiente` as MotivoRecusa, `falta ${rec}: o treino custa ${Math.ceil(custo[rec])}`, 0);
    }
  }
  const novosSoldados = tipos.reduce((s, [tipo, q]) => s + (tipo === TIPO_ESPIAO ? 0 : q), 0);
  const limite = limiteExercito(config, estado);
  if (novosSoldados > 0 && soldados(estado) + novosSoldados > limite) {
    return recusar(
      "limite_exercito",
      `o exército pode ter até ${Math.floor(limite)} soldados (fração da população)`,
      0,
    );
  }
  const novosEspioes = tipos.reduce((s, [tipo, q]) => s + (tipo === TIPO_ESPIAO ? q : 0), 0);
  const limiteEsp = limiteEspioes(config, estado);
  if (novosEspioes > 0 && (estado.tropas[TIPO_ESPIAO] ?? 0) + novosEspioes > limiteEsp) {
    return recusar("limite_espioes", recusaLimiteEspioes(limiteEsp), 0);
  }
  const novo = clonar(estado);
  for (const rec of RECURSOS) novo.recursos[rec] -= custo[rec];
  for (const [tipo, q] of tipos) novo.tropas[tipo] = (novo.tropas[tipo] ?? 0) + q;
  const e = gastarContador(config, novo, ctx, turnosGastos);
  const producao = zeroRecursos();
  for (const rec of RECURSOS) producao[rec] = e.recursos[rec] - estado.recursos[rec] + custo[rec];
  return {
    ok: true,
    estado: e,
    custo,
    producao,
    turnosGastos,
    ouroPorTurnoDepois: ouroPorTurno(config, e, ctx),
    saldoPorTurnoDepois: saldoPorTurno(config, e, ctx),
  };
}
