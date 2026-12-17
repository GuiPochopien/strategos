/**
 * Camada HTTP da função `jogo`: rotas, CORS, autenticação e conversão de erros.
 * Recebe as dependências por parâmetro, para os testes rodarem sem o Supabase.
 *
 * Rotas (todas POST, corpo JSON, cabeçalho Authorization: Bearer <token do usuário>):
 *   /jogo/round    → round ativo, civilizações e se o jogador pode entrar
 *   /jogo/estado   → estado do império com números derivados
 *   /jogo/previa   → custo e resultado de uma ação em lote, sem gravar
 *   /jogo/acao     → executa a ação em lote e registra no histórico
 *   /jogo/entrar   → entra no round ativo
 */
import type { Sql } from "./deps.ts";
import { ErroServico } from "./erros.ts";
import {
  acaoEmLote,
  entrarNoRound,
  infoRound,
  obterEstado,
} from "./servico.ts";

export interface Dependencias {
  sql: Sql;
  /** Devolve o id do usuário do token, ou lança ErroServico 401. */
  autenticar: (token: string) => Promise<string>;
  agora?: () => Date;
}

const TAMANHO_MAXIMO_CORPO = 4096;

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(status: number, corpo: unknown): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
}

function erro(status: number, codigo: string, mensagem: string): Response {
  return json(status, { erro: codigo, mensagem });
}

export function criarHandler(
  deps: Dependencias,
): (req: Request) => Promise<Response> {
  const agora = deps.agora ?? (() => new Date());
  return async (req) => {
    if (req.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS });
    }
    if (req.method !== "POST") {
      return erro(405, "metodo_nao_permitido", "use POST");
    }

    const rota = new URL(req.url).pathname.split("/").filter(Boolean).pop() ??
      "";
    if (!["round", "estado", "previa", "acao", "entrar"].includes(rota)) {
      return erro(404, "rota_desconhecida", rota);
    }

    try {
      const token = req.headers.get("Authorization")?.match(/^Bearer (.+)$/)
        ?.[1];
      if (!token) throw new ErroServico("nao_autenticado", 401, "faça login");
      const jogadorId = await deps.autenticar(token);

      const texto = await req.text();
      if (texto.length > TAMANHO_MAXIMO_CORPO) {
        throw new ErroServico("pedido_invalido", 413, "pedido grande demais");
      }
      let corpo: unknown = {};
      if (texto.trim()) {
        try {
          corpo = JSON.parse(texto);
        } catch {
          throw new ErroServico("pedido_invalido", 400, "JSON inválido");
        }
      }

      switch (rota) {
        case "round":
          return json(200, await infoRound(deps.sql, jogadorId, agora()));
        case "estado":
          return json(200, await obterEstado(deps.sql, jogadorId, agora()));
        case "previa":
          return json(
            200,
            await acaoEmLote(deps.sql, jogadorId, corpo, agora(), false),
          );
        case "acao":
          return json(
            200,
            await acaoEmLote(deps.sql, jogadorId, corpo, agora(), true),
          );
        default:
          return json(
            201,
            await entrarNoRound(deps.sql, jogadorId, corpo, agora()),
          );
      }
    } catch (e) {
      if (e instanceof ErroServico) return erro(e.status, e.codigo, e.message);
      console.error(e);
      return erro(500, "erro_interno", "erro inesperado no servidor");
    }
  };
}
