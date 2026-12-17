/**
 * Leitura dos pedidos que chegam do app. Tudo que vem do app é desconfiado:
 * só os campos esperados são lidos, com o tipo conferido; o resto é ignorado.
 * Custos, turnos e resultados nunca são aceitos do app.
 */
import type { Pedido } from "./deps.ts";
import { pedidoInvalido } from "./erros.ts";

type Obj = Record<string, unknown>;

function objeto(corpo: unknown): Obj {
  if (typeof corpo !== "object" || corpo === null || Array.isArray(corpo)) {
    throw pedidoInvalido("corpo deve ser um objeto JSON");
  }
  return corpo as Obj;
}

function texto(o: Obj, campo: string, max = 60): string {
  const v = o[campo];
  if (typeof v !== "string" || v.trim().length === 0 || v.length > max) {
    throw pedidoInvalido(`campo "${campo}" deve ser um texto de até ${max} caracteres`);
  }
  return v.trim();
}

function inteiro(o: Obj, campo: string): number {
  const v = o[campo];
  if (typeof v !== "number" || !Number.isSafeInteger(v)) {
    throw pedidoInvalido(`campo "${campo}" deve ser um número inteiro`);
  }
  return v;
}

/**
 * Pedido de ação em lote: {acao, n}, com `tipo` em construir (construção) e treinar (tropa).
 * O tipo é conferido contra o config pelas regras.
 */
export function lerPedidoAcao(corpo: unknown): Pedido {
  const o = objeto(corpo);
  const acao = o.acao;
  const n = inteiro(o, "n");
  switch (acao) {
    case "governar":
    case "explorar":
    case "reforcar_muralha":
    case "exercicio":
      return { acao, n };
    case "construir":
    case "treinar":
      return { acao, tipo: texto(o, "tipo", 30), n };
    default:
      throw pedidoInvalido(
        'campo "acao" deve ser "governar", "construir", "explorar", "treinar", "reforcar_muralha" ou "exercicio"',
      );
  }
}

export interface PedidoEntrar {
  nomeExibicao: string | null;
  nomeImperio: string;
  civilizacao: string;
}

export function lerPedidoEntrar(corpo: unknown): PedidoEntrar {
  const o = objeto(corpo);
  return {
    nomeExibicao: o.nomeExibicao === undefined || o.nomeExibicao === null ? null : texto(o, "nomeExibicao", 24),
    nomeImperio: texto(o, "nomeImperio", 30),
    civilizacao: texto(o, "civilizacao", 30),
  };
}
