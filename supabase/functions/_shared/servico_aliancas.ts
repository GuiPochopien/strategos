/**
 * Alianças no servidor (decisão 35). Leitura: /alianca (a aliança do jogador com membros, convites, pedidos,
 * inimigos e mural, ou, sem aliança, os convites recebidos e a lista de alianças do round). Escrita: pela rota
 * /acao com {acao: "alianca", op, ...}; nada gasta turnos. Cada pedido roda numa transação: trava a linha do império
 * de quem age e a da aliança (o número de membros e os cargos só mudam com ela travada). Tudo fica em
 * alianca_eventos, aceito ou recusado.
 */
import {
  type CargoAlianca,
  type Config,
  dominio,
  horasParaEntrar,
  normalizarSigla,
  type PermissaoAlianca,
  PERMISSOES_ALIANCA,
  podeExpulsar,
  podeNaAlianca,
  type Sql,
  validarNomeAlianca,
  validarSigla,
  validarTextoAlianca,
} from "./deps.ts";
import { pedidoInvalido, roundEncerrado, semImperio } from "./erros.ts";
import { configPorId, type Imperio, imperioDoJogador } from "./repositorio.ts";
import { estadoAgora } from "./servico_ranking.ts";

const OPERACOES = [
  "criar",
  "convidar",
  "pedir",
  "responder",
  "cancelar",
  "sair",
  "expulsar",
  "cargo",
  "lideranca",
  "descricao",
  "minimo",
  "inimigo",
  "mural",
  "dissolver",
] as const;
type Operacao = typeof OPERACOES[number];

type Pedido =
  | { op: "criar"; nome: string; sigla: string; descricao: string }
  | { op: "convidar"; imperio: string }
  | { op: "pedir"; alianca: string }
  | { op: "responder"; convite: string; aceitar: boolean }
  | { op: "cancelar"; convite: string }
  | { op: "sair" }
  | { op: "expulsar"; imperio: string }
  | { op: "cargo"; imperio: string; cargo: "conselheiro" | "membro" }
  | { op: "lideranca"; imperio: string }
  | { op: "descricao"; texto: string }
  | { op: "minimo"; dominio: number }
  | { op: "inimigo"; alianca: string; inimigo: boolean }
  | { op: "mural"; texto: string }
  | { op: "dissolver" };

export function ehPedidoAlianca(corpo: unknown): boolean {
  return typeof corpo === "object" && corpo !== null && (corpo as Record<string, unknown>).acao === "alianca";
}

function texto(o: Record<string, unknown>, campo: string, max = 400): string {
  const v = o[campo];
  if (typeof v !== "string" || v.length > max) throw pedidoInvalido(`campo "${campo}" deve ser um texto`);
  return v;
}

function id(o: Record<string, unknown>, campo: string): string {
  const v = o[campo];
  const s = typeof v === "number" ? String(v) : v;
  if (typeof s !== "string" || !/^\d{1,18}$/.test(s)) throw pedidoInvalido(`campo "${campo}" deve ser um id`);
  return s;
}

function lerPedido(corpo: unknown): Pedido {
  const o = corpo as Record<string, unknown>;
  const op = o.op as Operacao;
  if (!(OPERACOES as readonly unknown[]).includes(op)) {
    throw pedidoInvalido(`campo "op" deve ser um de: ${OPERACOES.join(", ")}`);
  }
  switch (op) {
    case "criar":
      return {
        op,
        nome: texto(o, "nome", 100),
        sigla: texto(o, "sigla", 20),
        descricao: o.descricao === undefined ? "" : texto(o, "descricao"),
      };
    case "convidar":
    case "expulsar":
    case "lideranca":
      return { op, imperio: id(o, "imperio") };
    case "pedir":
      return { op, alianca: id(o, "alianca") };
    case "responder":
      if (typeof o.aceitar !== "boolean") throw pedidoInvalido('campo "aceitar" deve ser true ou false');
      return { op, convite: id(o, "convite"), aceitar: o.aceitar };
    case "cancelar":
      return { op, convite: id(o, "convite") };
    case "cargo":
      if (o.cargo !== "conselheiro" && o.cargo !== "membro") {
        throw pedidoInvalido('campo "cargo" deve ser "conselheiro" ou "membro"');
      }
      return { op, imperio: id(o, "imperio"), cargo: o.cargo };
    case "descricao":
    case "mural":
      return { op, texto: texto(o, "texto") };
    case "minimo":
      if (typeof o.dominio !== "number" || !Number.isInteger(o.dominio) || o.dominio < 0 || o.dominio > 1e9) {
        throw pedidoInvalido('campo "dominio" deve ser um inteiro ≥ 0');
      }
      return { op, dominio: o.dominio };
    case "inimigo":
      if (typeof o.inimigo !== "boolean") throw pedidoInvalido('campo "inimigo" deve ser true ou false');
      return { op, alianca: id(o, "alianca"), inimigo: o.inimigo };
    default:
      return { op };
  }
}

