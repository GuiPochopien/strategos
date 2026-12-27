/**
 * Sabotagem: espiões tentam cortar a produção de outro império por algumas horas.
 * Não existe no simulador; as escolhas foram decididas pelo dono do projeto:
 * - chance como a da espionagem, com o peso do defensor da sabotagem;
 * - a falha custa espiões como na espionagem (e o servidor avisa o alvo);
 * - sabotagens não somam: uma nova só renova a duração.
 * A Pérsia sabota por mais tempo (`duracao_sabotagem`).
 */
import { type Config, fatorCiv, RECURSOS, type Recursos, textoFaltaContador, TIPO_ESPIAO } from "./config.ts";
import { gastarContador, zeroRecursos } from "./economia.ts";
import { clonar, type Contexto, type EstadoImperio } from "./estado.ts";
import type { Sorteio } from "./sorteio.ts";
import { foraDoAlcanceDosEspioes } from "./espionagem.ts";

export interface RelatorioSabotagem {
  sucesso: boolean;
  chance: number;
  /** Só no sucesso: horas de produção cortada no alvo, a partir de agora. */
  duracaoHoras: number | null;
  /** Só no sucesso: fração da produção cortada (0,2 = −20%). */
  corteProducao: number | null;
  /** Só na falha: espiões perdidos. */
  espioesPerdidos: number;
}

export type MotivoRecusaSabotagem = "sem_espioes" | "turnos_insuficientes" | "fora_do_alcance";

export type ResultadoSabotagem =
  | { ok: true; sabotador: EstadoImperio; relatorio: RelatorioSabotagem; turnosGastos: number; producao: Recursos }
  | { ok: false; motivo: MotivoRecusaSabotagem; mensagem: string };

function forcaEspioes(config: Config, e: EstadoImperio): number {
  return (e.tropas[TIPO_ESPIAO] ?? 0) / Math.max(1, e.provincias) * fatorCiv(config, e.civilizacao, "espionagem");
}

/** Chance de sucesso: a / (a + peso da sabotagem × d), entre o mínimo e o máximo da espionagem. */
export function chanceSabotagem(config: Config, sabotador: EstadoImperio, alvo: EstadoImperio): number {
  const { chanceMin, chanceMax } = config.espionagem;
  const a = forcaEspioes(config, sabotador);
  const d = forcaEspioes(config, alvo);
  if (a <= 0) return chanceMin;
  return Math.min(chanceMax, Math.max(chanceMin, a / (a + config.espionagem.sabotagem.pesoDefensor * d)));
}

/** Horas que uma sabotagem bem-sucedida dura (a civilização do sabotador pode alongar). */
export function duracaoSabotagem(config: Config, sabotador: EstadoImperio): number {
  return config.espionagem.sabotagem.duracaoHoras * fatorCiv(config, sabotador.civilizacao, "duracao_sabotagem");
}

export function sabotar(
  config: Config,
  sabotador: EstadoImperio,
  ctx: Contexto,
  alvo: EstadoImperio,
  sorteio: Sorteio,
  /** O alvo tem o estratagema "espiões duplos" guardado: a tentativa falha. */
  espioesDuplos = false,
): ResultadoSabotagem {
  if ((sabotador.tropas[TIPO_ESPIAO] ?? 0) < 1) {
    return { ok: false, motivo: "sem_espioes", mensagem: "treine espiões para sabotar" };
  }
  const longe = foraDoAlcanceDosEspioes(config, sabotador, alvo);
  if (longe) return { ok: false, motivo: "fora_do_alcance", mensagem: longe };
  const turnos = config.acoesTurnos.sabotar;
  if (sabotador.turnos < turnos) {
    return {
      ok: false,
      motivo: "turnos_insuficientes",
      mensagem: textoFaltaContador(config, "sabotar", turnos, sabotador.turnos),
    };
  }
  const chance = chanceSabotagem(config, sabotador, alvo);
  const e = clonar(gastarContador(config, sabotador, ctx, turnos));
  const producao = zeroRecursos();
  for (const rec of RECURSOS) producao[rec] = e.recursos[rec] - sabotador.recursos[rec];

  const sucesso = sorteio.uniforme() < chance && !espioesDuplos;
  const relatorio: RelatorioSabotagem = {
    sucesso,
    chance,
    duracaoHoras: sucesso ? duracaoSabotagem(config, sabotador) : null,
    corteProducao: sucesso ? config.espionagem.sabotagem.corteProducao : null,
    espioesPerdidos: 0,
  };
  if (!sucesso) {
    relatorio.espioesPerdidos = Math.round(e.tropas[TIPO_ESPIAO] * config.espionagem.falhaPerdeEspioes);
    e.tropas[TIPO_ESPIAO] -= relatorio.espioesPerdidos;
  }
  return { ok: true, sabotador: e, relatorio, turnosGastos: turnos, producao };
}
