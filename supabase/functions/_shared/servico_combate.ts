/**
 * Casos de uso de combate no servidor: alvos, ataque, espionagem, trégua, formação de
 * defesa e relatórios. As regras vêm de `pacotes/regras`; aqui só há leitura, trava,
 * sorteio da semente e gravação.
 *
 * O ataque trava atacante e defensor em ordem de id na mesma transação: dois ataques
 * ao mesmo alvo nunca rodam ao mesmo tempo, e cada um vê o alvo como o anterior deixou.
 */
import {
  alcance,
  type Config,
  criarSorteio,
  dominio,
  encerraAoEspionar,
  espacosPredefinicao,
  espionar,
  type EstadoImperio,
  forcaAtaqueEstimada,
  forcaExercito,
  formacaoAutomatica,
  formacaoDaCivilizacao,
  iniciarTregua,
  minutosDeRetorno,
  novaSemente,
  parecerFraco,
  prepararAtaque,
  resolverBatalha,
  sabotar,
  separarMarcha,
  type SituacaoAtaque,
  type Sql,
  validarPredefinicao,
} from "./deps.ts";
import { ErroServico, roundEncerrado, semImperio } from "./erros.ts";
import { lerPedidoCombate, type PedidoCombate } from "./pedidos.ts";
import {
  configPorId,
  DEFESA_DA_CIVILIZACAO,
  gravarMarcha,
  type Imperio,
  imperioDoJogador,
  imperioPorId,
  listaPredefinicoes,
  registrarAcao,
  salvarDadosCombate,
  salvarEstado,
  travarImperios,
} from "./repositorio.ts";
import { prepararImperio } from "./servico.ts";
import { estadoAgora } from "./servico_ranking.ts";
import { ehInimigo, imperiosDaAlianca, saoAliados, siglasDe } from "./servico_aliancas.ts";

const MS_POR_HORA = 3_600_000;

const horasEntre = (de: Date, ate: Date) => (ate.getTime() - de.getTime()) / MS_POR_HORA;

/** Início do dia atual do round (os dias contam de 24 em 24 h desde o início). */
function inicioDoDia(inicioRound: Date, agora: Date): Date {
  const dia = Math.floor(horasEntre(inicioRound, agora) / 24);
  return new Date(inicioRound.getTime() + dia * 24 * MS_POR_HORA);
}

const protegido = (imp: Imperio, agora: Date) => agora < imp.protegidoAte;
const emTregua = (imp: Imperio, agora: Date) => imp.treguaAte !== null && agora < imp.treguaAte;
const situacaoDeQuemAge = (imp: Imperio, agora: Date) => ({
  protegido: protegido(imp, agora),
  emTregua: emTregua(imp, agora),
});

/** Para a prévia e a resposta de espionar e sabotar: o que a ação encerra de quem age. */
const avisosEncerra = (e: { protecao: boolean; tregua: boolean }) => ({
  encerraProtecao: e.protecao,
  encerraTregua: e.tregua,
});

/** Espionar ou sabotar encerra agora a proteção de início e a trégua de quem age (regras: encerraAoEspionar). */
async function salvarEncerramentos(tx: Sql, imperioId: string, e: { protecao: boolean; tregua: boolean }, agora: Date) {
  if (!e.protecao && !e.tregua) return;
  await salvarDadosCombate(tx, imperioId, {
    ...(e.protecao ? { protegidoAte: agora } : {}),
    ...(e.tregua ? { treguaAte: agora } : {}),
  });
}

/** Sucesso de espionagem de `espiao` sobre `alvo` ainda válido em `agora`. */
async function espionouComSucesso(sql: Sql, config: Config, espiao: string, alvo: string, agora: Date) {
  const desde = new Date(agora.getTime() - config.espionagem.validadeHoras * MS_POR_HORA);
  const [r] = await sql`
    select 1 from espionagens
    where espiao_id = ${espiao} and alvo_id = ${alvo} and sucesso and criado_em > ${desde} and criado_em <= ${agora}
    limit 1`;
  return Boolean(r);
}

/**
 * Composição do alvo no último relatório bem-sucedido ainda válido de `espiao` ou de alguém da aliança dele (decisão
 * 35: os relatórios são divididos), ou null.
 */
async function composicaoConhecida(sql: Sql, config: Config, espiao: string, alvo: string, agora: Date) {
  const desde = new Date(agora.getTime() - config.espionagem.validadeHoras * MS_POR_HORA);
  // decisão 50: a composição só vem dos próprios espiões (o aliado vê só o resumo)
  const [r] = await sql`
    select relatorio->'composicao' as composicao from espionagens
    where espiao_id = ${espiao} and alvo_id = ${alvo} and sucesso and criado_em > ${desde} and criado_em <= ${agora}
    order by criado_em desc, id desc limit 1`;
  return (r?.composicao ?? null) as Record<string, number> | null;
}

