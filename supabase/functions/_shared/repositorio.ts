/**
 * Leitura e gravação do império no banco, convertendo entre as linhas das tabelas
 * e o `EstadoImperio` do pacote de regras. Nenhuma regra de jogo aqui.
 */
import {
  BLOCOS_SO_EM_ROUND_NOVO,
  carregarConfig,
  type Config,
  CONFIG_ATUAL,
  espacosPredefinicao,
  type EstadoImperio,
  type EstratagemasAtivos,
  formacaoDaCivilizacao,
  type Predefinicao,
  type Recursos,
  type RelogioTurnos,
  type Sql,
  tropasDaCivilizacao,
} from "./deps.ts";

export interface Imperio {
  id: string;
  roundId: string;
  configId: string;
  /** Dono do império; null nos impérios de treino. */
  jogadorId: string | null;
  treino: boolean;
  nome: string;
  roundNome: string;
  roundInicio: Date;
  roundFim: Date;
  entradaEm: Date;
  protegidoAte: Date;
  /** Fim da trégua atual ou da última (null se nunca teve). */
  treguaAte: Date | null;
  /** Fim da sabotagem atual ou da última (null se nunca foi sabotado). */
  sabotadaAte: Date | null;
  /** Formação da defesa em uso (null sem formação). */
  formacaoDefesa: string | null;
  /** Tropas da predefinição de defesa em uso: só elas defendem (null = todas). */
  tropasDefesa: Record<string, number> | null;
  /** Composições salvas pelo jogador, para atacar e para defender (null = posição vazia). */
  predefinicoes: Predefinicoes;
  /**
   * Defesa em uso: null = todas as tropas, sem formação; DEFESA_DA_CIVILIZACAO = todas as tropas com a formação da
   * civilização; 0, 1… = a predefinição de defesa dessa posição.
   */
  defesaAtiva: number | null;
  /** Estratagemas guardados (comprados ou ganhos e ainda não usados). */
  estratagemas: number;
  /** Estratagemas em efeito. */
  ativos: EstratagemasAtivos;
  elo: number;
  nBatalhas: number;
  estado: EstadoImperio;
  /** Turnos como estão gravados (antes de somar o tempo desde o último cálculo). */
  relogio: RelogioTurnos;
  /** Marchas de volta ainda não entregues (as que já chegaram são somadas pelo relógio em `aplicarMarchas`). */
  marchas: Marcha[];
  /** Fim do "parecer fraco" atual ou do último (decisão 42), ou null. */
  fracoAte: Date | null;
}

/** Tropas e saque voltando de um ataque. */
export interface Marcha {
  id: string;
  batalhaId: string;
  tropas: Record<string, number>;
  saque: Recursos;
  voltaEm: Date;
}

/**
 * Soma ao estado as marchas que já chegaram em `agora` e põe as outras em `tropasFora`. Não grava nada:
 * `salvarEstado` marca as `entregues` junto com o estado que já as contém.
 */
export function aplicarMarchas(
  estado: EstadoImperio,
  marchas: Marcha[],
  agora: Date,
): { estado: EstadoImperio; entregues: string[]; aCaminho: Marcha[] } {
  const e = { ...estado, recursos: { ...estado.recursos }, tropas: { ...estado.tropas } };
  const fora: Record<string, number> = {};
  const entregues: string[] = [];
  const aCaminho: Marcha[] = [];
  for (const m of marchas) {
    const chegou = m.voltaEm <= agora;
    if (chegou) {
      entregues.push(m.id);
      for (const rec of Object.keys(e.recursos) as (keyof Recursos)[]) e.recursos[rec] += m.saque[rec] ?? 0;
    } else {
      aCaminho.push(m);
    }
    for (const [tipo, n] of Object.entries(m.tropas)) {
      if (chegou) e.tropas[tipo] = (e.tropas[tipo] ?? 0) + n;
      else fora[tipo] = (fora[tipo] ?? 0) + n;
    }
  }
  return { estado: { ...e, tropasFora: fora }, entregues, aCaminho };
}

