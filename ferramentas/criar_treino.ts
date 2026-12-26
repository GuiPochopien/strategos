/**
 * Cria impérios de treino num round (ferramenta de administração).
 *
 * São impérios sem dono, de tamanhos variados, para quem joga sozinho no alfa poder
 * espionar e atacar (passos "espionar_imperio_treino" e "atacar_imperio_treino" do
 * tutorial). O servidor não age por eles: não treinam nem crescem; só sofrem os ataques
 * e o desgaste diário como qualquer império.
 *
 * Uso (DATABASE_URL = conexão direta ao Postgres do projeto):
 *   deno run --allow-net --allow-env ferramentas/criar_treino.ts --round 1 [--tamanhos 12,20,30,45,70,100]
 *
 * Os números abaixo descrevem só estes impérios de teste (não são regras do jogo): soldados
 * e construções proporcionais às províncias, para haver alvos fracos e fortes.
 */
import postgres from "npm:postgres@3.4.11";
import {
  carregarConfig,
  criarImperio,
  formacoesDisponiveis,
  requisitosAtendidos,
  soldados,
} from "../pacotes/regras/mod.ts";

type Sql = postgres.Sql;

export const TAMANHOS_PADRAO = [12, 20, 30, 45, 70, 100];

/** Composição dos impérios de treino, por província. */
const SOLDADOS_POR_PROVINCIA: Record<string, number> = {
  infantaria: 1.35,
  lanceiros: 0.45,
  arqueiros: 0.6,
  cavalaria: 0.3,
};
const ESPIOES_POR_PROVINCIA = 0.2;
const CONSTRUCOES_POR_PROVINCIA: Record<string, number> = {
  mercado: 0.35,
  fazenda: 0.25,
  mina: 0.1,
  casa: 0.1,
};
const PROVINCIAS_POR_NIVEL_DE_MURALHA = 10;
const FORMACAO_DEFESA = "muralha_de_escudos";

export async function criarImperiosDeTreino(
  sql: Sql,
  roundId: string,
  tamanhos = TAMANHOS_PADRAO,
) {
  return await sql.begin(async (tx) => {
    const [round] = await tx`
      select r.inicio, c.conteudo from rounds r join config_regras c on c.id = r.config_id where r.id = ${roundId}`;
    if (!round) throw new Error(`round ${roundId} não existe`);
    const config = carregarConfig(round.conteudo);
    const civs = Object.keys(config.civilizacoes);
    const ids: string[] = [];

    for (const [i, provincias] of tamanhos.entries()) {
      const civilizacao = civs[i % civs.length];
      const terreno = config.terrenos[i % config.terrenos.length];
      const base = criarImperio(config, {
        civilizacao,
        terreno,
        horasDesdeInicioRound: 0,
      });
      if (!base.ok) throw new Error(base.mensagem);
      const e = base.estado;
      e.provincias = e.provinciasMax = provincias;
      for (const [tipo, f] of Object.entries(SOLDADOS_POR_PROVINCIA)) {
        if (tipo in config.tropas) e.tropas[tipo] = Math.round(provincias * f);
      }
      e.tropas.espioes = Math.round(provincias * ESPIOES_POR_PROVINCIA);
      for (const [tipo, f] of Object.entries(CONSTRUCOES_POR_PROVINCIA)) {
        if (tipo in config.construcoes.tipos) {
          e.construcoes[tipo] = Math.floor(provincias * f);
        }
      }
      e.muralha = Math.floor(provincias / PROVINCIAS_POR_NIVEL_DE_MURALHA);
      // defendem com tudo numa predefinição de defesa com a muralha de escudos (metade é infantaria)
      const defesa = Object.fromEntries(
        Object.entries(e.tropas).filter(([t]) => t in SOLDADOS_POR_PROVINCIA),
      );
      const formacao =
        formacoesDisponiveis(config, civilizacao, "defesa").includes(
            FORMACAO_DEFESA,
          ) &&
          requisitosAtendidos(config, FORMACAO_DEFESA, defesa)
          ? FORMACAO_DEFESA
          : null;
      const predefinicoes = {
        ataque: [],
        defesa: [{ nome: "Defesa", papel: "defesa", tropas: defesa, formacao }],
      };

      const [imp] = await tx`
        insert into imperios (round_id, jogador_id, treino, nome, civilizacao, terreno, provincias, provincias_max,
                              ouro, comida, pedra, ferro, populacao, moral, prestigio, elo, turnos,
                              turnos_calculados_em, entrada_em, protegido_ate, muralha, desgaste_dia,
                              predefinicoes, defesa_ativa)
        values (${roundId}, null, true, ${`Treino ${provincias}`}, ${civilizacao}, ${terreno}, ${provincias},
                ${provincias}, ${e.recursos.ouro}, ${e.recursos.comida}, ${e.recursos.pedra}, ${e.recursos.ferro},
                ${e.populacao}, ${e.moral}, ${e.prestigio}, ${base.elo}, ${e.turnos}, ${round.inicio},
                ${round.inicio}, ${round.inicio}, ${e.muralha}, ${e.desgasteDia},
                ${tx.json(predefinicoes)}, 0)
        returning id::text`;
      const linhas = (m: Record<string, number>) =>
        Object.entries(m).map(([tipo, quantidade]) => ({
          imperio_id: imp.id,
          tipo,
          quantidade,
        }));
      await tx`insert into imperio_construcoes ${tx(linhas(e.construcoes))}`;
      await tx`insert into imperio_tropas ${tx(linhas(e.tropas))}`;
      ids.push(imp.id);
      console.log(
        `  ${`Treino ${provincias}`}: ${civilizacao}, ${terreno}, ${
          soldados(e)
        } soldados`,
      );
    }
    return ids;
  });
}

if (import.meta.main) {
  const args = Deno.args;
  const valor = (nome: string) => {
    const i = args.indexOf(nome);
    return i >= 0 ? args[i + 1] : undefined;
  };
  const roundId = valor("--round");
  const url = Deno.env.get("DATABASE_URL");
  if (!roundId || !url) {
    console.error(
      "uso: DATABASE_URL=... criar_treino.ts --round ID [--tamanhos 12,20,30]",
    );
    Deno.exit(1);
  }
  const tamanhos = valor("--tamanhos")?.split(",").map(Number) ??
    TAMANHOS_PADRAO;
  if (tamanhos.some((t) => !Number.isInteger(t) || t < 1)) {
    console.error("--tamanhos: lista de inteiros positivos");
    Deno.exit(1);
  }
  const sql = postgres(url, { max: 1, prepare: false });
  try {
    const ids = await criarImperiosDeTreino(sql, roundId, tamanhos);
    console.log(`${ids.length} impérios de treino criados no round ${roundId}`);
  } finally {
    await sql.end();
  }
}
