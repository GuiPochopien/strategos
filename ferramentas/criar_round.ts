/**
 * Cria um round com a versão atual do game_config.json (ferramenta de administração).
 *
 * Uso (DATABASE_URL = conexão direta ao Postgres do projeto, com o papel postgres):
 *   deno run --allow-net --allow-env --allow-read=game_config.json ferramentas/criar_round.ts \
 *     --nome "Alfa 1" [--alfa] [--inicio 2027-01-10T12:00:00Z] [--ativar] [--treino]
 *
 * Com --treino, cria também os impérios de treino (ver criar_treino.ts).
 *
 * A duração vem do config: round.dias, ou round.dias_beta_alfa com --alfa.
 * Se o mesmo conteúdo de config já estiver no banco, reaproveita a linha (mesmo hash).
 */
import postgres from "npm:postgres@3.4.11";
import { carregarConfig } from "../pacotes/regras/mod.ts";
import { criarImperiosDeTreino } from "./criar_treino.ts";

type Sql = postgres.Sql;

export interface OpcoesRound {
  nome: string;
  inicio: Date;
  alfa: boolean;
  ativar: boolean;
}

export async function criarRound(sql: Sql, configJson: Record<string, unknown>, op: OpcoesRound) {
  carregarConfig(configJson); // recusa config inválido antes de gravar
  const rodada = configJson.round as Record<string, number>;
  const dias = op.alfa ? rodada.dias_beta_alfa : rodada.dias;
  if (typeof dias !== "number" || dias <= 0) throw new Error("round.dias inválido no config");

  return await sql.begin(async (tx) => {
    const [nova] = await tx`
      insert into config_regras (versao, conteudo) values (${String(configJson._versao)}, ${
      tx.json(configJson as never)
    })
      on conflict (hash) do nothing returning id::text`;
    const configId = nova?.id ??
      (await tx`
        select id::text from config_regras
        where hash = encode(sha256(convert_to(${tx.json(configJson as never)}::jsonb::text, 'UTF8')), 'hex')`)[0].id;
    const fim = new Date(op.inicio.getTime() + dias * 24 * 3_600_000);
    const [round] = await tx`
      insert into rounds (nome, config_id, inicio, fim, estado)
      values (${op.nome}, ${configId}, ${op.inicio}, ${fim}, ${op.ativar ? "ativo" : "preparando"})
      returning id::text, fim`;
    return { roundId: round.id as string, configId: configId as string, fim: round.fim as Date };
  });
}

if (import.meta.main) {
  const args = Deno.args;
  const valor = (nome: string) => {
    const i = args.indexOf(nome);
    return i >= 0 ? args[i + 1] : undefined;
  };
  const nome = valor("--nome");
  const url = Deno.env.get("DATABASE_URL");
  if (!nome || !url) {
    console.error('uso: DATABASE_URL=... criar_round.ts --nome "Alfa 1" [--alfa] [--inicio ISO] [--ativar] [--treino]');
    Deno.exit(1);
  }
  const sql = postgres(url, { max: 1, prepare: false });
  try {
    const configJson = JSON.parse(Deno.readTextFileSync("game_config.json"));
    const r = await criarRound(sql, configJson, {
      nome,
      inicio: valor("--inicio") ? new Date(valor("--inicio")!) : new Date(),
      alfa: args.includes("--alfa"),
      ativar: args.includes("--ativar"),
    });
    console.log(`round ${r.roundId} criado (config ${r.configId}), termina em ${r.fim.toISOString()}`);
    if (args.includes("--treino")) {
      const ids = await criarImperiosDeTreino(sql, r.roundId);
      console.log(`${ids.length} impérios de treino criados`);
    }
  } finally {
    await sql.end();
  }
}
