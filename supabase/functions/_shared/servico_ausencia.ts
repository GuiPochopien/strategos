/**
 * Relatório de ausência: o que aconteceu desde a última ação do jogador.
 *
 * "Ausência" conta a partir da última ação aceita do próprio império (ler o estado não grava
 * nada, então abrir o app não zera o relatório). Traz os turnos ganhos e os perdidos por estar no
 * máximo, o desgaste dos dias que viraram, os ataques, as espionagens fracassadas e as
 * sabotagens sofridos e o fim da proteção ou da trégua. Tudo calculado pelas regras com o config do round.
 */
import {
  acumularTurnos,
  aplicarDesgaste,
  diaDoRound,
  type EstadoImperio,
  type RelogioTurnos,
  type Sql,
  turnosPerdidos,
} from "./deps.ts";
import { semImperio } from "./erros.ts";
import { sabotagemSofrida } from "./servico_combate.ts";
import { configPorId, imperioDoJogador } from "./repositorio.ts";

const MS_POR_HORA = 3_600_000;

export async function relatorioAusencia(sql: Sql, jogadorId: string, agora: Date) {
  const imp = await imperioDoJogador(sql, jogadorId, false);
  if (!imp) throw semImperio();
  const config = await configPorId(sql, imp.configId);

  const [ultima] = await sql`
    select criado_em from acoes where imperio_id = ${imp.id} and aceita and criado_em <= ${agora}
    order by criado_em desc, id desc limit 1`;
  const desde: Date = ultima?.criado_em ?? imp.entradaEm;
  // o estado e o relógio como a última ação os deixou (a formação de defesa não guarda estado)
  const [base] = await sql`
    select estado_depois from acoes
    where imperio_id = ${imp.id} and aceita and criado_em <= ${agora} and estado_depois ? 'relogio'
    order by criado_em desc, id desc limit 1`;
  const estadoBase = base?.estado_depois.estado as EstadoImperio | undefined;
  const relogioBase = base?.estado_depois.relogio as RelogioTurnos | undefined;

  const turnos = relogioBase
    ? {
      ganhos: acumularTurnos(config, relogioBase, agora.getTime()).turnos - relogioBase.turnos,
      perdidos: turnosPerdidos(config, relogioBase, agora.getTime()),
    }
    : { ganhos: 0, perdidos: 0 };

  // desgaste dos dias que viraram desde a última ação, aplicado ao estado que ela deixou
  const diaAgora = diaDoRound((agora.getTime() - imp.roundInicio.getTime()) / MS_POR_HORA);
  let desgaste = { dias: 0, prestigio: 0, muralha: 0, moral: 0 };
  if (estadoBase && estadoBase.desgasteDia < diaAgora) {
    const depois = aplicarDesgaste(config, estadoBase, diaAgora);
    desgaste = {
      dias: diaAgora - estadoBase.desgasteDia,
      prestigio: depois.prestigio - estadoBase.prestigio,
      muralha: depois.muralha - estadoBase.muralha,
      moral: depois.moral - estadoBase.moral,
    };
  }

  const ataques = await sql`
    select b.id::text as id, b.criado_em, b.tipo, b.atacante_venceu, b.relatorio,
           a.id::text as atacante_id, a.nome as atacante_nome
    from batalhas b join imperios a on a.id = b.atacante_id
    where b.defensor_id = ${imp.id} and b.criado_em > ${desde} and b.criado_em <= ${agora}
    order by b.criado_em desc, b.id desc`;
  const espionagens = await sql`
    select e.id::text as id, e.criado_em, i.id::text as espiao_id, i.nome as espiao_nome
    from espionagens e join imperios i on i.id = e.espiao_id
    where e.alvo_id = ${imp.id} and not e.sucesso and e.criado_em > ${desde} and e.criado_em <= ${agora}
    order by e.criado_em desc, e.id desc`;

  const sabotagens = await sql`
    select s.id::text as id, s.criado_em, s.sucesso, s.relatorio, i.id::text as sabotador_id, i.nome as sabotador_nome
    from sabotagens s join imperios i on i.id = s.sabotador_id
    where s.alvo_id = ${imp.id} and s.criado_em > ${desde} and s.criado_em <= ${agora}
    order by s.criado_em desc, s.id desc`;

  // exércitos que voltaram de um ataque enquanto o jogador estava fora (com o saque que trouxeram)
  const voltas = await sql`
    select m.id::text as id, m.volta_em, m.tropas, m.saque, d.id::text as alvo_id, d.nome as alvo_nome
    from marchas m join batalhas b on b.id = m.batalha_id join imperios d on d.id = b.defensor_id
    where m.imperio_id = ${imp.id} and m.volta_em > ${desde} and m.volta_em <= ${agora}
    order by m.volta_em desc, m.id desc`;

  const acabouEntre = (t: Date | null) => t !== null && t > desde && t <= agora;
  return {
    desde: desde.toISOString(),
    horas: (agora.getTime() - desde.getTime()) / MS_POR_HORA,
    turnos,
    desgaste,
    ataques: ataques.map((b) => ({
      id: b.id,
      em: b.criado_em.toISOString(),
      atacante: { id: b.atacante_id, nome: b.atacante_nome },
      tipo: b.tipo,
      venceu: !b.atacante_venceu,
      perdas: b.relatorio?.perdas?.defensor ?? {},
      // o que o atacante levou (recursos no saque, províncias na invasão)
      levou: {
        ouro: Number(b.relatorio?.ganhos?.ouro ?? 0),
        comida: Number(b.relatorio?.ganhos?.comida ?? 0),
        pedra: Number(b.relatorio?.ganhos?.pedra ?? 0),
        ferro: Number(b.relatorio?.ganhos?.ferro ?? 0),
        provincias: Number(b.relatorio?.ganhos?.provincias ?? 0),
      },
      prestigio: Number(b.relatorio?.prestigio?.defensor ?? 0),
    })),
    espionagensSofridas: espionagens.map((e) => ({
      id: e.id,
      em: e.criado_em.toISOString(),
      espiao: { id: e.espiao_id, nome: e.espiao_nome },
    })),
    sabotagensSofridas: sabotagens.map(sabotagemSofrida),
    exercitosVoltaram: voltas.map((m) => ({
      id: m.id,
      em: m.volta_em.toISOString(),
      alvo: { id: m.alvo_id, nome: m.alvo_nome },
      tropas: m.tropas,
      saque: m.saque,
    })),
    protecaoAcabou: acabouEntre(imp.protegidoAte),
    treguaAcabou: acabouEntre(imp.treguaAte),
  };
}
