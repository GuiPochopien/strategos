/**
 * Ranking do round: Domínio (tamanho do império + prestígio) e Estratego (ELO), os rankings de batalha (Arrasados,
 * Defesas, Saque e Conquista, somados das batalhas do round) e o das alianças (soma do Domínio dos membros, com a
 * média do Estratego). Os números vêm das regras (`dominio`, `deixouArrasado`); o prestígio já com o desgaste dos
 * dias que acabaram, como cada jogador o vê na própria tela. Só valores totais, nunca as parcelas.
 */
import {
  alcance,
  aplicarDesgaste,
  type Config,
  deixouArrasado,
  diaDoRound,
  dominio,
  type EstadoImperio,
  type Sql,
} from "./deps.ts";
import { siglasDe } from "./servico_aliancas.ts";
import { semImperio } from "./erros.ts";
import { aplicarMarchas, configPorId, type Imperio, imperioDoJogador, imperioPorId } from "./repositorio.ts";
import { economiaAte } from "./servico.ts";

const MS_POR_HORA = 3_600_000;

/** Quantos aparecem em cada lista; o próprio império vem à parte se ficar de fora. */
const TAMANHO_LISTA = 50;

interface LinhaRanking {
  posicao: number;
  id: string;
  nome: string;
  dono: string | null;
  treino: boolean;
  civilizacao: string;
  civilizacaoNome: string;
  valor: number;
  proprio: boolean;
  sigla: string | null;
  /** Dentro do alcance de ataque do próprio império (decisão 48: o ranking leva à página do império para atacar). */
  noAlcance: boolean;
}

/** Totais de batalha de um império no round. */
interface Batalhas {
  arrasados: number;
  defesas: number;
  saque: number;
  conquista: number;
  /** Soldados inimigos mortos, atacando ou defendendo (espiões e prisioneiros não contam). */
  abatidos: number;
}

/**
 * O estado de outro império em `agora`, como o dono o veria: com a economia pelo relógio, a produção e a falta de
 * recursos até agora; no modo antigo, o desgaste dos dias. As tropas em marcha continuam contando na força.
 */
export function estadoAgora(config: Config, imp: Imperio, agora: Date): EstadoImperio {
  if (config.economiaRelogio) return economiaAte(config, imp, agora.getTime(), 0).estado;
  const dia = diaDoRound((agora.getTime() - imp.roundInicio.getTime()) / MS_POR_HORA);
  return aplicarDesgaste(config, aplicarMarchas(imp.estado, imp.marchas, agora).estado, dia);
}

export async function listarRanking(sql: Sql, jogadorId: string, agora: Date) {
  const proprio = await imperioDoJogador(sql, jogadorId, false);
  if (!proprio) throw semImperio();
  const config = await configPorId(sql, proprio.configId);
  const round = { id: proprio.roundId, nome: proprio.roundNome, inicio: proprio.roundInicio, fim: proprio.roundFim };
  return await calcularRanking(sql, config, round, proprio.id, agora);
}

export interface RoundDoRanking {
  id: string;
  nome: string;
  inicio: Date;
  fim: Date;
}

/**
 * Todos os rankings de um round em `agora`, com a linha de `proprioId`. O fim do round usa `agora` = fim. Os impérios
 * de treino ficam de fora de todas as listas: não ganham medalha nem ocupam posição (o Pacote B tirou-os também do
 * Domínio durante o round).
 */
