/**
 * Cria um round com a versão atual do game_config.json (ferramenta de administração).
 *
 * Uso (DATABASE_URL = conexão direta ao Postgres do projeto, com o papel postgres):
 *   deno run --allow-net --allow-env --allow-read=game_config.json ferramentas/criar_round.ts \
 *     --nome "Alfa 1" [--alfa] [--inicio 2027-01-10T12:00:00Z] [--ativar] [--treino]
 *
 * Com --treino, cria também os impérios de treino (ver criar_treino.ts).
 * Com --ativar, o round ativo de antes (se houver) passa a "encerrado": o resultado dele continua em /encerramento.
 *
 * Round de teste acelerado (só a cópia do config deste round muda; versão vira "0.3-teste"):
 *   --turnos-por-hora 30 --dias 3 --protecao-horas 2
 *
 * A duração vem do config: round.dias, ou round.dias_beta_alfa com --alfa.
 * Se o mesmo conteúdo de config já estiver no banco, reaproveita a linha (mesmo hash).
 */
import postgres from "npm:postgres@3.4.11";
import {
  carregarConfig,
  type Config,
  turnosAtaque,
} from "../pacotes/regras/mod.ts";
import { criarImperiosDeTreino } from "./criar_treino.ts";

type Sql = postgres.Sql;

export interface OpcoesRound {
  nome: string;
  inicio: Date;
  alfa: boolean;
  ativar: boolean;
  /** Round de teste acelerado: muda só a cópia do config gravada para este round. */
  ajustes?: AjustesTeste;
}

export interface AjustesTeste {
  /** Turnos por hora (o máximo acumulado acompanha, para continuar valendo as mesmas horas). */
  turnosPorHora?: number;
  /** Duração do round em dias (no lugar de round.dias / dias_beta_alfa). */
  dias?: number;
  /** Horas de proteção de quem entra. */
  protecaoHoras?: number;
}

/**
 * Devolve uma cópia do config com os ajustes de teste, marcada na versão (`0.3-teste`), para o
 * round acelerado nunca se confundir com um round normal. Viradas de dia (desgaste, exercício
 * por dia) continuam a cada 24 h.
 */
export function aplicarAjustes(
  configJson: Record<string, unknown>,
  a: AjustesTeste,
): Record<string, unknown> {
  const c = structuredClone(configJson) as Record<
    string,
    Record<string, unknown>
  >;
  const positivo = (nome: string, v: number | undefined) => {
    if (v !== undefined && !(Number.isFinite(v) && v > 0)) {
      throw new Error(`${nome} deve ser um número maior que zero`);
    }
    return v !== undefined;
  };
  if (positivo("turnos por hora", a.turnosPorHora)) {
    const t = c.turnos as Record<string, number>;
    t.maximo_acumulado = Math.round(
      (t.maximo_acumulado / t.por_hora) * a.turnosPorHora!,
    );
    t.por_hora = a.turnosPorHora!;
  }
  if (positivo("dias", a.dias)) {
    (c.round as Record<string, number>).dias = a.dias!;
    (c.round as Record<string, number>).dias_beta_alfa = a.dias!;
  }
  if (positivo("horas de proteção", a.protecaoHoras)) {
    (c.inicio as Record<string, number>).protecao_horas = a.protecaoHoras!;
  }
  if (a.turnosPorHora || a.dias || a.protecaoHoras) {
    (c as Record<string, unknown>)._versao = `${configJson._versao}-teste`;
  }
  return c;
}

export async function criarRound(
  sql: Sql,
  configOriginal: Record<string, unknown>,
  op: OpcoesRound,
) {
  const configJson = op.ajustes
    ? aplicarAjustes(configOriginal, op.ajustes)
    : configOriginal;
  const config = carregarConfig(configJson); // recusa config inválido antes de gravar
  const rodada = configJson.round as Record<string, number>;
  const dias = op.alfa ? rodada.dias_beta_alfa : rodada.dias;
  if (typeof dias !== "number" || dias <= 0) {
    throw new Error("round.dias inválido no config");
  }

  return await sql.begin(async (tx) => {
    // só um round ativo por vez: o anterior encerra (o fim dele fica como estava, ou agora se ainda corria)
    if (op.ativar) {
      await tx`
        update rounds set estado = 'encerrado', fim = case when inicio < now() and fim > now() then now() else fim end
        where estado = 'ativo'`;
    }
    const [nova] = await tx`
      insert into config_regras (versao, conteudo) values (${
      String(configJson._versao)
    }, ${tx.json(configJson as never)})
      on conflict (hash) do nothing returning id::text`;
    const configId = nova?.id ??
      (await tx`
        select id::text from config_regras
        where hash = encode(sha256(convert_to(${
        tx.json(configJson as never)
      }::jsonb::text, 'UTF8')), 'hex')`)[0].id;
    const fim = new Date(op.inicio.getTime() + dias * 24 * 3_600_000);
    const [round] = await tx`
      insert into rounds (nome, config_id, inicio, fim, estado)
      values (${op.nome}, ${configId}, ${op.inicio}, ${fim}, ${
      op.ativar ? "ativo" : "preparando"
    })
      returning id::text, fim`;
    return {
      roundId: round.id as string,
      configId: configId as string,
      fim: round.fim as Date,
      resumo: resumoDoRound(config),
    };
  });
}

/** Os números que mais mudam entre versões, para conferir na hora que o round saiu com o config certo. */
export function resumoDoRound(c: Config): string {
  const sim = (v: boolean) => (v ? "sim" : "não");
  return [
    `atacar custa ${turnosAtaque(c, "roma")} turnos (Mongóis ${
      turnosAtaque(c, "mongois")
    })`,
    `demolir ${c.acoesTurnos["demolir"] ?? 0} turno(s)`,
    `tutorial obrigatório: ${sim(c.tutorialObrigatorio)}`,
    `presentes do tutorial na criação do império: ${sim(c.tutorialNaEntrada)}`,
  ].join("; ");
}

if (import.meta.main) {
  const args = Deno.args;
  const valor = (nome: string) => {
    const i = args.indexOf(nome);
    return i >= 0 ? args[i + 1] : undefined;
  };
  const numero = (
    v: string | undefined,
  ) => (v === undefined ? undefined : Number(v));
  const nome = valor("--nome");
  const url = Deno.env.get("DATABASE_URL");
  if (!nome || !url) {
    console.error(
      'uso: DATABASE_URL=... criar_round.ts --nome "Alfa 1" [--alfa] [--inicio ISO] [--ativar] [--treino]\n' +
        "  teste acelerado: [--turnos-por-hora N] [--dias N] [--protecao-horas N]",
    );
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
      ajustes: {
        turnosPorHora: numero(valor("--turnos-por-hora")),
        dias: numero(valor("--dias")),
        protecaoHoras: numero(valor("--protecao-horas")),
      },
    });
    console.log(
      `round ${r.roundId} criado (config ${r.configId}), termina em ${r.fim.toISOString()}`,
    );
    console.log(r.resumo);
    if (args.includes("--treino")) {
      const ids = await criarImperiosDeTreino(sql, r.roundId);
      console.log(`${ids.length} impérios de treino criados`);
    }
  } finally {
    await sql.end();
  }
}
