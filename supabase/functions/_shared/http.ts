/**
 * Camada HTTP da função `jogo`: rotas, CORS, autenticação e conversão de erros.
 * Recebe as dependências por parâmetro, para os testes rodarem sem o Supabase.
 *
 * Rotas (todas POST, corpo JSON, cabeçalho Authorization: Bearer <token do usuário>):
 *   /jogo/round    → round ativo, civilizações e se o jogador pode entrar
 *   /jogo/estado   → estado do império com números derivados
 *   /jogo/previa   → custo de uma ação (em lote, de combate ou do tutorial), sem gravar
 *   /jogo/acao     → executa a ação e registra no histórico
 *   /jogo/entrar   → entra no round ativo
 *   /jogo/alvos    → impérios do round com os dados públicos e as espionagens válidas
 *   /jogo/relatorios → batalhas, espionagens feitas e tentativas sofridas
 *   /jogo/ranking  → Domínio e Estratego do round, com a posição do próprio império
 *   /jogo/noticias → notícias do round ({imperio}: só o histórico público desse império)
 *   /jogo/ausencia → o que aconteceu desde a última ação do jogador
 *   /jogo/encerramento → resultado do último round terminado do jogador (rankings no fim, medalhas, próximo round)
 *   /jogo/alianca  → a aliança do jogador (membros, convites, pedidos, inimigos, mural) ou as do round
 */
import type { Sql } from "./deps.ts";
import { ErroServico } from "./erros.ts";
import { ehPedidoCombate } from "./pedidos.ts";
import { acaoEmLote, entrarNoRound, infoRound, obterEstado } from "./servico.ts";
import { acaoCombate, listarAlvos, listarRelatorios } from "./servico_combate.ts";
import { relatorioAusencia } from "./servico_ausencia.ts";
import { listarNoticias } from "./servico_noticias.ts";
import { listarRanking } from "./servico_ranking.ts";
import { encerramento } from "./servico_encerramento.ts";
import { acaoAlianca, ehPedidoAlianca, painelAlianca } from "./servico_aliancas.ts";
import { acaoEstratagema, ehPedidoEstratagema } from "./servico_estratagemas.ts";
import {
  acaoTutorial,
  ehPedidoTutorial,
  entregarPassosCumpridos,
  entregarPresentesDaEntrada,
  recusaDoTutorial,
} from "./servico_tutorial.ts";

export interface Dependencias {
  sql: Sql;
  /** Devolve o id do usuário do token, ou lança ErroServico 401. */
  autenticar: (token: string) => Promise<string>;
  agora?: () => Date;
  /**
   * Trava do tutorial obrigatório (só a ação do passo atual). Desligada (decisão 47): o app não tem tutorial, então
   * nenhum round trava, nem os criados com `tutorial_obrigatorio: true`. Só o teste do tutorial a liga.
   */
  travaDoTutorial?: boolean;
}

const TAMANHO_MAXIMO_CORPO = 4096;
const ROTAS = [
  "round",
  "estado",
  "previa",
  "acao",
  "entrar",
  "alvos",
  "relatorios",
  "ranking",
  "noticias",
  "ausencia",
  "alianca",
  "encerramento",
];

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(status: number, corpo: unknown): Response {
  return new Response(JSON.stringify(corpo), { status, headers: { ...CORS, "Content-Type": "application/json" } });
}

function erro(status: number, codigo: string, mensagem: string): Response {
  return json(status, { erro: codigo, mensagem });
}

export function criarHandler(deps: Dependencias): (req: Request) => Promise<Response> {
  const agora = deps.agora ?? (() => new Date());
  return async (req) => {
    if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
    if (req.method !== "POST") return erro(405, "metodo_nao_permitido", "use POST");

    const rota = new URL(req.url).pathname.split("/").filter(Boolean).pop() ?? "";
    if (!ROTAS.includes(rota)) return erro(404, "rota_desconhecida", rota);

    try {
      const token = req.headers.get("Authorization")?.match(/^Bearer (.+)$/)?.[1];
      if (!token) throw new ErroServico("nao_autenticado", 401, "faça login");
      const jogadorId = await deps.autenticar(token);

      const texto = await req.text();
      if (texto.length > TAMANHO_MAXIMO_CORPO) throw new ErroServico("pedido_invalido", 413, "pedido grande demais");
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
        case "acao": {
          const confirmar = rota === "acao";
          // alianças: não gastam turnos nem mexem no império, valem também durante o tutorial
          if (ehPedidoAlianca(corpo)) {
            return json(200, await acaoAlianca(deps.sql, jogadorId, corpo, agora(), confirmar));
          }
          // tutorial obrigatório: enquanto não acaba (ou não é pulado), só a ação do passo atual (desligado, decisão 47)
          const recusa = deps.travaDoTutorial ? await recusaDoTutorial(deps.sql, jogadorId, corpo) : null;
          if (recusa) return json(200, recusa);
          const executar = ehPedidoTutorial(corpo)
            ? acaoTutorial
            : ehPedidoEstratagema(corpo)
            ? acaoEstratagema
            : ehPedidoCombate(corpo)
            ? acaoCombate
            : acaoEmLote;
          const resposta = await executar(deps.sql, jogadorId, corpo, agora(), confirmar);
          // tutorial: a recompensa de um passo cumprido entra sozinha, logo depois da ação
          if (confirmar && resposta.ok && !ehPedidoTutorial(corpo)) {
            const tutorial = await entregarPassosCumpridos(deps.sql, jogadorId, agora());
            if (tutorial) return json(200, { ...resposta, tutorial });
          }
          return json(200, resposta);
        }
        case "alvos":
          return json(200, await listarAlvos(deps.sql, jogadorId, agora(), corpo));
        case "relatorios":
          return json(200, await listarRelatorios(deps.sql, jogadorId, agora()));
        case "ranking":
          return json(200, await listarRanking(deps.sql, jogadorId, agora()));
        case "encerramento":
          return json(200, await encerramento(deps.sql, jogadorId, agora()));
        case "alianca":
          return json(200, await painelAlianca(deps.sql, jogadorId, agora()));
        case "ausencia":
          return json(200, await relatorioAusencia(deps.sql, jogadorId, agora()));
        case "noticias":
          return json(200, await listarNoticias(deps.sql, jogadorId, corpo, agora()));
        default: {
          const quando = agora();
          const entrada = await entrarNoRound(deps.sql, jogadorId, corpo, quando);
          await entregarPresentesDaEntrada(deps.sql, jogadorId, quando);
          return json(201, entrada);
        }
      }
    } catch (e) {
      if (e instanceof ErroServico) return erro(e.status, e.codigo, e.message);
      console.error(e);
      // as regras gravadas do round não servem para este servidor nem completadas com as atuais
      if (e instanceof Error && e.name === "ErroConfig") {
        return erro(
          500,
          "config_do_round",
          `as regras gravadas neste round são antigas demais para o servidor (${e.message}): crie um round novo`,
        );
      }
      // tabela ou coluna que não existe: o servidor é mais novo que o banco (faltou aplicar as migrações)
      const codigo = (e as { code?: string })?.code;
      if (codigo === "42P01" || codigo === "42703") {
        return erro(
          500,
          "banco_desatualizado",
          "o banco de dados está numa versão mais antiga que o servidor: rode npx supabase db push --remote",
        );
      }
      return erro(500, "erro_interno", "erro inesperado no servidor");
    }
  };
}