/** A aliança de um império (null se não tem), com o cargo dele. */
export async function aliancaDe(
  sql: Sql,
  imperioId: string,
): Promise<{ id: string; nome: string; sigla: string; cargo: CargoAlianca } | null> {
  const [m] = await sql`
    select a.id::text as id, a.nome, a.sigla, m.cargo from alianca_membros m join aliancas a on a.id = m.alianca_id
    where m.imperio_id = ${imperioId}`;
  return (m as { id: string; nome: string; sigla: string; cargo: CargoAlianca } | undefined) ?? null;
}

/** As siglas das alianças dos impérios dados (para as listas de alvos e o ranking). */
export async function siglasDe(sql: Sql, ids: string[]): Promise<Map<string, { id: string; sigla: string }>> {
  const r = new Map<string, { id: string; sigla: string }>();
  if (ids.length === 0) return r;
  for (
    const l of await sql`
    select m.imperio_id::text as imperio, a.id::text as id, a.sigla
    from alianca_membros m join aliancas a on a.id = m.alianca_id where m.imperio_id in ${sql(ids)}`
  ) r.set(l.imperio, { id: l.id, sigla: l.sigla });
  return r;
}

/** Os dois impérios estão na mesma aliança. */
export async function saoAliados(sql: Sql, a: string, b: string): Promise<boolean> {
  const [r] = await sql`
    select 1 from alianca_membros x join alianca_membros y on y.alianca_id = x.alianca_id
    where x.imperio_id = ${a} and y.imperio_id = ${b}`;
  return r !== undefined;
}

/** A aliança do atacante marcou a do defensor como inimiga. */
export async function ehInimigo(sql: Sql, atacante: string, defensor: string): Promise<boolean> {
  const [r] = await sql`
    select 1 from alianca_membros x
    join alianca_membros y on y.imperio_id = ${defensor}
    join alianca_inimigos i on i.alianca_id = x.alianca_id and i.inimiga_id = y.alianca_id
    where x.imperio_id = ${atacante}`;
  return r !== undefined;
}

/** Os impérios da aliança do jogador (ele incluído), para dividir as espionagens; só ele, se não tem aliança. */
export async function imperiosDaAlianca(sql: Sql, imperioId: string): Promise<string[]> {
  const linhas = await sql`
    select y.imperio_id::text as id from alianca_membros x join alianca_membros y on y.alianca_id = x.alianca_id
    where x.imperio_id = ${imperioId}`;
  return linhas.length === 0 ? [imperioId] : linhas.map((l) => l.id);
}

const vencimento = (config: Config, agora: Date) =>
  new Date(agora.getTime() - config.aliancas.conviteValidadeHoras * 3_600_000);