async function situacaoDoAtaque(
  sql: Sql,
  config: Config,
  atk: Imperio,
  def: Imperio,
  agora: Date,
): Promise<SituacaoAtaque> {
  const [ultimo] = await sql`
    select max(criado_em) as em from batalhas where defensor_id = ${def.id} and criado_em <= ${agora}`;
  const [invasao] = await sql`
    select max(criado_em) as em from batalhas
    where defensor_id = ${def.id} and atacante_id = ${atk.id} and tipo = 'invasao' and atacante_venceu
      and criado_em <= ${agora}`;
  const [hoje] = await sql`
    select count(*)::int as n from batalhas
    where defensor_id = ${def.id} and criado_em >= ${inicioDoDia(atk.roundInicio, agora)} and criado_em <= ${agora}`;
  return {
    formacaoDefesa: def.formacaoDefesa,
    tropasDefesa: def.tropasDefesa,
    atacanteEspionouAlvo: await espionouComSucesso(sql, config, atk.id, def.id, agora),
    defensorEspionouAtacante: await espionouComSucesso(sql, config, def.id, atk.id, agora),
    horasDesdeAtaqueAoDefensor: ultimo.em ? horasEntre(ultimo.em, agora) : null,
    horasDesdeInvasaoAoAlvo: invasao.em ? horasEntre(invasao.em, agora) : null,
    ataquesSofridosHoje: hoje.n,
    horasAteAmanha: 24 - horasEntre(inicioDoDia(atk.roundInicio, agora), agora),
    atacanteProtegido: protegido(atk, agora),
    atacanteEmTregua: emTregua(atk, agora),
    defensorProtegido: protegido(def, agora),
    defensorEmTregua: emTregua(def, agora),
    defensorTreino: def.treino,
    elo: {
      atacante: { elo: atk.elo, batalhas: atk.nBatalhas },
      defensor: { elo: def.elo, batalhas: def.nBatalhas },
    },
    // estratagemas: a marcha forçada do atacante e a muralha temporária do defensor
    marchaForcada: atk.ativos.marchaForcada,
    contraInimigo: await ehInimigo(sql, atk.id, def.id),
    muralhaTemporariaDefensor: def.ativos.fortificadoAte !== null && agora.getTime() < def.ativos.fortificadoAte
      ? config.estratagemas.fortificar.muralhaTemporaria
      : 0,
  };
}

/** O último relatório válido do atacante sobre o alvo foi enganado pelo "parecer fraco" do alvo. */
async function atacouEnganado(sql: Sql, config: Config, atk: string, def: string, agora: Date): Promise<boolean> {
  const desde = new Date(agora.getTime() - config.espionagem.validadeHoras * MS_POR_HORA);
  const [e] = await sql`
    select coalesce((relatorio->>'enganado')::boolean, false) as enganado from espionagens
    where espiao_id = ${atk} and alvo_id = ${def} and sucesso and criado_em > ${desde} and criado_em <= ${agora}
    order by criado_em desc limit 1`;
  return Boolean(e?.enganado);
}

/** Decisão 35: aliados não se atacam, não se espionam nem se sabotam (`aliancas.ataque_entre_membros`). */
async function recusaEntreAliados(sql: Sql, config: Config, a: string, b: string) {
  if (config.aliancas.ataqueEntreMembros || !(await saoAliados(sql, a, b))) return null;
  return recusa("aliado", "esse império é da sua aliança");
}

/** Resposta das ações de combate: ok com os dados da ação, ou a recusa. */
export type RespostaCombate =
  & { confirmada: boolean; pedido: PedidoCombate | null }
  & ({ ok: true; [k: string]: unknown } | { ok: false; motivo: string; mensagem: string });

function recusa(motivo: string, mensagem: string) {
  return { ok: false as const, motivo, mensagem };
}

/**
 * Prévia (`confirmar = false`) ou execução de uma ação de combate. A prévia mostra só
 * custos, recusas e a força estimada do próprio ataque (feita só com o que o atacante já
 * sabe), nunca nada novo sobre o alvo (força, tropas, resultado da espionagem).
 */
export async function acaoCombate(
  sql: Sql,
  jogadorId: string,
  corpo: unknown,
  agora: Date,
  confirmar: boolean,
): Promise<RespostaCombate> {
  let pedido: PedidoCombate;
  try {
    pedido = lerPedidoCombate(corpo);
  } catch (e) {
    if (!(e instanceof ErroServico) || e.codigo !== "pedido_invalido") throw e;
    // o pedido malformado também fica no histórico quando confirmado
    const r = { confirmada: confirmar, pedido: null, ...recusa("pedido_invalido", e.message) };
    if (confirmar) {
      await sql.begin(async (tx) => {
        const imp = await imperioDoJogador(tx as unknown as Sql, jogadorId, true);
        if (!imp) throw semImperio();
        await registrar(tx as unknown as Sql, imp, jogadorId, "invalida", corpo, r, 0, {}, null, agora);
      });
    }
    return r;
  }

  const executar = async (tx: Sql): Promise<RespostaCombate> => {
    const proprio = await imperioDoJogador(tx, jogadorId, false);
    if (!proprio) throw semImperio();
    if (agora >= proprio.roundFim) throw roundEncerrado();
    const base = { confirmada: confirmar, pedido };
    switch (pedido.acao) {
      case "atacar":
        return { ...base, ...await atacar(tx, jogadorId, proprio, pedido, corpo, agora, confirmar) };
      case "espionar":
        return { ...base, ...await espionarAlvo(tx, jogadorId, proprio, pedido, corpo, agora, confirmar) };
      case "sabotar":
        return { ...base, ...await sabotarAlvo(tx, jogadorId, proprio, pedido, corpo, agora, confirmar) };
      case "tregua":
        return { ...base, ...await tregua(tx, jogadorId, proprio, corpo, agora, confirmar) };
      case "parecer_fraco":
        return { ...base, ...await enganar(tx, jogadorId, proprio, corpo, agora, confirmar) };
      case "formacao_defesa":
        return { ...base, ...await formacaoDefesa(tx, jogadorId, proprio, pedido, corpo, agora, confirmar) };
      case "predefinicao":
        return { ...base, ...await predefinicao(tx, jogadorId, proprio, pedido, corpo, agora, confirmar) };
    }
  };
  if (!confirmar) return await executar(sql);
  return await sql.begin((tx) => executar(tx as unknown as Sql)) as RespostaCombate;
}

async function registrar(
  sql: Sql,
  imp: Imperio,
  jogadorId: string,
  tipo: string,
  pedido: unknown,
  resposta: { ok: boolean },
  turnosGastos: number,
  estadoAntes: unknown,
  estadoDepois: unknown | null,
  agora: Date,
): Promise<string> {
  const { confirmada: _c, pedido: _p, ...resultado } = resposta as Record<string, unknown>;
  return await registrarAcao(sql, {
    roundId: imp.roundId,
    imperioId: imp.id,
    jogadorId,
    configId: imp.configId,
    tipo,
    pedido: pedido ?? null,
    aceita: resposta.ok,
    resultado,
    turnosGastos,
    estadoAntes,
    estadoDepois: resposta.ok ? estadoDepois : null,
    em: agora,
  });
}

