/**
 * Leitura e gravação do império no banco, convertendo entre as linhas das tabelas
 * e o `EstadoImperio` do pacote de regras. Nenhuma regra de jogo aqui.
 */
import {
  carregarConfig,
  type Config,
  type EstadoImperio,
  type EstratagemasAtivos,
  type RelogioTurnos,
  type Sql,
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
  formacaoDefesa: string | null;
  /** Estratagemas guardados (comprados ou ganhos e ainda não usados). */
  estratagemas: number;
  /** Estratagemas em efeito. */
  ativos: EstratagemasAtivos;
  elo: number;
  nBatalhas: number;
  estado: EstadoImperio;
  /** Turnos como estão gravados (antes de somar o tempo desde o último cálculo). */
  relogio: RelogioTurnos;
}

const cacheConfig = new Map<string, Config>();

/** Configs são imutáveis no banco, então podem ficar em memória para sempre. */
export async function configPorId(sql: Sql, id: string): Promise<Config> {
  const guardada = cacheConfig.get(id);
  if (guardada) return guardada;
  const [linha] = await sql`select conteudo from config_regras where id = ${id}`;
  if (!linha) throw new Error(`config ${id} não existe`);
  const config = carregarConfig(linha.conteudo);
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
    formacaoDefesa: l.formacao_defesa,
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
      exercicios_quantidade = ${e.exercicios?.quantidade ?? 0}, taxa = ${e.taxa ?? null}, atualizado_em = now()
    where id = ${imperioId}`;
  await gravarQuantidades(sql, "imperio_construcoes", imperioId, e.construcoes);
  await gravarQuantidades(sql, "imperio_tropas", imperioId, e.tropas);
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
  formacaoDefesa?: string | null;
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
  if (d.formacaoDefesa !== undefined) colunas.formacao_defesa = d.formacaoDefesa;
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