/** /alianca: o painel do jogador. */
export async function painelAlianca(sql: Sql, jogadorId: string, agora: Date) {
  const imp = await imperioDoJogador(sql, jogadorId, false);
  if (!imp) throw semImperio();
  const config = await configPorId(sql, imp.configId);
  const c = config.aliancas;
  const minha = await aliancaDe(sql, imp.id);
  const validos = vencimento(config, agora);
  const limites = {
    membrosMax: c.membrosMax,
    conselheirosMax: c.conselheirosMax,
    inimigosMax: c.inimigosMax,
    prestigioExtraContraInimigo: c.prestigioExtraContraInimigo,
    esperaHorasAoSair: c.esperaHorasAoSair,
    nomeLetras: c.nomeLetras,
    siglaLetras: c.siglaLetras,
    textoMax: c.textoMax,
  };
  const todas = (await sql`
    select a.id::text as id, a.nome, a.sigla, a.dominio_minimo as "dominioMinimo", count(m.*)::int as membros,
           (select i.nome from alianca_membros l join imperios i on i.id = l.imperio_id
            where l.alianca_id = a.id and l.cargo = 'lider') as lider
    from aliancas a left join alianca_membros m on m.alianca_id = a.id
    where a.round_id = ${imp.roundId} and a.dissolvida_em is null
    group by a.id order by count(m.*) desc, a.nome limit 100`).map((a) => ({ ...a }));

  if (!minha) {
    const convites = await sql`
      select c.id::text as id, c.tipo, c.criado_em, a.id::text as alianca_id, a.nome, a.sigla
      from alianca_convites c join aliancas a on a.id = c.alianca_id
      where c.imperio_id = ${imp.id} and c.estado = 'aberto' and c.criado_em > ${validos} and a.dissolvida_em is null
      order by c.criado_em desc`;
    const [saiu] = await sql`select saiu_alianca_em from imperios where id = ${imp.id}`;
    return {
      alianca: null,
      convites: convites.filter((x) => x.tipo === "convite").map(conviteParaImperio),
      pedidos: convites.filter((x) => x.tipo === "pedido").map(conviteParaImperio),
      horasParaEntrar: horasParaEntrar(config, saiu?.saiu_alianca_em?.getTime() ?? null, agora.getTime()),
      // decisão 50: para o app esconder "Pedir para entrar" nas alianças que pedem mais
      meuDominio: Math.floor(dominio(config, estadoAgora(config, imp, agora))),
      aliancas: todas,
      limites,
    };
  }

  const membros = await sql`
    select i.id::text as id, i.nome, i.civilizacao, i.provincias, i.prestigio, m.cargo, m.entrou_em
    from alianca_membros m join imperios i on i.id = m.imperio_id
    where m.alianca_id = ${minha.id}
    order by case m.cargo when 'lider' then 0 when 'conselheiro' then 1 else 2 end, i.provincias desc`;
  const [dados] = await sql`select descricao, criada_em, dominio_minimo from aliancas where id = ${minha.id}`;
  // decisão 50: todos os impérios do round sem aliança (para convidar), não só os que estão perto no Domínio
  const semAlianca = podeNaAlianca(config, minha.cargo, "convidar")
    ? await sql`
      select i.id::text as id, i.nome, i.civilizacao, i.provincias from imperios i
      where i.round_id = ${imp.roundId} and not i.treino and i.entrada_em <= ${agora}
        and not exists (select 1 from alianca_membros m where m.imperio_id = i.id)
      order by i.provincias desc, i.nome limit 200`
    : [];
  const abertos = await sql`
    select c.id::text as id, c.tipo, c.criado_em, i.id::text as imperio_id, i.nome, i.civilizacao, i.provincias
    from alianca_convites c join imperios i on i.id = c.imperio_id
    where c.alianca_id = ${minha.id} and c.estado = 'aberto' and c.criado_em > ${validos}
    order by c.criado_em desc`;
  const inimigos = await sql`
    select a.id::text as id, a.nome, a.sigla from alianca_inimigos x join aliancas a on a.id = x.inimiga_id
    where x.alianca_id = ${minha.id} and a.dissolvida_em is null order by a.nome`;
  const inimigoDe = await sql`
    select a.id::text as id, a.nome, a.sigla from alianca_inimigos x join aliancas a on a.id = x.alianca_id
    where x.inimiga_id = ${minha.id} and a.dissolvida_em is null order by a.nome`;
  const mural = await sql`
    select r.id::text as id, r.texto, r.criado_em, i.id::text as imperio_id, i.nome
    from alianca_mural r join imperios i on i.id = r.imperio_id
    where r.alianca_id = ${minha.id} order by r.criado_em desc, r.id desc limit ${c.muralMostradas}`;
  const convite = (x: Record<string, unknown>) => ({
    id: x.id,
    em: (x.criado_em as Date).toISOString(),
    imperio: { id: x.imperio_id, nome: x.nome, civilizacao: x.civilizacao, provincias: x.provincias },
  });
  return {
    alianca: {
      id: minha.id,
      nome: minha.nome,
      sigla: minha.sigla,
      descricao: dados.descricao,
      dominioMinimo: dados.dominio_minimo,
      criadaEm: dados.criada_em.toISOString(),
      cargo: minha.cargo,
      // o que o cargo do jogador pode fazer, para o app mostrar só os botões que valem
      permissoes: PERMISSOES_ALIANCA.filter((p) => podeNaAlianca(config, minha.cargo, p)),
      membros: membros.map((m) => ({
        id: m.id,
        nome: m.nome,
        civilizacao: m.civilizacao,
        provincias: m.provincias,
        prestigio: Math.floor(m.prestigio),
        cargo: m.cargo,
        entrouEm: m.entrou_em.toISOString(),
        eu: m.id === imp.id,
      })),
      convites: abertos.filter((x) => x.tipo === "convite").map(convite),
      pedidos: abertos.filter((x) => x.tipo === "pedido").map(convite),
      semAlianca: semAlianca.map((i) => ({ ...i })),
      inimigos: inimigos.map((a) => ({ ...a })),
      inimigoDe: inimigoDe.map((a) => ({ ...a })),
      mural: mural.map((r) => ({
        id: r.id,
        texto: r.texto,
        em: r.criado_em.toISOString(),
        autor: { id: r.imperio_id, nome: r.nome },
      })),
    },
    aliancas: todas,
    limites,
  };
}

