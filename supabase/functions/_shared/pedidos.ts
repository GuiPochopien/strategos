/**
 * Leitura dos pedidos que chegam do app. Tudo que vem do app é desconfiado:
 * só os campos esperados são lidos, com o tipo conferido; o resto é ignorado.
 * Custos, turnos e resultados nunca são aceitos do app.
 */
import type { Pedido, Predefinicao, TipoAtaque } from "./deps.ts";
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
  // treinar vários tipos não manda "n" (o total sai das tropas)
  const n = acao === "treinar" ? 0 : inteiro(o, "n");
  switch (acao) {
    case "governar":
    case "explorar":
    case "reforcar_muralha":
    case "exercicio":
    case "imposto":
      return { acao, n };
    case "treinar": {
      // vários tipos de uma vez: {acao: "treinar", tropas: {lanceiros: 50, cavalaria: 100}}
      if (o.tropas !== undefined) {
        const tropasPedidas = tropas(o);
        const total = Object.values(tropasPedidas).reduce((s, q) => s + q, 0);
        if (total < 1) throw pedidoInvalido("escolha ao menos uma unidade");
        return { acao, tropas: tropasPedidas, n: total };
      }
      return { acao, tipo: texto(o, "tipo", 30), n: inteiro(o, "n") };
    }
    case "construir":
    case "demolir":
    case "dispensar":
      return { acao, tipo: texto(o, "tipo", 30), n };
    default:
      throw pedidoInvalido(
        'campo "acao" deve ser "construir", "demolir", "explorar", "treinar", "dispensar", "reforcar_muralha", ' +
          '"exercicio", "imposto" ou "governar"',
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
    nomeExibicao: o.nomeExibicao === undefined || o.nomeExibicao === null ? null : texto(o, "nomeExibicao", 16),
    nomeImperio: texto(o, "nomeImperio", 16),
    civilizacao: texto(o, "civilizacao", 30),
  };
}

/** Ações de combate: têm rotas próprias no serviço (travas e históricos diferentes do lote). */
export const ACOES_COMBATE = [
  "atacar",
  "parecer_fraco",
  "espionar",
  "sabotar",
  "tregua",
  "formacao_defesa",
  "predefinicao",
] as const;

export type PedidoCombate =
  | { acao: "atacar"; alvo: string; tipo: TipoAtaque; tropas: Record<string, number>; formacao: string | null }
  | { acao: "espionar"; alvo: string }
  | { acao: "sabotar"; alvo: string }
  | { acao: "tregua" }
  /** Decisão 42: por algumas horas, quem espiona vê metade da força. */
  | { acao: "parecer_fraco" }
  /**
   * Escolhe a defesa em uso: null = todas as tropas, sem formação; "civilizacao" = todas com a formação da
   * civilização; um número = a predefinição de defesa dessa posição.
   */
  | { acao: "formacao_defesa"; posicao: number | "civilizacao" | null }
  /** Salva (ou apaga, sem `predefinicao`) a predefinição de `papel` na posição `posicao`. */
  | { acao: "predefinicao"; papel: "ataque" | "defesa"; posicao: number; predefinicao: Predefinicao | null };

export function ehPedidoCombate(corpo: unknown): boolean {
  return typeof corpo === "object" && corpo !== null &&
    (ACOES_COMBATE as readonly unknown[]).includes((corpo as Obj).acao);
}

/** Id de império: inteiro positivo, aceito como número ou texto (os ids são bigint). */
function idImperio(o: Obj, campo: string): string {
  const v = o[campo];
  const t = typeof v === "number" && Number.isSafeInteger(v) ? String(v) : v;
  if (typeof t !== "string" || !/^[1-9][0-9]{0,17}$/.test(t)) {
    throw pedidoInvalido(`campo "${campo}" deve ser o id de um império`);
  }
  return t;
}

function textoOuNulo(o: Obj, campo: string, max = 30): string | null {
  return o[campo] === undefined || o[campo] === null ? null : texto(o, campo, max);
}

/** Tropas enviadas: {tipo: quantidade}. Os tipos e as quantidades são conferidos pelas regras. */
function tropas(o: Obj): Record<string, number> {
  const v = o.tropas;
  if (typeof v !== "object" || v === null || Array.isArray(v) || Object.keys(v).length > 20) {
    throw pedidoInvalido('campo "tropas" deve ser um objeto {tipo: quantidade}');
  }
  const r: Record<string, number> = {};
  for (const tipo of Object.keys(v as Obj)) {
    if (tipo.length > 30) throw pedidoInvalido("tipo de tropa grande demais");
    r[tipo] = inteiro(v as Obj, tipo);
  }
  return r;
}

function papelInvalido(): never {
  throw pedidoInvalido('campo "papel" deve ser "ataque" ou "defesa"');
}

export function lerPedidoCombate(corpo: unknown): PedidoCombate {
  const o = objeto(corpo);
  switch (o.acao) {
    case "atacar": {
      const tipo = o.tipo;
      if (tipo !== "invasao" && tipo !== "saque") throw pedidoInvalido('campo "tipo" deve ser "invasao" ou "saque"');
      return {
        acao: "atacar",
        alvo: idImperio(o, "alvo"),
        tipo,
        tropas: tropas(o),
        formacao: textoOuNulo(o, "formacao"),
      };
    }
    case "espionar":
      return { acao: "espionar", alvo: idImperio(o, "alvo") };
    case "sabotar":
      return { acao: "sabotar", alvo: idImperio(o, "alvo") };
    case "tregua":
      return { acao: "tregua" };
    case "parecer_fraco":
      return { acao: "parecer_fraco" };
    case "formacao_defesa":
      return {
        acao: "formacao_defesa",
        posicao: o.posicao === null || o.posicao === undefined
          ? null
          : o.posicao === "civilizacao"
          ? "civilizacao"
          : inteiro(o, "posicao"),
      };
    case "predefinicao": {
      const papel = o.papel === "defesa" ? "defesa" : o.papel === "ataque" ? "ataque" : papelInvalido();
      return {
        acao: "predefinicao",
        papel,
        posicao: inteiro(o, "posicao"),
        predefinicao: o.apagar === true ? null : {
          nome: texto(o, "nome", 24),
          papel,
          tropas: tropas(o),
          formacao: textoOuNulo(o, "formacao"),
        },
      };
    }
    default:
      throw pedidoInvalido(`campo "acao" deve ser um de: ${ACOES_COMBATE.join(", ")}`);
  }
}