/** As composições salvas: para atacar e para defender (null nas posições vazias). */
export interface Predefinicoes {
  ataque: (Predefinicao | null)[];
  defesa: (Predefinicao | null)[];
}

/** Valor de `defesa_ativa` para "todas as tropas com a formação da civilização". */
export const DEFESA_DA_CIVILIZACAO = -1;

/** As predefinições do império, sempre com o tamanho do config (null nas posições vazias). */
export function listaPredefinicoes(config: Config, imp: Imperio): Predefinicoes {
  const lista = (papel: "ataque" | "defesa") =>
    Array.from(
      { length: espacosPredefinicao(config, imp.estado.civilizacao, papel) },
      (_, i) => imp.predefinicoes[papel]?.[i] ?? null,
    );
  return { ataque: lista("ataque"), defesa: lista("defesa") };
}

/** Formação e tropas da defesa em uso (tropas null = todas defendem). */
function defesaEmUso(
  config: Config,
  civilizacao: string,
  predefinicoes: Predefinicoes,
  ativa: number | null,
  tropas: Record<string, number>,
): { formacao: string | null; tropas: Record<string, number> | null } {
  if (!config.combate.formacoesGerais) {
    // decisão 34: a formação da civilização vale sozinha (o combate confere se as tropas que defendem a atendem);
    // o cartão da civilização defende com a montagem dela
    const formacao = formacaoDaCivilizacao(config, civilizacao, "defesa");
    if (ativa === DEFESA_DA_CIVILIZACAO) {
      return { formacao, tropas: tropasDaCivilizacao(config, civilizacao, "defesa", tropas) };
    }
    return { formacao, tropas: ativa === null ? null : predefinicoes.defesa?.[ativa]?.tropas ?? null };
  }
  if (ativa === DEFESA_DA_CIVILIZACAO) {
    return { formacao: formacaoDaCivilizacao(config, civilizacao, "defesa"), tropas: null };
  }
  const p = ativa === null ? null : predefinicoes.defesa?.[ativa] ?? null;
  return { formacao: p?.formacao ?? null, tropas: p?.tropas ?? null };
}

const cacheConfig = new Map<string, Config>();

/**
 * Completa o config gravado de um round com o que falta nele e existe no game_config.json atual (blocos de partes
 * novas do jogo, como as alianças, que vieram depois de o round ser criado). O que está gravado nunca muda: os números
 * do round continuam os dele; só as chaves ausentes vêm do atual. Listas e valores simples ficam como estão; um valor
 * gravado que hoje é um bloco (formato que mudou) vira o bloco atual.
 */
export function completarConfig(gravado: unknown, atual: unknown, raiz = true): unknown {
  const ehObjeto = (v: unknown): v is Record<string, unknown> =>
    typeof v === "object" && v !== null && !Array.isArray(v);
  if (!ehObjeto(atual)) return gravado;
  // o formato mudou (um número virou um bloco): o código novo não lê o antigo, então vale o bloco atual
  if (!ehObjeto(gravado)) return atual;
  const r: Record<string, unknown> = { ...gravado };
  for (const [k, v] of Object.entries(atual)) {
    // a economia pelo relógio, a energia, o combate novo e o engano só valem em round criado com eles (decisões 39
    // a 42): acrescentá-los mudaria a economia de um round em andamento
    if (raiz && !(k in gravado) && (BLOCOS_SO_EM_ROUND_NOVO as readonly string[]).includes(k)) continue;
    r[k] = k in gravado ? completarConfig(gravado[k], v, false) : v;
  }
  return r;
}

/** Configs são imutáveis no banco, então podem ficar em memória para sempre. */
export async function configPorId(sql: Sql, id: string): Promise<Config> {
  const guardada = cacheConfig.get(id);
  if (guardada) return guardada;
  const [linha] = await sql`select conteudo from config_regras where id = ${id}`;
  if (!linha) throw new Error(`config ${id} não existe`);
  const config = carregarConfig(completarConfig(linha.conteudo, CONFIG_ATUAL));
  cacheConfig.set(id, config);
  return config;
}

