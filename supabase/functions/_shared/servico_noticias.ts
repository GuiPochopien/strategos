/**
 * Notícias do round e histórico público de um império.
 *
 * Público (qualquer jogador vê): batalhas (quem atacou quem, o tipo, quem venceu e as províncias
 * tomadas numa invasão), impérios que entraram no round e tréguas iniciadas. Só do próprio império:
 * o prestígio que ele ganhou ou perdeu nas batalhas, as espionagens fracassadas contra ele, as dele que falharam e
 * as sabotagens que ele fez (estas duas também na página do alvo, só para quem tentou).
 * As notícias começam na fundação do próprio império; o histórico de um alvo vem inteiro.
 * Recursos saqueados, perdas e forças ficam nos relatórios de quem lutou (/relatorios).
 * Alianças (decisão 35, públicas): fundação, entrada de um império e inimigas declaradas; cada participante traz a
 * sigla da aliança atual e a batalha diz se foi entre inimigas.
 */
import type { Sql } from "./deps.ts";
import { ErroServico, pedidoInvalido, semImperio } from "./erros.ts";
import { configPorId, imperioDoJogador } from "./repositorio.ts";
import { siglasDe } from "./servico_aliancas.ts";

/** Quantas notícias voltam, das mais recentes. */
const TAMANHO_LISTA = 30;

interface Participante {
  id: string;
  nome: string;
  civilizacao: string;
  civilizacaoNome: string;
  /** Sigla da aliança em que o império está agora, ou null. */
  sigla: string | null;
}

interface AliancaNoticia {
  id: string;
  nome: string;
  sigla: string;
}

export type Noticia =
  & { id: string; em: string }
  & (
    | {
      tipo: "batalha";
      atacante: Participante;
      defensor: Participante;
      tipoAtaque: string;
      atacanteVenceu: boolean;
      provinciasTomadas: number;
      /** A aliança do atacante tinha marcado a do defensor como inimiga. */
      entreInimigos: boolean;
      /** Só nas batalhas do próprio império. */
      papel: "ataque" | "defesa" | null;
      prestigio: number | null;
      /** Só nas batalhas do próprio império: o atacante atacou enganado pelo "parecer fraco" do defensor. */
      enganoFuncionou: boolean;
    }
    | { tipo: "espionagem_sofrida"; espiao: Participante }
    /** Só para quem espionou: a própria espionagem que falhou (alvo, chance e espiões perdidos). */
    | { tipo: "espionagem_falhou"; alvo: Participante; chance: number; espioesPerdidos: number }
    | { tipo: "espionagem_feita"; alvo: Participante; chance: number }
    /** Só para quem sabotou: a própria sabotagem, com o resultado. */
    | {
      tipo: "sabotagem_feita";
      alvo: Participante;
      sucesso: boolean;
      chance: number;
      corteProducao: number | null;
      sabotadaAte: string | null;
      espioesPerdidos: number;
    }
    /** Só para o alvo. Quem sabotou só aparece quando falhou. */
    | { tipo: "sabotagem_sofrida"; sucesso: boolean; sabotador: Participante | null }
    | { tipo: "entrada"; imperio: Participante }
    | { tipo: "tregua"; imperio: Participante }
    | { tipo: "alianca_criada"; imperio: Participante; alianca: AliancaNoticia }
    | { tipo: "alianca_entrada"; imperio: Participante; alianca: AliancaNoticia }
    | { tipo: "alianca_inimiga"; alianca: AliancaNoticia; inimiga: AliancaNoticia }
  );