function conviteParaImperio(x: Record<string, unknown>) {
  return {
    id: x.id,
    em: (x.criado_em as Date).toISOString(),
    alianca: { id: x.alianca_id, nome: x.nome, sigla: x.sigla },
  };
}

type Resposta = { ok: true; [k: string]: unknown } | { ok: false; motivo: string; mensagem: string };
const recusa = (motivo: string, mensagem: string): Resposta => ({ ok: false, motivo, mensagem });

/** {acao: "alianca", op, ...} pelas rotas /previa e /acao (a prévia só confere, sem gravar). */
export async function acaoAlianca(sql: Sql, jogadorId: string, corpo: unknown, agora: Date, confirmar: boolean) {
  const pedido = lerPedido(corpo);
  return await sql.begin(async (t) => {
    const tx = t as unknown as Sql;
    const imp = await imperioDoJogador(tx, jogadorId, true);
    if (!imp) throw semImperio();
    if (agora >= imp.roundFim) throw roundEncerrado();
    const config = await configPorId(tx, imp.configId);
    const minha = await aliancaDe(tx, imp.id);
    if (minha) await tx`select id from aliancas where id = ${minha.id} for update`;
    const ctx: Ctx = { tx, config, imp, minha, agora, confirmar };
    const { resposta, aliancaId, alvoId } = await executar(ctx, pedido);
    if (confirmar) {
      await tx`
        insert into alianca_eventos (round_id, alianca_id, imperio_id, jogador_id, tipo, pedido, aceita, resultado,
                                     alvo_id, criado_em)
        values (${imp.roundId}, ${aliancaId ?? minha?.id ?? null}, ${imp.id}, ${jogadorId}, ${pedido.op},
                ${tx.json(corpo as never)}, ${resposta.ok}, ${tx.json(resposta as never)}, ${alvoId ?? null},
                ${agora})`;
    }
    return { confirmada: confirmar, pedido: corpo, ...resposta };
  });
}

interface Ctx {
  tx: Sql;
  config: Config;
  imp: Imperio;
  minha: { id: string; nome: string; sigla: string; cargo: CargoAlianca } | null;
  agora: Date;
  confirmar: boolean;
}

type Resultado = { resposta: Resposta; aliancaId?: string | null; alvoId?: string | null };

const so = (r: Resposta): Resultado => ({ resposta: r });

function semPermissao(ctx: Ctx, p: PermissaoAlianca): Resultado | null {
  if (!ctx.minha) return so(recusa("sem_alianca", "você não está em uma aliança"));
  if (!podeNaAlianca(ctx.config, ctx.minha.cargo, p)) {
    return so(recusa("sem_permissao", "o seu cargo na aliança não permite isso"));
  }
  return null;
}

/** Membro da aliança do jogador (com o cargo), ou null. */
async function membro(ctx: Ctx, imperioId: string): Promise<{ id: string; nome: string; cargo: CargoAlianca } | null> {
  const [m] = await ctx.tx`
    select i.id::text as id, i.nome, m.cargo from alianca_membros m join imperios i on i.id = m.imperio_id
    where m.imperio_id = ${imperioId} and m.alianca_id = ${ctx.minha?.id ?? null}`;
  return (m as { id: string; nome: string; cargo: CargoAlianca } | undefined) ?? null;
}