export async function roundAtivo(sql: Sql) {
  const [r] = await sql`
    select id::text, nome, config_id::text, inicio, fim from rounds where estado = 'ativo'`;
  return r as { id: string; nome: string; config_id: string; inicio: Date; fim: Date } | undefined;
}

/**
 * Império do jogador no round ativo. Com `travar`, segura a linha até o fim da
 * transação (SELECT … FOR UPDATE): outra ação no mesmo império espera esta terminar.
 */
export async function imperioDoJogador(sql: Sql, jogadorId: string, travar: boolean): Promise<Imperio | null> {
  return await carregarImperio(sql, sql`i.jogador_id = ${jogadorId} and r.estado = 'ativo'`, travar);
}

/** Império pelo id (de qualquer round). Travar segue a mesma regra de `imperioDoJogador`. */
export async function imperioPorId(sql: Sql, id: string, travar: boolean): Promise<Imperio | null> {
  return await carregarImperio(sql, sql`i.id = ${id}`, travar);
}

/**
 * Trava as linhas de vários impérios sempre em ordem de id. Duas transações que travam
 * o mesmo par (A ataca B enquanto B ataca A) esperam uma pela outra em vez de travar
 * cada uma a sua linha e ficar esperando a outra para sempre.
 */
export async function travarImperios(sql: Sql, ids: string[]): Promise<void> {
  await sql`select id from imperios where id in ${sql(ids)} order by id for update`;
}

async function carregarImperio(
  sql: Sql,
  condicao: ReturnType<Sql>,
  travar: boolean,
): Promise<Imperio | null> {
  const trava = travar ? sql`for update of i` : sql``;
  const [l] = await sql`
    select i.*, i.id::text as id, i.round_id::text as round_id, r.config_id::text as config_id,
           r.nome as round_nome, r.inicio as round_inicio, r.fim as round_fim
    from imperios i join rounds r on r.id = i.round_id
    where ${condicao}
    ${trava}`;
  if (!l) return null;

  const construcoes: Record<string, number> = {};
  for (const c of await sql`select tipo, quantidade from imperio_construcoes where imperio_id = ${l.id}`) {
    construcoes[c.tipo] = c.quantidade;
  }
  const tropas: Record<string, number> = {};
  for (const t of await sql`select tipo, quantidade from imperio_tropas where imperio_id = ${l.id}`) {
    tropas[t.tipo] = t.quantidade;
  }
  const marchas: Marcha[] = (await sql`
    select id::text as id, batalha_id::text as batalha_id, tropas, saque, volta_em from marchas
    where imperio_id = ${l.id} and not entregue order by volta_em, id`).map((m) => ({
    id: m.id,
    batalhaId: m.batalha_id,
    tropas: m.tropas,
    saque: m.saque,
    voltaEm: m.volta_em,
  }));
  const predefinicoes: Predefinicoes = { ataque: [], defesa: [], ...l.predefinicoes };
  const defesa = defesaEmUso(
    await configPorId(sql, l.config_id),
    l.civilizacao,
    predefinicoes,
    l.defesa_ativa,
    tropas,
  );

  return {
    id: l.id,
    roundId: l.round_id,
    configId: l.config_id,
    jogadorId: l.jogador_id,
    treino: l.treino,
    nome: l.nome,
    roundNome: l.round_nome,
    roundInicio: l.round_inicio,
    roundFim: l.round_fim,
    entradaEm: l.entrada_em,
    protegidoAte: l.protegido_ate,
    treguaAte: l.tregua_ate,
    sabotadaAte: l.sabotada_ate,
    formacaoDefesa: defesa.formacao,
    tropasDefesa: defesa.tropas,
    predefinicoes,
    defesaAtiva: l.defesa_ativa,
    estratagemas: l.estratagemas,
    ativos: {
      marchaForcada: l.marcha_forcada,
      espioesDuplos: l.espioes_duplos,
      fortificadoAte: l.fortificado_ate?.getTime() ?? null,
      celeirosAte: l.celeiros_ate?.getTime() ?? null,
    },
    elo: l.elo,
    nBatalhas: l.n_batalhas,
    relogio: { turnos: l.turnos, calculadosEm: l.turnos_calculados_em.getTime() },
    marchas,
    fracoAte: l.fraco_ate ?? null,
    estado: {
      civilizacao: l.civilizacao,
      terreno: l.terreno,
      provincias: l.provincias,
      provinciasMax: l.provincias_max,
      recursos: { ouro: l.ouro, comida: l.comida, pedra: l.pedra, ferro: l.ferro },
      populacao: l.populacao,
      moral: l.moral,
      prestigio: l.prestigio,
      construcoes,
      tropas,
      turnos: l.turnos,
      bonusTardio: l.bonus_tardio,
      muralha: l.muralha,
      desgasteDia: l.desgaste_dia,
      diaAcaoMilitar: l.dia_acao_militar,
      exercicios: l.exercicios_dia === null ? null : { dia: l.exercicios_dia, quantidade: l.exercicios_quantidade },
      ...(l.taxa === null ? {} : { taxa: l.taxa }),
      // economia pelo relógio: começa a contar na entrada no round
      ...(l.economia_em === null ? {} : { economiaEm: l.economia_em.getTime() }),
      fracoes: l.economia_fracoes ?? {},
    },
  };
}