/** Alvo de outra ação: outro império do mesmo round. */
async function carregarAlvo(sql: Sql, proprio: Imperio, alvoId: string, travar: boolean) {
  if (alvoId === proprio.id) return null;
  const alvo = await imperioPorId(sql, alvoId, travar);
  return alvo && alvo.roundId === proprio.roundId ? alvo : null;
}

async function atacar(
  tx: Sql,
  jogadorId: string,
  proprio: Imperio,
  pedido: Extract<PedidoCombate, { acao: "atacar" }>,
  corpo: unknown,
  agora: Date,
  confirmar: boolean,
) {
  const alvoValido = await carregarAlvo(tx, proprio, pedido.alvo, false);
  const config = await configPorId(tx, proprio.configId);
  if (!alvoValido) {
    const r = recusa("alvo_invalido", "esse império não está no seu round");
    if (confirmar) await registrar(tx, proprio, jogadorId, "atacar", corpo, r, 0, {}, null, agora);
    return r;
  }
  const aliado = await recusaEntreAliados(tx, config, proprio.id, alvoValido.id);
  if (aliado) {
    if (confirmar) await registrar(tx, proprio, jogadorId, "atacar", corpo, aliado, 0, {}, null, agora);
    return aliado;
  }
  // Trava os dois em ordem de id e relê, para ver o estado deixado por quem veio antes.
  if (confirmar) await travarImperios(tx, [proprio.id, alvoValido.id]);
  const atk = (await imperioPorId(tx, proprio.id, false))!;
  const def = (await imperioPorId(tx, alvoValido.id, false))!;
  const a = await prepararImperio(tx, config, atk, agora);
  const d = await prepararImperio(tx, config, def, agora);
  const situacao = await situacaoDoAtaque(tx, config, atk, def, agora);
  // decisão 34: sem formações gerais, a da civilização vale sozinha se as tropas enviadas a atendem
  let formacao = config.combate.formacoesGerais
    ? pedido.formacao
    : formacaoAutomatica(config, atk.estado.civilizacao, "ataque", pedido.tropas);
  let regras = { tipo: pedido.tipo, tropas: pedido.tropas, formacao };
  const opcoesRetorno = { marchaForcada: atk.ativos.marchaForcada, alvoTreino: def.treino };

  let preparado = prepararAtaque(config, a.estado, a.ctx, d.estado, situacao, regras);
  if (!preparado.ok && formacao !== null && !config.combate.formacoesGerais) {
    // a formação automática tem custo (os mercenários de Cartago): sem ouro para ela, ataca sem a formação
    const sem = prepararAtaque(config, a.estado, a.ctx, d.estado, situacao, { ...regras, formacao: null });
    if (sem.ok) [preparado, formacao, regras] = [sem, null, { ...regras, formacao: null }];
  }
  const antes = { estado: a.estado, relogio: a.relogio };
  if (!preparado.ok) {
    const r = recusa(preparado.motivo, preparado.mensagem);
    if (confirmar) await registrar(tx, atk, jogadorId, "atacar", corpo, r, 0, antes, null, agora);
    return r;
  }
  const previa = {
    ok: true as const,
    custo: preparado.custo,
    producao: preparado.producao,
    turnosGastos: preparado.turnosGastos,
    encerraProtecao: preparado.encerraProtecao,
    encerraTregua: preparado.encerraTregua, // decisão 50: atacar em trégua encerra a trégua
    // As tropas que sobreviverem voltam em marcha (e trazem o saque); até lá não defendem.
    minutosRetorno: minutosDeRetorno(config, preparado.enviadas, opcoesRetorno),
    // Só com o que o atacante já sabe (as próprias tropas e o relatório do espião dele).
    forcaAtaqueEstimada: forcaAtaqueEstimada(
      config,
      preparado,
      formacao,
      await composicaoConhecida(tx, config, atk.id, def.id, agora),
      situacao.atacanteEspionouAlvo,
      a.ctx.clima,
    ),
  };
  if (!confirmar) return previa;

  const semente = novaSemente();
  const b = resolverBatalha(config, preparado, a.ctx, d.estado, situacao, regras, criarSorteio(semente));
  // decisão 42: o atacante atacou com um relatório enganado (o alvo parecia fraco); depois do ataque os dois sabem
  if (await atacouEnganado(tx, config, atk.id, def.id, agora)) b.relatorio.enganoFuncionou = true;
  // os sobreviventes e o saque saem do atacante e voltam em marcha
  const { atacante, marcha } = separarMarcha(config, b, opcoesRetorno);
  await salvarEstado(tx, atk.id, atacante, a.relogio.calculadosEm, a.entregues);
  await salvarEstado(tx, def.id, b.defensor, d.relogio.calculadosEm, d.entregues);
  await salvarDadosCombate(tx, atk.id, {
    elo: b.elo.atacante.elo,
    nBatalhas: b.elo.atacante.batalhas,
    ...(preparado.encerraProtecao ? { protegidoAte: agora } : {}),
    ...(preparado.encerraTregua ? { treguaAte: agora } : {}),
    ...(atk.ativos.marchaForcada ? { marchaForcada: false } : {}), // a marcha forçada foi usada
  });
  await salvarDadosCombate(tx, def.id, { elo: b.elo.defensor.elo, nBatalhas: b.elo.defensor.batalhas });

  const voltaEm = new Date(agora.getTime() + marcha.minutos * 60_000);
  const resposta = { ...previa, relatorio: b.relatorio, voltaEm: voltaEm.toISOString() };
  const acaoId = await registrar(tx, atk, jogadorId, "atacar", corpo, resposta, preparado.turnosGastos, antes, {
    estado: atacante,
    relogio: { ...a.relogio, turnos: atacante.turnos },
  }, agora);
  const [batalha] = await tx`
    insert into batalhas (round_id, acao_id, atacante_id, defensor_id, tipo, formacao_ataque, formacao_defesa, razao,
                          atacante_venceu, perdas, ganhos, semente, relatorio, defensor_antes, defensor_depois, criado_em)
    values (${atk.roundId}, ${acaoId}, ${atk.id}, ${def.id}, ${pedido.tipo}, ${b.relatorio.formacaoAtaque},
            ${b.relatorio.formacaoDefesa}, ${b.relatorio.razao}, ${b.relatorio.atacanteVenceu},
            ${tx.json(b.relatorio.perdas as never)}, ${tx.json(b.relatorio.ganhos as never)}, ${semente},
            ${tx.json(b.relatorio as never)}, ${tx.json({ estado: d.estado, relogio: d.relogio } as never)},
            ${tx.json({ estado: b.defensor, relogio: d.relogio } as never)}, ${agora})
    returning id::text`;
  if (Object.keys(marcha.tropas).length > 0 || Object.values(marcha.saque).some((v) => v > 0)) {
    await gravarMarcha(tx, { roundId: atk.roundId, imperioId: atk.id, batalhaId: batalha.id, ...marcha }, voltaEm);
  }
  return { ...resposta, batalhaId: batalha.id };
}