/** `corpo.imperio` (opcional): só o histórico público desse império. */
export async function listarNoticias(sql: Sql, jogadorId: string, corpo: unknown, agora: Date) {
  const proprio = await imperioDoJogador(sql, jogadorId, false);
  if (!proprio) throw semImperio();
  const config = await configPorId(sql, proprio.configId);
  const filtro = idDoCorpo(corpo);

  const participantes = new Map<string, Participante>();
  const imperios = await sql`
    select id::text as id, nome, civilizacao, treino, entrada_em from imperios where round_id = ${proprio.roundId}`;
  const siglas = await siglasDe(sql, imperios.map((i) => i.id));
  for (const i of imperios) {
    participantes.set(i.id, {
      id: i.id,
      nome: i.nome,
      civilizacao: i.civilizacao,
      civilizacaoNome: config.civilizacoes[i.civilizacao]?.nome ?? i.civilizacao,
      sigla: siglas.get(i.id)?.sigla ?? null,
    });
  }
  if (filtro !== null && !participantes.has(filtro)) {
    throw new ErroServico("alvo_invalido", 404, "império não encontrado neste round");
  }
  const p = (id: string) => participantes.get(id)!;
  const doFiltro = (...ids: string[]) => filtro === null || ids.includes(filtro);

  const noticias: Noticia[] = [];
  const batalhas = await sql`
    select id::text as id, criado_em, atacante_id::text as atacante_id, defensor_id::text as defensor_id,
           tipo, atacante_venceu, relatorio
    from batalhas
    where round_id = ${proprio.roundId} and criado_em <= ${agora}
      and (${filtro}::bigint is null or atacante_id = ${filtro}::bigint or defensor_id = ${filtro}::bigint)
    order by criado_em desc, id desc limit ${TAMANHO_LISTA}`;
  for (const b of batalhas) {
    const papel = b.atacante_id === proprio.id ? "ataque" : b.defensor_id === proprio.id ? "defesa" : null;
    const prestigio = papel === null
      ? null
      : Number(b.relatorio?.prestigio?.[papel === "ataque" ? "atacante" : "defensor"] ?? 0);
    noticias.push({
      id: `batalha-${b.id}`,
      em: b.criado_em.toISOString(),
      tipo: "batalha",
      atacante: p(b.atacante_id),
      defensor: p(b.defensor_id),
      tipoAtaque: b.tipo,
      atacanteVenceu: b.atacante_venceu,
      provinciasTomadas: Number(b.relatorio?.ganhos?.provincias ?? 0),
      entreInimigos: b.relatorio?.contraInimigo === true,
      papel,
      prestigio,
      // decisão 42: só os dois lados sabem que o atacante foi enganado pelo "parecer fraco" do defensor
      enganoFuncionou: papel !== null && b.relatorio?.enganoFuncionou === true,
    });
  }

  if (filtro === null) {
    const sofridas = await sql`
      select id::text as id, criado_em, espiao_id::text as espiao_id from espionagens
      where alvo_id = ${proprio.id} and not sucesso and criado_em <= ${agora}
      order by criado_em desc, id desc limit ${TAMANHO_LISTA}`;
    for (const e of sofridas) {
      noticias.push({
        id: `espionagem-${e.id}`,
        em: e.criado_em.toISOString(),
        tipo: "espionagem_sofrida",
        espiao: p(e.espiao_id),
      });
    }
  }

  // o que o próprio império tentou (todas as espionagens e sabotagens, decisão 50): só ele vê, também na página do alvo
  const espionagens = await sql`
    select id::text as id, criado_em, alvo_id::text as alvo_id, sucesso, relatorio from espionagens
    where espiao_id = ${proprio.id} and criado_em <= ${agora}
      and (${filtro}::bigint is null or alvo_id = ${filtro}::bigint)
    order by criado_em desc, id desc limit ${TAMANHO_LISTA}`;
  for (const e of espionagens) {
    const base = { id: `espionagem-feita-${e.id}`, em: e.criado_em.toISOString(), alvo: p(e.alvo_id) };
    const chance = Number(e.relatorio?.chance ?? 0);
    noticias.push(
      e.sucesso ? { ...base, tipo: "espionagem_feita", chance } : {
        ...base,
        tipo: "espionagem_falhou",
        chance,
        espioesPerdidos: Number(e.relatorio?.espioesPerdidos ?? 0),
      },
    );
  }
  const feitas = await sql`
    select id::text as id, criado_em, alvo_id::text as alvo_id, sucesso, relatorio from sabotagens
    where sabotador_id = ${proprio.id} and criado_em <= ${agora}
      and (${filtro}::bigint is null or alvo_id = ${filtro}::bigint)
    order by criado_em desc, id desc limit ${TAMANHO_LISTA}`;
  for (const s of feitas) {
    noticias.push({
      id: `sabotagem-feita-${s.id}`,
      em: s.criado_em.toISOString(),
      tipo: "sabotagem_feita",
      alvo: p(s.alvo_id),
      sucesso: s.sucesso,
      chance: Number(s.relatorio?.chance ?? 0),
      corteProducao: s.relatorio?.corteProducao ?? null,
      sabotadaAte: s.relatorio?.sabotadaAte ?? null,
      espioesPerdidos: Number(s.relatorio?.espioesPerdidos ?? 0),
    });
  }

  if (filtro === null) {
    const sabotagens = await sql`
      select id::text as id, criado_em, sucesso, sabotador_id::text as sabotador_id from sabotagens
      where alvo_id = ${proprio.id} and criado_em <= ${agora}
      order by criado_em desc, id desc limit ${TAMANHO_LISTA}`;
    for (const s of sabotagens) {
      noticias.push({
        id: `sabotagem-${s.id}`,
        em: s.criado_em.toISOString(),
        tipo: "sabotagem_sofrida",
        sucesso: s.sucesso,
        sabotador: s.sucesso ? null : p(s.sabotador_id),
      });
    }
  }

  for (const i of imperios) {
    if (i.treino || i.entrada_em > agora || !doFiltro(i.id)) continue;
    noticias.push({ id: `entrada-${i.id}`, em: i.entrada_em.toISOString(), tipo: "entrada", imperio: p(i.id) });
  }

  const treguas = await sql`
    select id::text as id, criado_em, imperio_id::text as imperio_id from acoes
    where round_id = ${proprio.roundId} and tipo = 'tregua' and aceita and criado_em <= ${agora}
      and (${filtro}::bigint is null or imperio_id = ${filtro}::bigint)
    order by criado_em desc, id desc limit ${TAMANHO_LISTA}`;
  for (const t of treguas) {
    noticias.push({ id: `tregua-${t.id}`, em: t.criado_em.toISOString(), tipo: "tregua", imperio: p(t.imperio_id) });
  }

  // alianças: só as ações aceitas que mudam o quadro público
  const eventos = await sql`
    select e.id::text as id, e.criado_em, e.tipo, e.imperio_id::text as imperio_id, e.alvo_id::text as alvo_id,
           e.resultado, a.id::text as alianca_id, a.nome as alianca_nome, a.sigla as alianca_sigla
    from alianca_eventos e left join aliancas a on a.id = e.alianca_id
    where e.round_id = ${proprio.roundId} and e.aceita and e.criado_em <= ${agora}
      and (e.tipo = 'criar' or (e.tipo = 'responder' and (e.resultado->>'aceito')::boolean)
           or (e.tipo = 'inimigo' and (e.resultado->>'inimigo')::boolean))
      and (${filtro}::bigint is null or e.imperio_id = ${filtro}::bigint or e.alvo_id = ${filtro}::bigint)
    order by e.criado_em desc, e.id desc limit ${TAMANHO_LISTA}`;
  for (const e of eventos) {
    const em = e.criado_em.toISOString();
    const id = `alianca-${e.id}`;
    const r = e.resultado ?? {};
    if (e.tipo === "criar") {
      noticias.push({ id, em, tipo: "alianca_criada", imperio: p(e.imperio_id), alianca: aliancaDe(r.alianca) });
    } else if (e.tipo === "responder") {
      if (filtro !== null && e.alvo_id !== filtro) continue;
      noticias.push({ id, em, tipo: "alianca_entrada", imperio: p(e.alvo_id), alianca: aliancaDe(r.alianca) });
    } else if (filtro === null) {
      noticias.push({
        id,
        em,
        tipo: "alianca_inimiga",
        alianca: { id: e.alianca_id, nome: e.alianca_nome, sigla: e.alianca_sigla },
        inimiga: aliancaDe(r.alianca),
      });
    }
  }

  noticias.sort((a, b) => b.em.localeCompare(a.em) || b.id.localeCompare(a.id));
  // as notícias do jogo começam quando o próprio império foi fundado (o histórico de um alvo fica inteiro)
  const fundado = imperios.find((i) => i.id === proprio.id)!.entrada_em.toISOString();
  const lista = filtro === null ? noticias.filter((n) => n.em >= fundado) : noticias;
  return { imperio: filtro, noticias: lista.slice(0, TAMANHO_LISTA) };
}

// deno-lint-ignore no-explicit-any
const aliancaDe = (a: any): AliancaNoticia => ({ id: String(a?.id ?? ""), nome: a?.nome ?? "", sigla: a?.sigla ?? "" });

function idDoCorpo(corpo: unknown): string | null {
  const v = (corpo as { imperio?: unknown } | null)?.imperio;
  if (v === undefined || v === null) return null;
  if ((typeof v === "string" || typeof v === "number") && /^[1-9]\d{0,17}$/.test(String(v))) return String(v);
  throw pedidoInvalido("império inválido");
}