function exigirInteiros(rotulo: string, valores: Record<string, number>): void {
  for (const [k, v] of Object.entries(valores)) {
    if (!Number.isInteger(v) || v < 0) throw new Error(`${rotulo}.${k} deveria ser inteiro não negativo: ${v}`);
  }
}

/** Grava o estado do império (dentro da transação que travou a linha). */
export async function salvarEstado(
  sql: Sql,
  imperioId: string,
  e: EstadoImperio,
  turnosCalculadosEm: number,
  /** Marchas que chegaram e já estão somadas em `e` (de `aplicarMarchas`). */
  marchasEntregues: string[],
): Promise<void> {
  exigirInteiros("construcoes", e.construcoes);
  exigirInteiros("tropas", e.tropas);
  exigirInteiros("imperio", {
    provincias: e.provincias,
    provinciasMax: e.provinciasMax,
    turnos: e.turnos,
    muralha: e.muralha,
    desgasteDia: e.desgasteDia,
  });

  await sql`
    update imperios set
      provincias = ${e.provincias}, provincias_max = ${e.provinciasMax},
      ouro = ${e.recursos.ouro}, comida = ${e.recursos.comida},
      pedra = ${e.recursos.pedra}, ferro = ${e.recursos.ferro},
      populacao = ${e.populacao}, moral = ${e.moral}, prestigio = ${e.prestigio},
      turnos = ${e.turnos}, turnos_calculados_em = ${new Date(turnosCalculadosEm)},
      bonus_tardio = ${e.bonusTardio}, muralha = ${e.muralha}, desgaste_dia = ${e.desgasteDia},
      dia_acao_militar = ${e.diaAcaoMilitar}, exercicios_dia = ${e.exercicios?.dia ?? null},
      exercicios_quantidade = ${e.exercicios?.quantidade ?? 0}, taxa = ${e.taxa ?? null},
      economia_em = ${e.economiaEm === undefined ? null : new Date(e.economiaEm)},
      economia_fracoes = ${sql.json((e.fracoes ?? {}) as never)}, atualizado_em = now()
    where id = ${imperioId}`;
  await gravarQuantidades(sql, "imperio_construcoes", imperioId, e.construcoes);
  await gravarQuantidades(sql, "imperio_tropas", imperioId, e.tropas);
  if (marchasEntregues.length > 0) {
    await sql`update marchas set entregue = true where imperio_id = ${imperioId} and id in ${sql(marchasEntregues)}`;
  }
}

/** Grava uma marcha de volta (as tropas e o saque já saíram do estado do atacante). */
export async function gravarMarcha(
  sql: Sql,
  m: { roundId: string; imperioId: string; batalhaId: string; tropas: Record<string, number>; saque: Recursos },
  voltaEm: Date,
): Promise<void> {
  exigirInteiros("marcha", m.tropas);
  await sql`
    insert into marchas (round_id, imperio_id, batalha_id, tropas, saque, volta_em)
    values (${m.roundId}, ${m.imperioId}, ${m.batalhaId}, ${sql.json(m.tropas as never)}, ${
    sql.json(m.saque as never)
  }, ${voltaEm})`;
}