async function espionarAlvo(
  tx: Sql,
  jogadorId: string,
  proprio: Imperio,
  pedido: Extract<PedidoCombate, { acao: "espionar" }>,
  corpo: unknown,
  agora: Date,
  confirmar: boolean,
) {
  const config = await configPorId(tx, proprio.configId);
  const alvoValido = await carregarAlvo(tx, proprio, pedido.alvo, false);
  if (!alvoValido) {
    const r = recusa("alvo_invalido", "esse império não está no seu round");
    if (confirmar) await registrar(tx, proprio, jogadorId, "espionar", corpo, r, 0, {}, null, agora);
    return r;
  }
  const aliado = await recusaEntreAliados(tx, config, proprio.id, alvoValido.id);
  if (aliado) {
    if (confirmar) await registrar(tx, proprio, jogadorId, "espionar", corpo, aliado, 0, {}, null, agora);
    return aliado;
  }
  // trava os dois em ordem de id: o sucesso pode consumir os espiões duplos do alvo
  if (confirmar) await travarImperios(tx, [proprio.id, alvoValido.id]);
  const espiao = (await imperioPorId(tx, proprio.id, false))!;
  const alvo = (await imperioPorId(tx, alvoValido.id, false))!;
  const e = await prepararImperio(tx, config, espiao, agora);
  const d = await prepararImperio(tx, config, alvo, agora);
  const semente = novaSemente();
  const duplos = alvo.ativos.espioesDuplos;
  // decisão 42: o alvo pode estar parecendo fraco (contra império de treino, erro extra e engano não valem)
  const engano = { parecendoFraco: alvo.fracoAte !== null && agora < alvo.fracoAte, treino: alvo.treino };
  const r = espionar(config, e.estado, e.ctx, d.estado, alvo.formacaoDefesa, criarSorteio(semente), duplos, engano);
  const antes = { estado: e.estado, relogio: e.relogio };
  if (!r.ok) {
    const resposta = recusa(r.motivo, r.mensagem);
    if (confirmar) await registrar(tx, espiao, jogadorId, "espionar", corpo, resposta, 0, antes, null, agora);
    return resposta;
  }
  const encerra = encerraAoEspionar(config, situacaoDeQuemAge(espiao, agora), alvo.treino);
  // A prévia diz só o custo (e o que encerra): o resultado depende do sorteio e do alvo.
  if (!confirmar) return { ok: true as const, turnosGastos: r.turnosGastos, ...avisosEncerra(encerra) };

  await salvarEstado(tx, espiao.id, r.espiao, e.relogio.calculadosEm, e.entregues);
  if (duplos) await salvarDadosCombate(tx, alvo.id, { espioesDuplos: false });
  await salvarEncerramentos(tx, espiao.id, encerra, agora);
  const resposta = {
    ok: true as const,
    turnosGastos: r.turnosGastos,
    ...avisosEncerra(encerra),
    producao: r.producao,
    // o espião nunca sabe que foi enganado (fica só no banco, para a notícia de quem enganou)
    relatorio: { ...r.relatorio, enganado: undefined },
  };
  const acaoId = await registrar(tx, espiao, jogadorId, "espionar", corpo, resposta, r.turnosGastos, antes, {
    estado: r.espiao,
    relogio: { ...e.relogio, turnos: r.espiao.turnos },
  }, agora);
  await tx`
    insert into espionagens (round_id, acao_id, espiao_id, alvo_id, sucesso, relatorio, semente, criado_em)
    values (${espiao.roundId}, ${acaoId}, ${espiao.id}, ${alvo.id}, ${r.relatorio.sucesso},
            ${tx.json(r.relatorio as never)}, ${semente}, ${agora})`;
  return resposta;
}

/**
 * Sabotagem: como a espionagem, mas quem está protegido ou em trégua não pode ser sabotado
 * (é um dano, como o ataque). Confirmada, trava sabotador e alvo em ordem de id, porque o
 * sucesso grava o fim da sabotagem na linha do alvo.
 */
