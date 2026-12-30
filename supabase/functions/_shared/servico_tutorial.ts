/**
 * Tutorial em passos no servidor: o que o jogador já cumpriu e a entrega das recompensas.
 *
 * O app pede {acao: "tutorial", passo} para receber a recompensa de um passo cumprido, ou
 * {acao: "pular_tutorial"} para receber de uma vez tudo o que falta. Se o passo foi cumprido,
 * o servidor confere no histórico do império (só ações aceitas); nada vem do app.
 */
import {
  acaoPermitidaNoTutorial,
  aplicarRecompensa,
  type Config,
  passoAtual,
  passoCumprido,
  passoDoTutorial,
  type PassoTutorial,
  type RecompensaTutorial,
  type ResumoTutorial,
  somarRecompensas,
  type Sql,
} from "./deps.ts";
import { pedidoInvalido, roundEncerrado, semImperio } from "./erros.ts";
import { configPorId, type Imperio, imperioDoJogador, registrarAcao, salvarEstado } from "./repositorio.ts";
import { prepararImperio } from "./servico.ts";

export const ACOES_TUTORIAL = ["tutorial", "pular_tutorial"] as const;

type PedidoTutorial = { acao: "tutorial"; passo: string } | { acao: "pular_tutorial" };

export function ehPedidoTutorial(corpo: unknown): boolean {
  return typeof corpo === "object" && corpo !== null &&
    (ACOES_TUTORIAL as readonly unknown[]).includes((corpo as Record<string, unknown>).acao);
}

function lerPedido(corpo: unknown): PedidoTutorial {
  const o = corpo as Record<string, unknown>;
  if (o.acao === "pular_tutorial") return { acao: "pular_tutorial" };
  if (typeof o.passo !== "string" || o.passo.length === 0 || o.passo.length > 60) {
    throw pedidoInvalido('campo "passo" deve ser o nome de um passo do tutorial');
  }
  return { acao: "tutorial", passo: o.passo };
}

/** O que o histórico do império mostra para o tutorial (só ações aceitas). */
export async function resumoTutorial(sql: Sql, imperioId: string): Promise<ResumoTutorial> {
  const [acoes] = await sql`
    select
      coalesce(array_agg(distinct pedido->>'tipo') filter (where tipo = 'construir'), '{}') as construidas,
      bool_or(tipo = 'explorar') as explorou,
      max((pedido->>'n')::int) filter (where tipo = 'governar') as maior_lote,
      bool_or(tipo = 'treinar') as treinou,
      bool_or(tipo = 'formacao_defesa' or (tipo = 'predefinicao' and pedido->>'papel' = 'defesa' and pedido->>'apagar' is null)) as formacao
    from acoes where imperio_id = ${imperioId} and aceita`;
  const [espionagem] = await sql`
    select exists (
      select 1 from espionagens e join imperios a on a.id = e.alvo_id
      where e.espiao_id = ${imperioId} and a.treino
    ) as espionou`;
  // tropas enviadas como o servidor as registrou na batalha
  const [ataques] = await sql`
    select
      coalesce(max((select count(*) from jsonb_each_text(b.relatorio->'enviadas') t where t.value::numeric > 0)), 0)::int
        as maior_composicao,
      coalesce(bool_or(d.treino), false) as atacou_treino
    from batalhas b join imperios d on d.id = b.defensor_id
    where b.atacante_id = ${imperioId}`;
  return {
    construidas: acoes.construidas,
    explorou: acoes.explorou ?? false,
    maiorLoteGovernar: acoes.maior_lote ?? 0,
    treinou: acoes.treinou ?? false,
    salvouFormacaoDefesa: acoes.formacao ?? false,
    espionouTreino: espionagem.espionou,
    maiorComposicao: ataques.maior_composicao,
    atacouTreino: ataques.atacou_treino,
  };
}

async function recebidos(sql: Sql, imperioId: string): Promise<Set<string>> {
  const linhas = await sql`select passo from imperio_tutorial where imperio_id = ${imperioId}`;
  return new Set(linhas.map((l) => l.passo as string));
}

/**
 * Tutorial obrigatório: recusa (antes de qualquer outra conta) a ação que não é a do passo atual. Devolve a
 * recusa no formato das respostas de ação, ou null se a ação pode seguir. Lê sem travar: o tutorial só anda
 * para a frente, e a própria ação trava o império depois.
 */