export async function calcularRanking(
  sql: Sql,
  config: Awaited<ReturnType<typeof configPorId>>,
  round: RoundDoRanking,
  proprioId: string,
  agora: Date,
) {
  const horas = (agora.getTime() - round.inicio.getTime()) / MS_POR_HORA;
  const dia = diaDoRound(horas);

  const linhas = await sql`
    select i.id::text as id, j.nome_exibicao from imperios i left join jogadores j on j.id = i.jogador_id
    where i.round_id = ${round.id} and i.entrada_em <= ${agora} and not i.treino`;
  const siglas = await siglasDe(sql, linhas.map((l) => l.id));
  const base: (
    & Omit<LinhaRanking, "posicao" | "valor" | "noAlcance">
    & { dominio: number; elo: number; provincias: number }
    & Batalhas
  )[] = [];
  const totais = await totaisDeBatalha(sql, config, round.id, agora);
  for (const l of linhas) {
    const imp = (await imperioPorId(sql, l.id, false))!;
    const estado = estadoAgora(config, imp, agora);
    base.push({
      id: imp.id,
      nome: imp.nome,
      dono: imp.treino ? null : l.nome_exibicao as string | null,
      treino: imp.treino,
      civilizacao: estado.civilizacao,
      civilizacaoNome: config.civilizacoes[estado.civilizacao]?.nome ?? estado.civilizacao,
      proprio: imp.id === proprioId,
      sigla: siglas.get(imp.id)?.sigla ?? null,
      dominio: Math.floor(dominio(config, estado)),
      provincias: estado.provincias,
      elo: Math.round(imp.elo),
      ...(totais.get(imp.id) ?? { arrasados: 0, defesas: 0, saque: 0, conquista: 0, abatidos: 0 }),
    });
  }

  type Base = typeof base[number];
  const meu = base.find((b) => b.proprio);
  const faixa = meu ? alcance(config, meu.provincias) : null;
  const noAlcance = (b: Base) => !b.proprio && faixa !== null && b.provincias >= faixa.min && b.provincias <= faixa.max;
  // os de treino não lutam por conta própria: ficam fora dos rankings de batalha
  const classificar = (valor: (b: Base) => number, semTreino = false) => {
    const ordem = base.filter((b) => !(semTreino && b.treino))
      .sort((a, b) => valor(b) - valor(a) || Number(a.id) - Number(b.id));
    const todas: LinhaRanking[] = ordem.map((b, i) => ({
      posicao: i + 1,
      id: b.id,
      nome: b.nome,
      dono: b.dono,
      treino: b.treino,
      civilizacao: b.civilizacao,
      civilizacaoNome: b.civilizacaoNome,
      proprio: b.proprio,
      sigla: b.sigla,
      noAlcance: noAlcance(b),
      valor: valor(b),
    }));
    return { lista: todas.slice(0, TAMANHO_LISTA), voce: todas.find((l) => l.proprio) ?? null };
  };

  // alianças: soma do Domínio dos membros; empate pela média do Estratego
  const grupos = new Map<string, { id: string; sigla: string; membros: Base[] }>();
  for (const b of base) {
    const a = siglas.get(b.id);
    if (!a) continue;
    const g = grupos.get(a.id) ?? { id: a.id, sigla: a.sigla, membros: [] };
    g.membros.push(b);
    grupos.set(a.id, g);
  }
  const nomes = new Map<string, string>();
  if (grupos.size > 0) {
    for (const a of await sql`select id::text as id, nome from aliancas where id in ${sql([...grupos.keys()])}`) {
      nomes.set(a.id, a.nome);
    }
  }
  const aliancas = [...grupos.values()].map((g) => ({
    id: g.id,
    nome: nomes.get(g.id) ?? g.sigla,
    sigla: g.sigla,
    membros: g.membros.length,
    valor: g.membros.reduce((s, m) => s + m.dominio, 0),
    eloMedio: Math.round(g.membros.reduce((s, m) => s + m.elo, 0) / g.membros.length),
    propria: g.membros.some((m) => m.proprio),
  })).sort((a, b) => b.valor - a.valor || b.eloMedio - a.eloMedio || Number(a.id) - Number(b.id))
    .map((a, i) => ({ posicao: i + 1, ...a }));

  return {
    round: {
      nome: round.nome,
      dia: dia + 1, // para exibir: o primeiro dia é o 1
      dias: Math.ceil((round.fim.getTime() - round.inicio.getTime()) / (24 * MS_POR_HORA)),
    },
    total: base.length,
    dominio: classificar((b) => b.dominio),
    estratego: classificar((b) => b.elo),
    arrasados: classificar((b) => b.arrasados, true),
    defesas: classificar((b) => b.defesas, true),
    saque: classificar((b) => b.saque, true),
    conquista: classificar((b) => b.conquista, true),
    abatidos: classificar((b) => b.abatidos, true),
    aliancas: {
      lista: aliancas.slice(0, TAMANHO_LISTA),
      voce: aliancas.find((a) => a.propria) ?? null,
    },
  };
}

/**
 * Arrasados (vitórias que deixam o defensor sem soldados e quase sem recursos), Defesas (ataques resistidos), Saque
 * (ouro, comida, pedra e ferro levados nas vitórias) e Conquista (províncias tomadas), por império, nas batalhas do
 * round, e Inimigos Abatidos (soldados inimigos mortos atacando ou defendendo). Batalhas contra impérios de treino só
 * contam se `ranking.batalhas_contra_treino_contam`.
 */
async function totaisDeBatalha(
  sql: Sql,
  config: Awaited<ReturnType<typeof configPorId>>,
  roundId: string,
  agora: Date,
): Promise<Map<string, Batalhas>> {
  const totais = new Map<string, Batalhas>();
  const de = (id: string) => {
    let t = totais.get(id);
    if (!t) totais.set(id, t = { arrasados: 0, defesas: 0, saque: 0, conquista: 0, abatidos: 0 });
    return t;
  };
  const batalhas = await sql`
    select b.atacante_id::text as atacante, b.defensor_id::text as defensor, b.atacante_venceu, b.ganhos,
           b.defensor_depois, b.perdas
    from batalhas b join imperios d on d.id = b.defensor_id
    where b.round_id = ${roundId} and b.criado_em <= ${agora}
      and (${config.rankingBatalhas.contraTreinoContam} or not d.treino)`;
  const mortos = (p: Record<string, number> | undefined) =>
    Object.entries(p ?? {}).reduce((s, [tipo, n]) => s + (tipo === "espioes" ? 0 : Number(n)), 0);
  for (const b of batalhas) {
    de(b.atacante).abatidos += mortos(b.perdas?.defensor);
    de(b.defensor).abatidos += mortos(b.perdas?.atacante);
    if (!b.atacante_venceu) {
      de(b.defensor).defesas++;
      continue;
    }
    const t = de(b.atacante);
    const g = b.ganhos ?? {};
    t.saque += Math.floor(Number(g.ouro ?? 0) + Number(g.comida ?? 0) + Number(g.pedra ?? 0) + Number(g.ferro ?? 0));
    t.conquista += Number(g.provincias ?? 0);
    const depois = b.defensor_depois?.estado as EstadoImperio | undefined;
    if (depois && deixouArrasado(config, depois)) t.arrasados++;
  }
  return totais;
}