async function numeroDeMembros(tx: Sql, aliancaId: string): Promise<number> {
  const [r] = await tx`select count(*)::int as n from alianca_membros where alianca_id = ${aliancaId}`;
  return r.n;
}

/** Recusa se o império ainda espera depois de sair de uma aliança. */
async function esperaParaEntrar(ctx: Ctx, imperioId: string): Promise<Resposta | null> {
  const [l] = await ctx.tx`select saiu_alianca_em from imperios where id = ${imperioId}`;
  const h = horasParaEntrar(ctx.config, l?.saiu_alianca_em?.getTime() ?? null, ctx.agora.getTime());
  return h > 0
    ? recusa(
      "espera",
      `quem sai de uma aliança espera ${ctx.config.aliancas.esperaHorasAoSair} h para entrar em outra (faltam ${
        Math.ceil(h)
      } h)`,
    )
    : null;
}

/** Põe o império na aliança e fecha os outros convites e pedidos abertos dele. */
async function entrar(ctx: Ctx, imperioId: string, aliancaId: string, cargo: CargoAlianca) {
  await ctx.tx`
    insert into alianca_membros (imperio_id, alianca_id, cargo, entrou_em)
    values (${imperioId}, ${aliancaId}, ${cargo}, ${ctx.agora})`;
  await ctx.tx`
    update alianca_convites set estado = 'cancelado', respondido_em = ${ctx.agora}
    where imperio_id = ${imperioId} and estado = 'aberto'`;
}