/** Campos do império que não fazem parte do estado das regras (combate, proteção, trégua). */
export interface DadosCombate {
  elo?: number;
  nBatalhas?: number;
  protegidoAte?: Date;
  treguaAte?: Date;
  sabotadaAte?: Date;
  marchaForcada?: boolean;
  espioesDuplos?: boolean;
  predefinicoes?: Predefinicoes;
  defesaAtiva?: number | null;
  fracoAte?: Date;
}

export async function salvarDadosCombate(sql: Sql, imperioId: string, d: DadosCombate): Promise<void> {
  const colunas: Record<string, unknown> = {};
  if (d.elo !== undefined) colunas.elo = d.elo;
  if (d.nBatalhas !== undefined) colunas.n_batalhas = d.nBatalhas;
  if (d.protegidoAte !== undefined) colunas.protegido_ate = d.protegidoAte;
  if (d.treguaAte !== undefined) colunas.tregua_ate = d.treguaAte;
  if (d.sabotadaAte !== undefined) colunas.sabotada_ate = d.sabotadaAte;
  if (d.marchaForcada !== undefined) colunas.marcha_forcada = d.marchaForcada;
  if (d.espioesDuplos !== undefined) colunas.espioes_duplos = d.espioesDuplos;
  if (d.predefinicoes !== undefined) colunas.predefinicoes = sql.json(d.predefinicoes as never);
  if (d.defesaAtiva !== undefined) colunas.defesa_ativa = d.defesaAtiva;
  if (d.fracoAte !== undefined) colunas.fraco_ate = d.fracoAte;
  if (Object.keys(colunas).length === 0) return;
  await sql`update imperios set ${sql(colunas)}, atualizado_em = now() where id = ${imperioId}`;
}

export async function gravarQuantidades(
  sql: Sql,
  tabela: "imperio_construcoes" | "imperio_tropas",
  imperioId: string,
  quantidades: Record<string, number>,
): Promise<void> {
  const linhas = Object.entries(quantidades).map(([tipo, quantidade]) => ({ imperio_id: imperioId, tipo, quantidade }));
  if (linhas.length === 0) return;
  await sql`
    insert into ${sql(tabela)} ${sql(linhas)}
    on conflict (imperio_id, tipo) do update set quantidade = excluded.quantidade`;
}

/** Mediana de províncias dos impérios de jogadores do round que já tinham entrado em `agora`. */
export async function medianaProvincias(sql: Sql, roundId: string, agora: Date): Promise<number> {
  const [r] = await sql`
    select percentile_cont(0.5) within group (order by provincias) as mediana
    from imperios where round_id = ${roundId} and entrada_em <= ${agora} and not treino`;
  return r.mediana ?? 0;
}

export interface RegistroAcao {
  roundId: string;
  imperioId: string;
  jogadorId: string;
  configId: string;
  tipo: string;
  pedido: unknown;
  aceita: boolean;
  resultado: unknown;
  turnosGastos: number;
  estadoAntes: unknown;
  estadoDepois: unknown | null;
  /** Instante da ação (o relógio do servidor; nos testes, um relógio falso). */
  em: Date;
}

export async function registrarAcao(sql: Sql, a: RegistroAcao): Promise<string> {
  const [r] = await sql`
    insert into acoes (round_id, imperio_id, jogador_id, config_id, tipo, pedido, aceita, resultado,
                       turnos_gastos, estado_antes, estado_depois, criado_em)
    values (${a.roundId}, ${a.imperioId}, ${a.jogadorId}, ${a.configId}, ${a.tipo},
            ${sql.json(a.pedido as never)}, ${a.aceita}, ${sql.json(a.resultado as never)}, ${a.turnosGastos},
            ${sql.json(a.estadoAntes as never)}, ${
    a.estadoDepois === null ? null : sql.json(a.estadoDepois as never)
  }, ${a.em})
    returning id::text`;
  return r.id;
}