export async function recusaDoTutorial(sql: Sql, jogadorId: string, corpo: unknown) {
  if (typeof corpo !== "object" || corpo === null) return null;
  const { acao, tipo } = corpo as { acao?: unknown; tipo?: unknown };
  if (typeof acao !== "string" || acao === "tutorial" || acao === "pular_tutorial") return null;
  const imp = await imperioDoJogador(sql, jogadorId, false);
  if (!imp) return null; // a própria ação responde "sem império"
  const config = await configPorId(sql, imp.configId);
  if (!config.tutorialObrigatorio) return null;
  const atual = passoAtual(config, await recebidos(sql, imp.id));
  if (!atual) return null;
  const cumprido = passoCumprido(atual.requisito, await resumoTutorial(sql, imp.id));
  if (acaoPermitidaNoTutorial(atual, cumprido, acao, typeof tipo === "string" ? tipo : undefined)) return null;
  return {
    ok: false as const,
    motivo: "tutorial",
    mensagem: cumprido
      ? "receba a recompensa do passo do tutorial (ou pule o tutorial) antes de seguir"
      : "faça o passo atual do tutorial (ou pule o tutorial) antes de outras ações",
    maximoPossivel: 0,
    passo: atual.passo,
  };
}

/** Para o /estado: cada passo com a recompensa, se já foi cumprido e se já foi recebido. */
export async function estadoTutorial(sql: Sql, config: Config, imperioId: string) {
  const resumo = await resumoTutorial(sql, imperioId);
  const jaRecebidos = await recebidos(sql, imperioId);
  const [{ estratagemas }] = await sql`select estratagemas from imperios where id = ${imperioId}`;
  return {
    estratagemas,
    obrigatorio: config.tutorialObrigatorio,
    // economia pelo relógio: a recompensa de "turnos" é energia
    energia: config.energia !== null,
    passos: config.tutorial.map((p) => ({
      passo: p.passo,
      etapa: p.etapa,
      requisito: p.requisito,
      recompensa: p.recompensa,
      cumprido: passoCumprido(p.requisito, resumo),
      recebido: jaRecebidos.has(p.passo),
    })),
  };
}

type Recusa = { ok: false; motivo: string; mensagem: string };
type Aceita = { ok: true; passos: string[]; recompensa: RecompensaTutorial; pulado: boolean };

/** Prévia (`confirmar = false`) ou entrega da recompensa, numa transação com o império travado. */
export async function acaoTutorial(sql: Sql, jogadorId: string, corpo: unknown, agora: Date, confirmar: boolean) {
  const pedido = lerPedido(corpo);
  const executar = async (tx: Sql) => {
    const imp = await imperioDoJogador(tx, jogadorId, confirmar);
    if (!imp) throw semImperio();
    if (agora >= imp.roundFim) throw roundEncerrado();
    const config = await configPorId(tx, imp.configId);
    const { relogio, estado, entregues } = await prepararImperio(tx, config, imp, agora);

    const escolha = await escolherPassos(tx, config, imp, pedido);
    const base = { confirmada: confirmar, pedido };
    let resposta: Aceita | Recusa = escolha;
    let novoEstado = estado, estratagemas = 0;
    if (escolha.ok) {
      const r = aplicarRecompensa(config, estado, escolha.recompensa);
      if (r.ok) [novoEstado, estratagemas] = [r.estado, r.estratagemas];
      else resposta = { ok: false, motivo: r.motivo, mensagem: r.mensagem };
    }
    if (!confirmar) return { ...base, ...resposta };

    if (resposta.ok) await salvarEstado(tx, imp.id, novoEstado, relogio.calculadosEm, entregues);
    const acaoId = await registrarAcao(tx, {
      roundId: imp.roundId,
      imperioId: imp.id,
      jogadorId,
      configId: imp.configId,
      tipo: pedido.acao,
      pedido: corpo,
      aceita: resposta.ok,
      resultado: resposta,
      turnosGastos: 0,
      estadoAntes: { estado, relogio },
      estadoDepois: resposta.ok ? { estado: novoEstado, relogio: { ...relogio, turnos: novoEstado.turnos } } : null,
      em: agora,
    });
    if (resposta.ok) {
      for (const passo of resposta.passos) {
        await tx`
          insert into imperio_tutorial (imperio_id, passo, acao_id, pulado, recebido_em)
          values (${imp.id}, ${passo}, ${acaoId}, ${resposta.pulado}, ${agora})`;
      }
      if (estratagemas > 0) {
        await tx`update imperios set estratagemas = estratagemas + ${estratagemas} where id = ${imp.id}`;
      }
    }
    return { ...base, ...resposta };
  };
  if (!confirmar) return await executar(sql);
  return await sql.begin((tx) => executar(tx as unknown as Sql));
}

