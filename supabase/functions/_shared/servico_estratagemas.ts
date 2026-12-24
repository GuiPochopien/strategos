/**
 * Estratagemas no servidor: comprar com prestígio ({acao: "comprar_estratagema", n}) e usar
 * ({acao: "estratagema", tipo}). Nenhuma das duas gasta turnos. Os efeitos ficam em colunas
 * do império; o ataque, a espionagem e a sabotagem os leem e consomem (servico_combate.ts) e
 * os celeiros cheios entram no contexto das regras (prepararImperio).
 */
import { comprarEstratagemas, type Config, type Sql, TIPOS_ESTRATAGEMA, usarEstratagema } from "./deps.ts";
import { pedidoInvalido, roundEncerrado, semImperio } from "./erros.ts";
import { configPorId, type Imperio, imperioDoJogador, registrarAcao, salvarEstado } from "./repositorio.ts";
import { prepararImperio } from "./servico.ts";

export const ACOES_ESTRATAGEMA = ["comprar_estratagema", "estratagema"] as const;

type Pedido = { acao: "comprar_estratagema"; n: number } | { acao: "estratagema"; tipo: string };

export function ehPedidoEstratagema(corpo: unknown): boolean {
  return typeof corpo === "object" && corpo !== null &&
    (ACOES_ESTRATAGEMA as readonly unknown[]).includes((corpo as Record<string, unknown>).acao);
}

function lerPedido(corpo: unknown): Pedido {
  const o = corpo as Record<string, unknown>;
  if (o.acao === "comprar_estratagema") {
    if (typeof o.n !== "number" || !Number.isInteger(o.n) || o.n < 1 || o.n > 1000) {
      throw pedidoInvalido('campo "n" deve ser um inteiro entre 1 e 1000');
    }
    return { acao: "comprar_estratagema", n: o.n };
  }
  if (typeof o.tipo !== "string" || o.tipo.length > 40) {
    throw pedidoInvalido(`campo "tipo" deve ser um de: ${TIPOS_ESTRATAGEMA.join(", ")}`);
  }
  return { acao: "estratagema", tipo: o.tipo };
}

const iso = (ms: number | null, agora: Date) => ms !== null && ms > agora.getTime() ? new Date(ms).toISOString() : null;

/** Para a tela: quantos o império tem, o preço e o que está em efeito. */
export function estadoEstratagemas(config: Config, imp: Imperio, agora: Date) {
  const e = config.estratagemas;
  return {
    disponiveis: imp.estratagemas,
    custoPrestigio: e.custoPrestigio,
    ativos: {
      marchaForcada: imp.ativos.marchaForcada,
      espioesDuplos: imp.ativos.espioesDuplos,
      fortificadoAte: iso(imp.ativos.fortificadoAte, agora),
      celeirosAte: iso(imp.ativos.celeirosAte, agora),
    },
    efeitos: {
      marchaForcadaTurnos: e.marchaForcadaTurnos,
      fortificar: e.fortificar,
      celeirosCheios: e.celeirosCheios,
    },
  };
}

export async function acaoEstratagema(sql: Sql, jogadorId: string, corpo: unknown, agora: Date, confirmar: boolean) {
  const pedido = lerPedido(corpo);
  const executar = async (tx: Sql) => {
    const imp = await imperioDoJogador(tx, jogadorId, confirmar);
    if (!imp) throw semImperio();
    if (agora >= imp.roundFim) throw roundEncerrado();
    const config = await configPorId(tx, imp.configId);
    const { relogio, estado, entregues } = await prepararImperio(tx, config, imp, agora);
    const base = { confirmada: confirmar, pedido };
    const registrar = (resposta: { ok: boolean }, depois: unknown) =>
      registrarAcao(tx, {
        roundId: imp.roundId,
        imperioId: imp.id,
        jogadorId,
        configId: imp.configId,
        tipo: pedido.acao,
        pedido: corpo,
        aceita: resposta.ok,
        resultado: resposta,
        turnosGastos: 0,
        estadoAntes: { estado, relogio, estratagemas: imp.estratagemas, ativos: imp.ativos },
        estadoDepois: depois,
        em: agora,
      });

    if (pedido.acao === "comprar_estratagema") {
      const r = comprarEstratagemas(config, estado, pedido.n);
      const resposta = r.ok
        ? { ok: true as const, n: r.n, custoPrestigio: r.custoPrestigio, prestigioDepois: r.estado.prestigio }
        : { ok: false as const, motivo: r.motivo, mensagem: r.mensagem };
      if (!confirmar) return { ...base, ...resposta };
      if (r.ok) {
        await salvarEstado(tx, imp.id, r.estado, relogio.calculadosEm, entregues);
        await tx`update imperios set estratagemas = estratagemas + ${r.n} where id = ${imp.id}`;
      }
      await registrar(resposta, r.ok ? { estado: r.estado, relogio, estratagemas: imp.estratagemas + r.n } : null);
      return { ...base, ...resposta };
    }

    const r = usarEstratagema(config, imp.ativos, imp.estratagemas, pedido.tipo, agora.getTime());
    const resposta = r.ok
      ? {
        ok: true as const,
        tipo: pedido.tipo,
        duracaoHoras: r.duracaoHoras,
        ate: iso(
          pedido.tipo === "fortificar"
            ? r.ativos.fortificadoAte
            : pedido.tipo === "celeiros_cheios"
            ? r.ativos.celeirosAte
            : null,
          agora,
        ),
      }
      : { ok: false as const, motivo: r.motivo, mensagem: r.mensagem };
    if (!confirmar) return { ...base, ...resposta };
    if (r.ok) {
      const a = r.ativos;
      await tx`
        update imperios set estratagemas = estratagemas - 1, marcha_forcada = ${a.marchaForcada},
          espioes_duplos = ${a.espioesDuplos},
          fortificado_ate = ${a.fortificadoAte === null ? null : new Date(a.fortificadoAte)},
          celeiros_ate = ${a.celeirosAte === null ? null : new Date(a.celeirosAte)}, atualizado_em = now()
        where id = ${imp.id}`;
    }
    await registrar(resposta, r.ok ? { estratagemas: imp.estratagemas - 1, ativos: r.ativos } : null);
    return { ...base, ...resposta };
  };
  if (!confirmar) return await executar(sql);
  return await sql.begin((tx) => executar(tx as unknown as Sql));
}