async function sabotarAlvo(
  tx: Sql,
  jogadorId: string,
  proprio: Imperio,
  pedido: Extract<PedidoCombate, { acao: "sabotar" }>,
  corpo: unknown,
  agora: Date,
  confirmar: boolean,
) {
  const config = await configPorId(tx, proprio.configId);
  const alvoValido = await carregarAlvo(tx, proprio, pedido.alvo, false);
  if (!alvoValido) {
    const r = recusa("alvo_invalido", "esse império não está no seu round");
    if (confirmar) await registrar(tx, proprio, jogadorId, "sabotar", corpo, r, 0, {}, null, agora);
    return r;
  }
  const aliado = await recusaEntreAliados(tx, config, proprio.id, alvoValido.id);
  if (aliado) {
    if (confirmar) await registrar(tx, proprio, jogadorId, "sabotar", corpo, aliado, 0, {}, null, agora);
    return aliado;
  }
  if (confirmar) await travarImperios(tx, [proprio.id, alvoValido.id]);
  const sab = (await imperioPorId(tx, proprio.id, false))!;
  const alvo = (await imperioPorId(tx, alvoValido.id, false))!;
  const bloqueio = protegido(alvo, agora)
    ? recusa("alvo_protegido", "esse império ainda está sob proteção de iniciante")
    : emTregua(alvo, agora)
    ? recusa("alvo_em_tregua", "esse império está em trégua")
    : null;
  if (bloqueio) {
    if (confirmar) await registrar(tx, sab, jogadorId, "sabotar", corpo, bloqueio, 0, {}, null, agora);
    return bloqueio;
  }
  const s = await prepararImperio(tx, config, sab, agora);
  const d = await prepararImperio(tx, config, alvo, agora);
  const semente = novaSemente();
  const duplos = alvo.ativos.espioesDuplos;
  const r = sabotar(config, s.estado, s.ctx, d.estado, criarSorteio(semente), duplos);
  const antes = { estado: s.estado, relogio: s.relogio };
  if (!r.ok) {
    const resposta = recusa(r.motivo, r.mensagem);
    if (confirmar) await registrar(tx, sab, jogadorId, "sabotar", corpo, resposta, 0, antes, null, agora);
    return resposta;
  }
  const encerra = encerraAoEspionar(config, situacaoDeQuemAge(sab, agora), alvo.treino);
  // A prévia diz só o custo (e o que encerra): o resultado depende do sorteio e do alvo.
  if (!confirmar) return { ok: true as const, turnosGastos: r.turnosGastos, ...avisosEncerra(encerra) };

  await salvarEstado(tx, sab.id, r.sabotador, s.relogio.calculadosEm, s.entregues);
  if (duplos) await salvarDadosCombate(tx, alvo.id, { espioesDuplos: false });
  await salvarEncerramentos(tx, sab.id, encerra, agora);
  let sabotadaAte: string | null = null;
  if (r.relatorio.sucesso) {
    const fim = new Date(agora.getTime() + r.relatorio.duracaoHoras! * MS_POR_HORA);
    // não somam: a nova só renova (e nunca encurta uma que dure mais)
    const novoFim = alvo.sabotadaAte && alvo.sabotadaAte > fim ? alvo.sabotadaAte : fim;
    await salvarDadosCombate(tx, alvo.id, { sabotadaAte: novoFim });
    sabotadaAte = novoFim.toISOString();
  }
  const resposta = {
    ok: true as const,
    turnosGastos: r.turnosGastos,
    ...avisosEncerra(encerra),
    producao: r.producao,
    relatorio: { ...r.relatorio, sabotadaAte },
  };
  const acaoId = await registrar(tx, sab, jogadorId, "sabotar", corpo, resposta, r.turnosGastos, antes, {
    estado: r.sabotador,
    relogio: { ...s.relogio, turnos: r.sabotador.turnos },
  }, agora);
  await tx`
    insert into sabotagens (round_id, acao_id, sabotador_id, alvo_id, sucesso, relatorio, semente, criado_em)
    values (${sab.roundId}, ${acaoId}, ${sab.id}, ${alvo.id}, ${r.relatorio.sucesso},
            ${tx.json(resposta.relatorio as never)}, ${semente}, ${agora})`;
  return resposta;
}

async function tregua(tx: Sql, jogadorId: string, proprio: Imperio, corpo: unknown, agora: Date, confirmar: boolean) {
  const imp = confirmar ? (await imperioDoJogador(tx, jogadorId, true))! : proprio;
  const config = await configPorId(tx, imp.configId);
  const p = await prepararImperio(tx, config, imp, agora);
  const [hoje] = await tx`
    select count(*)::int as n from acoes
    where imperio_id = ${imp.id} and tipo = 'tregua' and aceita
      and criado_em >= ${inicioDoDia(imp.roundInicio, agora)} and criado_em <= ${agora}`;
  const r = iniciarTregua(config, p.estado, {
    protegido: protegido(imp, agora),
    emTregua: emTregua(imp, agora),
    horasDesdeFimUltima: imp.treguaAte && imp.treguaAte <= agora ? horasEntre(imp.treguaAte, agora) : null,
    treguasHoje: hoje.n,
  });
  const antes = { estado: p.estado, relogio: p.relogio, treguaAte: imp.treguaAte };
  if (!r.ok) {
    const resposta = recusa(r.motivo, r.mensagem);
    if (confirmar) await registrar(tx, imp, jogadorId, "tregua", corpo, resposta, 0, antes, null, agora);
    return resposta;
  }
  const treguaAte = new Date(agora.getTime() + r.duracaoHoras * MS_POR_HORA);
  const resposta = {
    ok: true as const,
    custo: r.custo,
    duracaoHoras: r.duracaoHoras,
    treguaAte: treguaAte.toISOString(),
  };
  if (!confirmar) return resposta;
  await salvarEstado(tx, imp.id, r.estado, p.relogio.calculadosEm, p.entregues);
  await salvarDadosCombate(tx, imp.id, { treguaAte });
  await registrar(tx, imp, jogadorId, "tregua", corpo, resposta, 0, antes, {
    estado: r.estado,
    relogio: p.relogio,
    treguaAte,
  }, agora);
  return resposta;
}