async function escolherPassos(
  sql: Sql,
  config: Config,
  imp: Imperio,
  pedido: PedidoTutorial,
): Promise<Aceita | Recusa> {
  const jaRecebidos = await recebidos(sql, imp.id);
  const recompensa = (ps: PassoTutorial[]) => somarRecompensas(ps.map((p) => p.recompensa));
  if (pedido.acao === "pular_tutorial") {
    const faltam = config.tutorial.filter((p) => !jaRecebidos.has(p.passo));
    if (faltam.length === 0) return { ok: false, motivo: "tutorial_concluido", mensagem: "o tutorial já acabou" };
    return { ok: true, passos: faltam.map((p) => p.passo), recompensa: recompensa(faltam), pulado: true };
  }
  const passo = passoDoTutorial(config, pedido.passo);
  if (!passo) return { ok: false, motivo: "passo_desconhecido", mensagem: `passo desconhecido: ${pedido.passo}` };
  if (jaRecebidos.has(passo.passo)) {
    return { ok: false, motivo: "ja_recebido", mensagem: "a recompensa desse passo já foi recebida" };
  }
  // o tutorial segue a ordem do config: só o passo atual pode ser recebido
  if (passoAtual(config, jaRecebidos)?.passo !== passo.passo) {
    return {
      ok: false,
      motivo: "fora_de_ordem",
      mensagem: "o tutorial segue em ordem: termine antes os passos anteriores",
    };
  }
  if (!passoCumprido(passo.requisito, await resumoTutorial(sql, imp.id))) {
    return { ok: false, motivo: "nao_cumprido", mensagem: "esse passo ainda não foi cumprido" };
  }
  return { ok: true, passos: [passo.passo], recompensa: recompensa([passo]), pulado: false };
}

/** O que a entrega automática deu: os passos (em ordem), a soma das recompensas e se o tutorial acabou. */
export interface EntregaAutomatica {
  passos: string[];
  recompensa: RecompensaTutorial;
  concluido: boolean;
}

/**
 * Depois de uma ação aceita, entrega sozinha a recompensa do passo atual se ele foi cumprido, e segue
 * para os próximos já cumpridos (um mesmo ataque pode cumprir dois passos). Cada entrega é uma
 * `acaoTutorial` confirmada (transação própria, histórico, uma vez só). Para no primeiro passo não
 * cumprido ou na primeira recusa (ex.: sem província livre para a construção da recompensa: o app
 * oferece receber depois). Devolve null se nada foi entregue.
 */
export async function entregarPassosCumpridos(
  sql: Sql,
  jogadorId: string,
  agora: Date,
): Promise<EntregaAutomatica | null> {
  const imp = await imperioDoJogador(sql, jogadorId, false);
  if (!imp) return null;
  const config = await configPorId(sql, imp.configId);
  const entregues: PassoTutorial[] = [];
  for (let i = 0; i < config.tutorial.length; i++) {
    const atual = passoAtual(config, await recebidos(sql, imp.id));
    if (!atual || !passoCumprido(atual.requisito, await resumoTutorial(sql, imp.id))) break;
    const r = await acaoTutorial(sql, jogadorId, { acao: "tutorial", passo: atual.passo }, agora, true);
    if (!r.ok) break;
    entregues.push(atual);
  }
  if (entregues.length === 0) return null;
  return {
    passos: entregues.map((p) => p.passo),
    recompensa: somarRecompensas(entregues.map((p) => p.recompensa)),
    concluido: passoAtual(config, await recebidos(sql, imp.id)) === undefined,
  };
}

/**
 * Sem tutorial no app (`tutorial_na_entrada`, só em round novo): logo depois de criar o império, entrega de uma vez as
 * recompensas de todos os passos, como o "pular" (uma `acaoTutorial` com histórico). Nada a fazer nos outros rounds.
 */
export async function entregarPresentesDaEntrada(sql: Sql, jogadorId: string, agora: Date): Promise<void> {
  const imp = await imperioDoJogador(sql, jogadorId, false);
  if (!imp) return;
  const config = await configPorId(sql, imp.configId);
  if (!config.tutorialNaEntrada) return;
  await acaoTutorial(sql, jogadorId, { acao: "pular_tutorial" }, agora, true);
}