async function executar(ctx: Ctx, p: Pedido): Promise<Resultado> {
  const { tx, config, imp, minha, agora, confirmar } = ctx;
  const c = config.aliancas;
  switch (p.op) {
    case "criar": {
      if (minha) return so(recusa("ja_em_alianca", "saia da sua aliança antes de criar outra"));
      if (imp.treino) return so(recusa("pedido_invalido", "império de treino não entra em aliança"));
      const espera = await esperaParaEntrar(ctx, imp.id);
      if (espera) return so(espera);
      const problema = validarNomeAlianca(config, p.nome) ?? validarSigla(config, p.sigla) ??
        validarTextoAlianca(config, p.descricao, true);
      if (problema) return so(recusa("pedido_invalido", problema));
      const nome = p.nome.trim(), sigla = normalizarSigla(p.sigla);
      const [repetida] = await tx`
        select nome, sigla from aliancas where round_id = ${imp.roundId} and dissolvida_em is null
          and (lower(nome) = lower(${nome}) or sigla = ${sigla})`;
      if (repetida) {
        return so(recusa(
          "nome_em_uso",
          repetida.sigla === sigla ? `a sigla ${sigla} já é de outra aliança` : `o nome ${nome} já é de outra aliança`,
        ));
      }
      if (!confirmar) return so({ ok: true, nome, sigla });
      const [a] = await tx`
        insert into aliancas (round_id, nome, sigla, descricao, criada_em)
        values (${imp.roundId}, ${nome}, ${sigla}, ${p.descricao.trim()}, ${agora}) returning id::text`;
      await entrar(ctx, imp.id, a.id, "lider");
      return { resposta: { ok: true, alianca: { id: a.id, nome, sigla } }, aliancaId: a.id };
    }

    case "convidar": {
      const negado = semPermissao(ctx, "convidar");
      if (negado) return negado;
      const [alvo] = await tx`
        select id::text as id, nome, treino from imperios where id = ${p.imperio} and round_id = ${imp.roundId}`;
      if (!alvo) return so(recusa("pedido_invalido", "império não encontrado neste round"));
      if (alvo.treino) return so(recusa("pedido_invalido", "império de treino não entra em aliança"));
      if (await aliancaDe(tx, alvo.id)) return so(recusa("ja_em_alianca", `${alvo.nome} já está em uma aliança`));
      if (await numeroDeMembros(tx, minha!.id) >= c.membrosMax) {
        return so(recusa("alianca_cheia", `a aliança já tem ${c.membrosMax} membros`));
      }
      const [aberto] = await tx`
        select id from alianca_convites where alianca_id = ${minha!.id} and imperio_id = ${alvo.id}
          and estado = 'aberto' and criado_em > ${vencimento(config, agora)}`;
      if (aberto) return so(recusa("ja_convidado", `já há um convite ou pedido aberto com ${alvo.nome}`));
      if (!confirmar) return so({ ok: true, imperio: { id: alvo.id, nome: alvo.nome } });
      await vencerAntigos(ctx, minha!.id, alvo.id);
      const [cv] = await tx`
        insert into alianca_convites (alianca_id, imperio_id, tipo, criado_por, criado_em)
        values (${minha!.id}, ${alvo.id}, 'convite', ${imp.id}, ${agora}) returning id::text`;
      return { resposta: { ok: true, convite: cv.id, imperio: { id: alvo.id, nome: alvo.nome } }, alvoId: alvo.id };
    }

    case "pedir": {
      if (minha) return so(recusa("ja_em_alianca", "você já está em uma aliança"));
      const espera = await esperaParaEntrar(ctx, imp.id);
      if (espera) return so(espera);
      const [a] = await tx`
        select id::text as id, nome, sigla, dominio_minimo from aliancas
        where id = ${p.alianca} and round_id = ${imp.roundId} and dissolvida_em is null`;
      if (!a) return so(recusa("pedido_invalido", "aliança não encontrada"));
      // decisão 50: a aliança pode pedir um Domínio mínimo
      const meuDominio = Math.floor(dominio(config, estadoAgora(config, imp, agora)));
      if (meuDominio < a.dominio_minimo) {
        return so(recusa("dominio_baixo", `${a.nome} pede Domínio ${a.dominio_minimo} ou mais; o seu é ${meuDominio}`));
      }
      delete a.dominio_minimo;
      if (await numeroDeMembros(tx, a.id) >= c.membrosMax) {
        return so(recusa("alianca_cheia", `a aliança já tem ${c.membrosMax} membros`));
      }
      const [aberto] = await tx`
        select id from alianca_convites where alianca_id = ${a.id} and imperio_id = ${imp.id}
          and estado = 'aberto' and criado_em > ${vencimento(config, agora)}`;
      if (aberto) return so(recusa("ja_convidado", `já há um convite ou pedido aberto com ${a.nome}`));
      if (!confirmar) return so({ ok: true, alianca: { ...a } });
      await vencerAntigos(ctx, a.id, imp.id);
      const [cv] = await tx`
        insert into alianca_convites (alianca_id, imperio_id, tipo, criado_por, criado_em)
        values (${a.id}, ${imp.id}, 'pedido', ${imp.id}, ${agora}) returning id::text`;
      return { resposta: { ok: true, convite: cv.id, alianca: { ...a } }, aliancaId: a.id };
    }

    case "responder":
    case "cancelar": {
      const [cv] = await tx`
        select c.id::text as id, c.alianca_id::text as alianca_id, c.imperio_id::text as imperio_id, c.tipo, c.estado,
               c.criado_em, a.nome, a.sigla, a.dissolvida_em, i.nome as imperio_nome
        from alianca_convites c join aliancas a on a.id = c.alianca_id join imperios i on i.id = c.imperio_id
        where c.id = ${p.convite} and a.round_id = ${imp.roundId}
        for update of c`;
      if (!cv || cv.estado !== "aberto" || cv.criado_em <= vencimento(config, agora) || cv.dissolvida_em) {
        return so(recusa("convite_fechado", "este convite ou pedido não está mais aberto"));
      }
      // quem responde: o império convidado (convite) ou a aliança (pedido); quem cancela: o outro lado
      const ladoImperio = cv.imperio_id === imp.id;
      const ladoAlianca = minha?.id === cv.alianca_id;
      if (p.op === "cancelar") {
        const pode = cv.tipo === "pedido"
          ? ladoImperio
          : ladoAlianca && podeNaAlianca(config, minha!.cargo, "convidar");
        if (!pode) return so(recusa("sem_permissao", "só quem fez o convite ou o pedido pode cancelar"));
        if (confirmar) {
          await tx`update alianca_convites set estado = 'cancelado', respondido_em = ${agora} where id = ${cv.id}`;
        }
        return { resposta: { ok: true }, aliancaId: cv.alianca_id, alvoId: cv.imperio_id };
      }
      const pode = cv.tipo === "convite"
        ? ladoImperio
        : ladoAlianca && podeNaAlianca(config, minha!.cargo, "responder_pedido");
      if (!pode) return so(recusa("sem_permissao", "você não pode responder a este convite ou pedido"));
      if (p.aceitar) {
        if (await aliancaDe(tx, cv.imperio_id)) {
          return so(recusa("ja_em_alianca", `${cv.imperio_nome} já está em uma aliança`));
        }
        const espera = await esperaParaEntrar(ctx, cv.imperio_id);
        if (espera) return so(espera);
        // trava a aliança do convite (o jogador que aceita um convite ainda não é membro dela)
        await tx`select id from aliancas where id = ${cv.alianca_id} for update`;
        if (await numeroDeMembros(tx, cv.alianca_id) >= c.membrosMax) {
          return so(recusa("alianca_cheia", `a aliança já tem ${c.membrosMax} membros`));
        }
      }
      if (confirmar) {
        await tx`
          update alianca_convites set estado = ${p.aceitar ? "aceito" : "recusado"}, respondido_em = ${agora}
          where id = ${cv.id}`;
        if (p.aceitar) await entrar(ctx, cv.imperio_id, cv.alianca_id, "membro");
      }
      return {
        resposta: { ok: true, aceito: p.aceitar, alianca: { id: cv.alianca_id, nome: cv.nome, sigla: cv.sigla } },
        aliancaId: cv.alianca_id,
        alvoId: cv.imperio_id,
      };
    }

    case "sair": {
      if (!minha) return so(recusa("sem_alianca", "você não está em uma aliança"));
      const n = await numeroDeMembros(tx, minha.id);
      if (minha.cargo === "lider" && n > 1) {
        return so(recusa("lider_sai", "passe a liderança para outro membro antes de sair (ou dissolva a aliança)"));
      }
      if (confirmar) {
        await tx`delete from alianca_membros where imperio_id = ${imp.id}`;
        await tx`update imperios set saiu_alianca_em = ${agora} where id = ${imp.id}`;
        // o último a sair dissolve a aliança
        if (n === 1) await dissolver(ctx, minha.id);
      }
      return { resposta: { ok: true, dissolvida: n === 1 }, aliancaId: minha.id };
    }

    case "expulsar": {
      const negado = semPermissao(ctx, "expulsar");
      if (negado) return negado;
      const alvo = await membro(ctx, p.imperio);
      if (!alvo || alvo.id === imp.id) return so(recusa("pedido_invalido", "escolha outro membro da sua aliança"));
      if (!podeExpulsar(config, minha!.cargo, alvo.cargo)) {
        return so(recusa("sem_permissao", "o seu cargo não permite expulsar este membro"));
      }
      if (confirmar) {
        await tx`delete from alianca_membros where imperio_id = ${alvo.id}`;
        await tx`update imperios set saiu_alianca_em = ${agora} where id = ${alvo.id}`;
      }
      return { resposta: { ok: true, imperio: { ...alvo } }, alvoId: alvo.id };
    }

    case "cargo": {
      const negado = semPermissao(ctx, "mudar_cargo");
      if (negado) return negado;
      const alvo = await membro(ctx, p.imperio);
      if (!alvo || alvo.id === imp.id || alvo.cargo === "lider") {
        return so(recusa("pedido_invalido", "escolha outro membro da sua aliança"));
      }
      if (p.cargo === "conselheiro" && alvo.cargo !== "conselheiro") {
        const [r] = await tx`
          select count(*)::int as n from alianca_membros where alianca_id = ${minha!.id} and cargo = 'conselheiro'`;
        if (r.n >= c.conselheirosMax) {
          return so(recusa("limite", `a aliança pode ter até ${c.conselheirosMax} conselheiros`));
        }
      }
      if (confirmar) await tx`update alianca_membros set cargo = ${p.cargo} where imperio_id = ${alvo.id}`;
      return { resposta: { ok: true, imperio: { id: alvo.id, nome: alvo.nome }, cargo: p.cargo }, alvoId: alvo.id };
    }

    case "lideranca": {
      const negado = semPermissao(ctx, "passar_lideranca");
      if (negado) return negado;
      const alvo = await membro(ctx, p.imperio);
      if (!alvo || alvo.id === imp.id) return so(recusa("pedido_invalido", "escolha outro membro da sua aliança"));
      if (confirmar) {
        // o líder antigo vira conselheiro (o índice de um líder só exige esta ordem)
        await tx`update alianca_membros set cargo = 'conselheiro' where imperio_id = ${imp.id}`;
        await tx`update alianca_membros set cargo = 'lider' where imperio_id = ${alvo.id}`;
      }
      return { resposta: { ok: true, imperio: { id: alvo.id, nome: alvo.nome } }, alvoId: alvo.id };
    }

    case "descricao": {
      const negado = semPermissao(ctx, "descricao");
      if (negado) return negado;
      const problema = validarTextoAlianca(config, p.texto, true);
      if (problema) return so(recusa("pedido_invalido", problema));
      if (confirmar) await tx`update aliancas set descricao = ${p.texto.trim()} where id = ${minha!.id}`;
      return so({ ok: true });
    }

    case "minimo": {
      // decisão 50: quem muda a descrição muda o mínimo (o líder)
      const negado = semPermissao(ctx, "descricao");
      if (negado) return negado;
      if (confirmar) await tx`update aliancas set dominio_minimo = ${p.dominio} where id = ${minha!.id}`;
      return so({ ok: true, dominioMinimo: p.dominio });
    }

    case "inimigo": {
      const negado = semPermissao(ctx, "inimigos");
      if (negado) return negado;
      const [a] = await tx`
        select id::text as id, nome, sigla from aliancas
        where id = ${p.alianca} and round_id = ${imp.roundId} and dissolvida_em is null`;
      if (!a || a.id === minha!.id) return so(recusa("pedido_invalido", "escolha outra aliança do round"));
      if (p.inimigo) {
        const [r] = await tx`
          select count(*)::int as n from alianca_inimigos x join aliancas a on a.id = x.inimiga_id
          where x.alianca_id = ${minha!.id} and a.dissolvida_em is null`;
        const [ja] = await tx`
          select 1 from alianca_inimigos where alianca_id = ${minha!.id} and inimiga_id = ${a.id}`;
        if (ja) return so(recusa("pedido_invalido", `${a.nome} já é inimigo`));
        if (r.n >= c.inimigosMax) return so(recusa("limite", `a aliança pode ter até ${c.inimigosMax} inimigos`));
        if (confirmar) {
          await tx`
            insert into alianca_inimigos (alianca_id, inimiga_id, criado_em) values (${minha!.id}, ${a.id}, ${agora})`;
        }
      } else if (confirmar) {
        await tx`delete from alianca_inimigos where alianca_id = ${minha!.id} and inimiga_id = ${a.id}`;
      }
      return so({ ok: true, alianca: { ...a }, inimigo: p.inimigo });
    }

    case "mural": {
      const negado = semPermissao(ctx, "mural");
      if (negado) return negado;
      const problema = validarTextoAlianca(config, p.texto, false);
      if (problema) return so(recusa("pedido_invalido", problema));
      if (confirmar) {
        await tx`
          insert into alianca_mural (alianca_id, imperio_id, texto, criado_em)
          values (${minha!.id}, ${imp.id}, ${p.texto.trim()}, ${agora})`;
      }
      return so({ ok: true });
    }

    case "dissolver": {
      const negado = semPermissao(ctx, "dissolver");
      if (negado) return negado;
      if (confirmar) {
        await tx`
          update imperios set saiu_alianca_em = ${agora}
          where id in (select imperio_id from alianca_membros where alianca_id = ${minha!.id})`;
        await tx`delete from alianca_membros where alianca_id = ${minha!.id}`;
        await dissolver(ctx, minha!.id);
      }
      return so({ ok: true });
    }
  }
}

/** Marca como vencidos os convites antigos do par (o índice só aceita um aberto por par). */
async function vencerAntigos(ctx: Ctx, aliancaId: string, imperioId: string) {
  await ctx.tx`
    update alianca_convites set estado = 'vencido', respondido_em = ${ctx.agora}
    where alianca_id = ${aliancaId} and imperio_id = ${imperioId} and estado = 'aberto'`;
}

async function dissolver(ctx: Ctx, aliancaId: string) {
  await ctx.tx`update aliancas set dissolvida_em = ${ctx.agora} where id = ${aliancaId}`;
  await ctx.tx`
    update alianca_convites set estado = 'cancelado', respondido_em = ${ctx.agora}
    where alianca_id = ${aliancaId} and estado = 'aberto'`;
  await ctx.tx`delete from alianca_inimigos where alianca_id = ${aliancaId} or inimiga_id = ${aliancaId}`;
}