/**
 * Parecer fraco (decisão 42): gasta energia e, por algumas horas, quem espiona o império vê metade da força dele
 * (menos os espiões com chance alta, que veem a verdade). A batalha usa a força real.
 */
async function enganar(tx: Sql, jogadorId: string, proprio: Imperio, corpo: unknown, agora: Date, confirmar: boolean) {
  const imp = confirmar ? (await imperioDoJogador(tx, jogadorId, true))! : proprio;
  const config = await configPorId(tx, imp.configId);
  const p = await prepararImperio(tx, config, imp, agora);
  const r = parecerFraco(config, p.estado, agora.getTime(), imp.fracoAte?.getTime() ?? null);
  const antes = { estado: p.estado, relogio: p.relogio, fracoAte: imp.fracoAte };
  if (!r.ok) {
    const resposta = recusa(r.motivo, r.mensagem);
    if (confirmar) await registrar(tx, imp, jogadorId, "parecer_fraco", corpo, resposta, 0, antes, null, agora);
    return resposta;
  }
  const fracoAte = new Date(agora.getTime() + r.horas * MS_POR_HORA);
  const resposta = {
    ok: true as const,
    energiaGasta: r.energiaGasta,
    turnosGastos: r.energiaGasta,
    fracoAte: fracoAte.toISOString(),
  };
  if (!confirmar) return resposta;
  await salvarEstado(tx, imp.id, r.estado, p.relogio.calculadosEm, p.entregues);
  await salvarDadosCombate(tx, imp.id, { fracoAte });
  await registrar(tx, imp, jogadorId, "parecer_fraco", corpo, resposta, r.energiaGasta, antes, {
    estado: r.estado,
    relogio: p.relogio,
    fracoAte,
  }, agora);
  return resposta;
}

/**
 * Escolhe a defesa em uso: todas as tropas sem formação (null), todas com a formação da civilização, ou uma
 * predefinição de defesa salva. Não gasta turnos.
 */
async function formacaoDefesa(
  tx: Sql,
  jogadorId: string,
  proprio: Imperio,
  pedido: Extract<PedidoCombate, { acao: "formacao_defesa" }>,
  corpo: unknown,
  agora: Date,
  confirmar: boolean,
) {
  const imp = confirmar ? (await imperioDoJogador(tx, jogadorId, true))! : proprio;
  const config = await configPorId(tx, imp.configId);
  const antes = { defesaAtiva: imp.defesaAtiva };
  const invalida = pedido.posicao === "civilizacao"
    ? (formacaoDaCivilizacao(config, imp.estado.civilizacao, "defesa")
      ? null
      : "sua civilização não tem formação de defesa")
    : pedido.posicao !== null && !imp.predefinicoes.defesa?.[pedido.posicao]
    ? "escolha uma predefinição de defesa salva"
    : null;
  if (invalida) {
    const r = recusa("pedido_invalido", invalida);
    if (confirmar) await registrar(tx, imp, jogadorId, "formacao_defesa", corpo, r, 0, antes, null, agora);
    return r;
  }
  const defesaAtiva = pedido.posicao === "civilizacao" ? DEFESA_DA_CIVILIZACAO : pedido.posicao;
  const resposta = { ok: true as const, defesaAtiva };
  if (!confirmar) return resposta;
  await salvarDadosCombate(tx, imp.id, { defesaAtiva });
  await registrar(tx, imp, jogadorId, "formacao_defesa", corpo, resposta, 0, antes, { defesaAtiva }, agora);
  return resposta;
}

/**
 * Decisão 49: a composição só se monta com as tropas em casa na hora de salvar (depois, se algumas morrerem, luta só o
 * que houver em casa). Devolve o motivo da recusa, ou null.
 */
function acimaDoQueTem(pedidas: Record<string, number>, emCasa: Record<string, number>): string | null {
  for (const [tipo, q] of Object.entries(pedidas)) {
    if (q > (emCasa[tipo] ?? 0)) return `você tem só ${emCasa[tipo] ?? 0} de ${tipo} em casa`;
  }
  return null;
}

/**
 * Salva ou apaga uma predefinição de ataque ou de defesa (não gasta turnos). Uma defesa salva passa a defender o
 * império se nada estiver escolhido (todas as tropas); apagar a defesa em uso volta para todas as tropas.
 */
async function predefinicao(
  tx: Sql,
  jogadorId: string,
  proprio: Imperio,
  pedido: Extract<PedidoCombate, { acao: "predefinicao" }>,
  corpo: unknown,
  agora: Date,
  confirmar: boolean,
) {
  const imp = confirmar ? (await imperioDoJogador(tx, jogadorId, true))! : proprio;
  const config = await configPorId(tx, imp.configId);
  const antes = { predefinicoes: imp.predefinicoes, defesaAtiva: imp.defesaAtiva };
  const p = pedido.predefinicao;
  const limite = espacosPredefinicao(config, imp.estado.civilizacao, pedido.papel);
  const invalida = p === null
    ? (pedido.posicao >= 0 && pedido.posicao < limite ? null : "posição inválida")
    : validarPredefinicao(
      config,
      imp.estado.civilizacao,
      pedido.posicao,
      // decisão 34: a montagem é só de tropas (a formação da civilização vale sozinha)
      config.combate.formacoesGerais ? p : { ...p, formacao: null },
    ) ?? acimaDoQueTem(p.tropas, estadoAgora(config, imp, agora).tropas);
  if (invalida) {
    const r = recusa("pedido_invalido", invalida);
    if (confirmar) await registrar(tx, imp, jogadorId, "predefinicao", corpo, r, 0, antes, null, agora);
    return r;
  }
  const lista = listaPredefinicoes(config, imp);
  lista[pedido.papel][pedido.posicao] = p &&
    {
      ...p,
      formacao: config.combate.formacoesGerais ? p.formacao : null,
      tropas: Object.fromEntries(Object.entries(p.tropas).filter(([, q]) => q > 0)),
    };
  let defesaAtiva = imp.defesaAtiva;
  if (pedido.papel === "defesa") {
    if (defesaAtiva === pedido.posicao && p === null) defesaAtiva = null;
    if (defesaAtiva === null && p !== null) defesaAtiva = pedido.posicao;
  }
  const resposta = { ok: true as const, predefinicoes: lista, defesaAtiva };
  if (!confirmar) return resposta;
  await salvarDadosCombate(tx, imp.id, { predefinicoes: lista, defesaAtiva });
  await registrar(
    tx,
    imp,
    jogadorId,
    "predefinicao",
    corpo,
    resposta,
    0,
    antes,
    { predefinicoes: lista, defesaAtiva },
    agora,
  );
  return resposta;
}

