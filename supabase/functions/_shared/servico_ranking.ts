/**
 * Ranking do round: Domínio (tamanho do império + prestígio) e Estratego (ELO).
 * Os números vêm das regras (`dominio`); o prestígio já com o desgaste dos dias que acabaram,
 * como cada jogador o vê na própria tela. Só valores totais, nunca as parcelas.
 */
import { aplicarDesgaste, diaDoRound, dominio, type Sql } from "./deps.ts";
import { semImperio } from "./erros.ts";
import { aplicarMarchas, configPorId, imperioDoJogador, imperioPorId } from "./repositorio.ts";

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
}

export async function listarRanking(sql: Sql, jogadorId: string, agora: Date) {
  const proprio = await imperioDoJogador(sql, jogadorId, false);
  if (!proprio) throw semImperio();
  const config = await configPorId(sql, proprio.configId);
  const horas = (agora.getTime() - proprio.roundInicio.getTime()) / MS_POR_HORA;
  const dia = diaDoRound(horas);

  const linhas = await sql`
    select i.id::text as id, j.nome_exibicao from imperios i left join jogadores j on j.id = i.jogador_id
    where i.round_id = ${proprio.roundId} and i.entrada_em <= ${agora}`;
  const base: (Omit<LinhaRanking, "posicao" | "valor"> & { dominio: number; elo: number })[] = [];
  for (const l of linhas) {
    const imp = (await imperioPorId(sql, l.id, false))!;
    // as tropas em marcha continuam contando na força do exército
    const estado = aplicarDesgaste(config, aplicarMarchas(imp.estado, imp.marchas, agora).estado, dia);
    base.push({
      id: imp.id,
      nome: imp.nome,
      dono: imp.treino ? null : l.nome_exibicao as string | null,
      treino: imp.treino,
      civilizacao: estado.civilizacao,
      civilizacaoNome: config.civilizacoes[estado.civilizacao]?.nome ?? estado.civilizacao,
      proprio: imp.id === proprio.id,
      dominio: Math.floor(dominio(config, estado)),
      elo: Math.round(imp.elo),
    });
  }

  const classificar = (valor: (b: typeof base[number]) => number) => {
    const ordem = [...base].sort((a, b) => valor(b) - valor(a) || Number(a.id) - Number(b.id));
    const todas: LinhaRanking[] = ordem.map(({ dominio: _d, elo: _e, ...b }, i) => ({
      posicao: i + 1,
      ...b,
      valor: valor(ordem[i]),
    }));
    return { lista: todas.slice(0, TAMANHO_LISTA), voce: todas.find((l) => l.proprio)! };
  };

  return {
    round: {
      nome: proprio.roundNome,
      dia: dia + 1, // para exibir: o primeiro dia é o 1
      dias: Math.ceil((proprio.roundFim.getTime() - proprio.roundInicio.getTime()) / (24 * MS_POR_HORA)),
    },
    total: base.length,
    dominio: classificar((b) => b.dominio),
    estratego: classificar((b) => b.elo),
  };
}
