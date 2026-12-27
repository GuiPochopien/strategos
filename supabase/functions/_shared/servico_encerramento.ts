/**
 * Fim do round (decisão 37): /encerramento mostra o resultado do último round já terminado em que o jogador teve
 * império. Não há tarefa agendada nem nada gravado: os rankings são calculados com o estado no fim do round (depois
 * dele nenhuma ação é aceita, então o resultado não muda). Os primeiros de cada ranking levam medalha e título
 * (regras `medalhasDoRound`, nomes em `fim_do_round` no config). Os impérios de treino ficam de fora das listas. Traz também o round seguinte, se já houver um ativo.
 */
import { medalhasDoRound, type RankingDoRound, RANKINGS_DO_ROUND, type Sql } from "./deps.ts";
import { configPorId, roundAtivo } from "./repositorio.ts";
import { calcularRanking } from "./servico_ranking.ts";

export async function encerramento(sql: Sql, jogadorId: string, agora: Date) {
  const [ultimo] = await sql`
    select i.id::text as imperio_id, i.nome as imperio_nome, i.civilizacao, r.id::text as round_id, r.nome,
           r.inicio, r.fim, r.config_id::text as config_id
    from imperios i join rounds r on r.id = i.round_id
    where i.jogador_id = ${jogadorId} and r.fim <= ${agora} and r.estado <> 'preparando'
    order by r.fim desc limit 1`;
  if (!ultimo) return { encerrado: null };

  const config = await configPorId(sql, ultimo.config_id);
  const round = { id: ultimo.round_id, nome: ultimo.nome, inicio: ultimo.inicio, fim: ultimo.fim };
  const r = await calcularRanking(sql, config, round, ultimo.imperio_id, ultimo.fim);
  const n = config.fimDoRound.mostradosPorRanking;

  type Linha = { id: string; posicao: number; valor: number; nome: string; sigla: string | null };
  const listas: Record<RankingDoRound, { lista: Linha[] }> = {
    dominio: r.dominio,
    estratego: r.estratego,
    alianca: r.aliancas,
    arrasados: r.arrasados,
    defesas: r.defesas,
    saque: r.saque,
    conquista: r.conquista,
    abatidos: r.abatidos,
  };
  const nomes = new Map<string, { nome: string; sigla: string | null }>();
  for (const k of RANKINGS_DO_ROUND) {
    for (const l of listas[k].lista) {
      nomes.set(`${k === "alianca" ? "a" : "i"}${l.id}`, { nome: l.nome, sigla: l.sigla });
    }
  }
  const medalhas = medalhasDoRound(
    config,
    Object.fromEntries(RANKINGS_DO_ROUND.map((k) => [k, listas[k].lista])),
  ).map((m) => ({ ...m, ...nomes.get(`${m.ranking === "alianca" ? "a" : "i"}${m.id}`) }));
  const minhaAlianca = r.aliancas.voce?.id ?? null;
  const minhas = medalhas.filter((m) => m.ranking === "alianca" ? m.id === minhaAlianca : m.id === ultimo.imperio_id);

  const ativo = await roundAtivo(sql);
  const proximo = ativo && ativo.id !== round.id && agora < ativo.fim
    ? {
      nome: ativo.nome,
      inicio: ativo.inicio.toISOString(),
      fim: ativo.fim.toISOString(),
      temImperio: (await sql`
        select 1 from imperios where round_id = ${ativo.id} and jogador_id = ${jogadorId}`).length > 0,
    }
    : null;

  const corta = <T extends { lista: unknown[] }>(c: T) => ({ ...c, lista: c.lista.slice(0, n) });
  return {
    encerrado: {
      round: { id: round.id, nome: round.nome, inicio: round.inicio.toISOString(), fim: round.fim.toISOString() },
      imperio: { id: ultimo.imperio_id, nome: ultimo.imperio_nome, civilizacao: ultimo.civilizacao },
      total: r.total,
      rankings: {
        dominio: corta(r.dominio),
        estratego: corta(r.estratego),
        alianca: corta(r.aliancas),
        arrasados: corta(r.arrasados),
        defesas: corta(r.defesas),
        saque: corta(r.saque),
        conquista: corta(r.conquista),
        abatidos: corta(r.abatidos),
      },
      medalhas,
      minhas,
      proximo,
    },
  };
}