/**
 * Impérios do round que o jogador pode espionar ou atacar, com o que é público (nome, civilização, províncias,
 * prestígio), a força só como comparação (mais fraco, parecido, mais forte) e o relatório de espionagem dele, se ainda
 * valer. Sem busca: no alcance, os mais perto no Domínio (`alvos.acima` acima e `alvos.abaixo` abaixo) e os impérios
 * de treino. Com `corpo.busca`: os impérios do round todo com esse pedaço no nome (fora do alcance, sem atacar).
 */
export async function listarAlvos(sql: Sql, jogadorId: string, agora: Date, corpo?: unknown) {
  const imp = await imperioDoJogador(sql, jogadorId, false);
  if (!imp) throw semImperio();
  const config = await configPorId(sql, imp.configId);
  const busca =
    typeof corpo === "object" && corpo !== null && typeof (corpo as Record<string, unknown>).busca === "string"
      ? ((corpo as Record<string, unknown>).busca as string).trim().slice(0, 30)
      : "";
  const proprio = estadoAgora(config, imp, agora);
  const { min, max } = alcance(config, proprio.provincias);
  const todas = await sql`
    select i.id::text as id, i.nome, i.civilizacao, i.provincias, i.prestigio, i.treino, i.elo,
           i.protegido_ate, i.tregua_ate, j.nome_exibicao
    from imperios i left join jogadores j on j.id = i.jogador_id
    where i.round_id = ${imp.roundId} and i.id <> ${imp.id} and i.entrada_em <= ${agora}
      and (${busca} = '' or i.nome ilike ${"%" + busca.replace(/[%_\\]/g, "\\$&") + "%"})
    order by i.id`;
  // o estado de cada um até agora (províncias, Domínio e força como o dono veria)
  const estados = new Map<string, EstadoImperio>();
  for (const l of todas) estados.set(l.id, estadoAgora(config, (await imperioPorId(sql, l.id, false))!, agora));
  const noAlcance = (id: string) => {
    const p = estados.get(id)!.provincias;
    return p >= min && p <= max;
  };
  let linhas;
  if (busca !== "") {
    linhas = todas.slice(0, config.alvos.buscaMaximo);
  } else {
    const meu = dominio(config, proprio);
    const d = (id: string) => dominio(config, estados.get(id)!);
    const jogadores = todas.filter((l) => !l.treino && noAlcance(l.id));
    const acima = jogadores.filter((l) => d(l.id) >= meu).sort((a, b) => d(a.id) - d(b.id)).slice(
      0,
      config.alvos.acima,
    );
    const abaixo = jogadores.filter((l) => d(l.id) < meu).sort((a, b) => d(b.id) - d(a.id)).slice(
      0,
      config.alvos.abaixo,
    );
    const treino = todas.filter((l) => l.treino && noAlcance(l.id));
    linhas = [...acima.reverse(), ...abaixo, ...treino];
  }
  const minhaForca = forcaExercito(config, proprio);
  const comparar = (e: EstadoImperio) => {
    const r = forcaExercito(config, e) / Math.max(minhaForca, 1e-9);
    return minhaForca <= 0
      ? (forcaExercito(config, e) > 0 ? "mais_forte" : "parecido")
      : r < config.alvos.parecidoDe
      ? "mais_fraco"
      : r > config.alvos.parecidoAte
      ? "mais_forte"
      : "parecido";
  };
  const desde = new Date(agora.getTime() - config.espionagem.validadeHoras * MS_POR_HORA);
  // decisão 35: as espionagens da aliança valem para todos os membros (a mais recente de cada alvo)
  const equipe = await imperiosDaAlianca(sql, imp.id);
  const relatorios = new Map<string, { em: Date; relatorio: unknown; por: string | null }>();
  for (
    const e of await sql`
    select distinct on (e.alvo_id) e.alvo_id::text as alvo, e.criado_em, e.relatorio - 'enganado' as relatorio,
           e.espiao_id::text as espiao,
           i.nome as espiao_nome
    from espionagens e join imperios i on i.id = e.espiao_id
    where e.espiao_id in ${sql(equipe)} and e.sucesso and e.criado_em > ${desde} and e.criado_em <= ${agora}
    order by e.alvo_id, e.criado_em desc`
  ) {
    const proprio = e.espiao === imp.id;
    relatorios.set(e.alvo, {
      em: e.criado_em,
      // decisão 50: o aliado recebe só o resumo (a força da defesa), sem as tropas, a formação e a marcha
      relatorio: proprio ? e.relatorio : {
        ...e.relatorio,
        composicao: null,
        formacaoDefesa: null,
        emMarcha: null,
        resumo: true,
      },
      por: proprio ? null : e.espiao_nome,
    });
  }
  const siglas = await siglasDe(sql, [imp.id, ...linhas.map((l) => l.id)]);
  const minhaAlianca = siglas.get(imp.id)?.id ?? null;
  return {
    alcance: { min: Math.ceil(min), max: Math.floor(max) },
    busca: busca === "" ? null : busca,
    // espionar e sabotar também só no alcance (o app apaga os botões dos outros)
    espionagemSoNoAlcance: config.espionagem.soNoAlcance,
    alvos: linhas.map((l) => {
      const esp = relatorios.get(l.id);
      return {
        id: l.id,
        nome: l.nome,
        dono: l.treino ? null : l.nome_exibicao,
        treino: l.treino,
        civilizacao: l.civilizacao,
        civilizacaoNome: config.civilizacoes[l.civilizacao]?.nome ?? l.civilizacao,
        provincias: estados.get(l.id)!.provincias,
        prestigio: Math.floor(estados.get(l.id)!.prestigio),
        // os números dos rankings (públicos), para o app ordenar por Domínio ou Estratego (decisão 48)
        dominio: Math.floor(dominio(config, estados.get(l.id)!)),
        elo: Math.round(l.elo),
        noAlcance: noAlcance(l.id),
        /** A força do exército dele comparada com a sua (nunca o número). */
        forca: comparar(estados.get(l.id)!),
        protegido: agora < l.protegido_ate,
        emTregua: l.tregua_ate !== null && agora < l.tregua_ate,
        sigla: siglas.get(l.id)?.sigla ?? null,
        aliado: minhaAlianca !== null && siglas.get(l.id)?.id === minhaAlianca,
        espionagem: esp
          ? {
            em: esp.em.toISOString(),
            // quem da aliança espionou (null se foi o próprio jogador)
            por: esp.por,
            validaAte: new Date(esp.em.getTime() + config.espionagem.validadeHoras * MS_POR_HORA).toISOString(),
            relatorio: esp.relatorio,
          }
          : null,
      };
    }),
  };
}

/** Sabotagem do ponto de vista do alvo (uma linha de `sabotagens` com o sabotador): o nome só aparece na falha. */
// deno-lint-ignore no-explicit-any
export function sabotagemSofrida(s: any) {
  return {
    id: s.id,
    em: s.criado_em.toISOString(),
    sucesso: s.sucesso,
    sabotadaAte: s.sucesso ? s.relatorio?.sabotadaAte ?? null : null,
    sabotador: s.sucesso ? null : { id: s.sabotador_id, nome: s.sabotador_nome },
  };
}

/**
 * Relatórios recentes: batalhas em que o jogador atacou ou defendeu, as espionagens que
 * fez e as tentativas de espionagem contra ele que falharam (as bem-sucedidas o alvo não vê),
 * as sabotagens que fez e as que sofreu (o nome de quem sabotou só aparece quando falhou).
 */
export async function listarRelatorios(sql: Sql, jogadorId: string, agora: Date) {
  const imp = await imperioDoJogador(sql, jogadorId, false);
  if (!imp) throw semImperio();
  const batalhas = await sql`
    select b.id::text as id, b.criado_em, b.tipo, b.atacante_venceu, b.relatorio,
           b.atacante_id::text as atacante_id, a.nome as atacante_nome, d.id::text as defensor_id, d.nome as defensor_nome
    from batalhas b join imperios a on a.id = b.atacante_id join imperios d on d.id = b.defensor_id
    where (b.atacante_id = ${imp.id} or b.defensor_id = ${imp.id}) and b.criado_em <= ${agora}
    order by b.criado_em desc, b.id desc limit 20`;
  const feitas = await sql`
    select e.id::text as id, e.criado_em, e.sucesso, e.relatorio - 'enganado' as relatorio, i.id::text as alvo_id,
           i.nome as alvo_nome
    from espionagens e join imperios i on i.id = e.alvo_id
    where e.espiao_id = ${imp.id} and e.criado_em <= ${agora}
    order by e.criado_em desc, e.id desc limit 20`;
  const sofridas = await sql`
    select e.id::text as id, e.criado_em, i.id::text as espiao_id, i.nome as espiao_nome
    from espionagens e join imperios i on i.id = e.espiao_id
    where e.alvo_id = ${imp.id} and not e.sucesso and e.criado_em <= ${agora}
    order by e.criado_em desc, e.id desc limit 20`;
  const sabotagens = await sql`
    select s.id::text as id, s.criado_em, s.sucesso, s.relatorio, s.sabotador_id = ${imp.id} as feita,
           a.id::text as alvo_id, a.nome as alvo_nome, b.id::text as sabotador_id, b.nome as sabotador_nome
    from sabotagens s join imperios a on a.id = s.alvo_id join imperios b on b.id = s.sabotador_id
    where (s.sabotador_id = ${imp.id} or s.alvo_id = ${imp.id}) and s.criado_em <= ${agora}
    order by s.criado_em desc, s.id desc limit 20`;
  return {
    batalhas: batalhas.map((b) => {
      const ataque = b.atacante_id === imp.id;
      return {
        id: b.id,
        em: b.criado_em.toISOString(),
        papel: ataque ? "ataque" : "defesa",
        oponente: ataque ? { id: b.defensor_id, nome: b.defensor_nome } : { id: b.atacante_id, nome: b.atacante_nome },
        tipo: b.tipo,
        venceu: ataque ? b.atacante_venceu : !b.atacante_venceu,
        relatorio: b.relatorio,
      };
    }),
    espionagens: feitas.map((e) => ({
      id: e.id,
      em: e.criado_em.toISOString(),
      alvo: { id: e.alvo_id, nome: e.alvo_nome },
      sucesso: e.sucesso,
      relatorio: e.relatorio,
    })),
    espionagensSofridas: sofridas.map((e) => ({
      id: e.id,
      em: e.criado_em.toISOString(),
      espiao: { id: e.espiao_id, nome: e.espiao_nome },
    })),
    sabotagens: sabotagens.filter((s) => s.feita).map((s) => ({
      id: s.id,
      em: s.criado_em.toISOString(),
      alvo: { id: s.alvo_id, nome: s.alvo_nome },
      sucesso: s.sucesso,
      relatorio: s.relatorio,
    })),
    sabotagensSofridas: sabotagens.filter((s) => !s.feita).map(sabotagemSofrida),
  };
}
