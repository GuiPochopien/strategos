/**
 * Espionagem: espiões tentam ver o exército e a defesa de outro império (Mundo.espionar
 * do simulador). Um sucesso vale por `espionagem.validade_horas` e tira do ataque a
 * penalidade de "atacar sem informação"; a falha custa uma parte dos espiões e avisa o alvo.
 */
import { type Config, fatorCiv, RECURSOS, type Recursos, textoFaltaContador, TIPO_ESPIAO } from "./config.ts";
import { alcance, forca, tiposSoldado } from "./combate.ts";
import { gastarContador, zeroRecursos } from "./economia.ts";
import { clonar, type Contexto, type EstadoImperio } from "./estado.ts";
import { type Sorteio, SORTEIO_NEUTRO } from "./sorteio.ts";

/** Chance em que a margem de erro começa a diminuir (abaixo dela o sucesso é "apertado"). */
const CHANCE_MARGEM_MAXIMA = 0.5;

export interface RelatorioEspionagem {
  sucesso: boolean;
  /** Chance de sucesso que a tentativa teve. */
  chance: number;
  /** Só no sucesso: força de defesa do alvo contra o exército do espião, com o erro sorteado. */
  forcaDefesaEstimada: number | null;
  /** Só no sucesso: margem de erro da estimativa (0,05 = ±5%). */
  margemErro: number | null;
  /** Só no sucesso: fração de cada tipo de soldado do alvo. */
  composicao: Record<string, number> | null;
  /** Só no sucesso: formação de defesa vista (a emboscada pode passar por "nenhuma"). */
  formacaoDefesa: string | null;
  /** Só no sucesso: fração dos soldados do alvo que está fora, em marcha de volta de um ataque (não defende). */
  emMarcha: number | null;
  /** Só na falha: espiões perdidos. */
  espioesPerdidos: number;
  /**
   * Decisão 42, só para o servidor (nunca vai ao espião): o alvo parecia fraco e o relatório mostrou metade da força.
   * Quem usou o engano vê na notícia, depois do ataque, que ele funcionou.
   */
  enganado?: boolean;
  /** Decisão 42: o alvo tentou parecer fraco, mas a chance do espião era alta e ele viu a verdade (e é avisado). */
  enganoDescoberto?: boolean;
}

/** Engano do alvo (decisão 42): "parecer fraco" ativo; contra império de treino, erro extra e engano não valem. */
export interface EnganoDoAlvo {
  parecendoFraco: boolean;
  treino: boolean;
}

export type MotivoRecusaEspionagem = "sem_espioes" | "turnos_insuficientes" | "fora_do_alcance";

/** Com `espionagem.so_no_alcance`, espionar e sabotar só alvos no alcance do ataque; a mensagem da recusa ou null. */
export function foraDoAlcanceDosEspioes(config: Config, espiao: EstadoImperio, alvo: EstadoImperio): string | null {
  if (!config.espionagem.soNoAlcance) return null;
  const { min, max } = alcance(config, espiao.provincias);
  if (alvo.provincias >= min && alvo.provincias <= max) return null;
  return `os espiões só alcançam impérios com ${Math.ceil(min)} a ${Math.floor(max)} províncias`;
}

export type ResultadoEspionagem =
  | {
    ok: true;
    espiao: EstadoImperio;
    relatorio: RelatorioEspionagem;
    turnosGastos: number;
    producao: Recursos;
  }
  | { ok: false; motivo: MotivoRecusaEspionagem; mensagem: string };

function forcaEspionagem(config: Config, e: EstadoImperio): number {
  return (e.tropas[TIPO_ESPIAO] ?? 0) / Math.max(1, e.provincias) * fatorCiv(config, e.civilizacao, "espionagem");
}

/** Chance de sucesso: a / (a + peso × d), entre o mínimo e o máximo do config. */
export function chanceEspionagem(config: Config, espiao: EstadoImperio, alvo: EstadoImperio): number {
  const { pesoDefensor, chanceMin, chanceMax } = config.espionagem;
  const a = forcaEspionagem(config, espiao);
  const d = forcaEspionagem(config, alvo);
  if (a <= 0) return chanceMin;
  return Math.min(chanceMax, Math.max(chanceMin, a / (a + pesoDefensor * d)));
}

/** Margem de erro do relatório para a chance dada. */
export function margemErro(config: Config, chance: number): number {
  const { apertado, folgado } = config.espionagem.margem;
  if (chance <= CHANCE_MARGEM_MAXIMA) return apertado;
  const t = Math.min(1, (chance - CHANCE_MARGEM_MAXIMA) / (config.espionagem.chanceMax - CHANCE_MARGEM_MAXIMA));
  return apertado - (apertado - folgado) * t;
}

/** Formação de defesa que o espião vê (a emboscada só aparece com chance acima do limite dela). */
function formacaoVista(config: Config, formacao: string | null, chance: number): string | null {
  if (formacao === null) return null;
  const f = config.formacoes[formacao];
  const limite = f?.efeitos["revelada_se_chance_espionagem_acima"];
  return limite !== undefined && chance <= limite ? null : formacao;
}

export function espionar(
  config: Config,
  espiao: EstadoImperio,
  ctx: Contexto,
  alvo: EstadoImperio,
  formacaoDefesaAlvo: string | null,
  sorteio: Sorteio,
  /** O alvo tem o estratagema "espiões duplos" guardado: a tentativa falha. */
  espioesDuplos = false,
  engano: EnganoDoAlvo = { parecendoFraco: false, treino: false },
): ResultadoEspionagem {
  if ((espiao.tropas[TIPO_ESPIAO] ?? 0) < 1) {
    return { ok: false, motivo: "sem_espioes", mensagem: "treine espiões para espionar" };
  }
  const longe = foraDoAlcanceDosEspioes(config, espiao, alvo);
  if (longe) return { ok: false, motivo: "fora_do_alcance", mensagem: longe };
  const turnos = config.acoesTurnos.espionar;
  if (espiao.turnos < turnos) {
    return {
      ok: false,
      motivo: "turnos_insuficientes",
      mensagem: textoFaltaContador(config, "espionar", turnos, espiao.turnos),
    };
  }

  const chance = chanceEspionagem(config, espiao, alvo);
  const e = clonar(gastarContador(config, espiao, ctx, turnos));
  const producao = zeroRecursos();
  for (const rec of RECURSOS) producao[rec] = e.recursos[rec] - espiao.recursos[rec];

  const relatorio: RelatorioEspionagem = {
    sucesso: sorteio.uniforme() < chance && !espioesDuplos,
    chance,
    forcaDefesaEstimada: null,
    margemErro: null,
    composicao: null,
    formacaoDefesa: null,
    emMarcha: null,
    espioesPerdidos: 0,
  };
  if (relatorio.sucesso) {
    const margem = margemErro(config, chance);
    const erro = 1 + (-margem + 2 * margem * sorteio.uniforme());
    const vista = formacaoVista(config, formacaoDefesaAlvo, chance);
    const tipos = tiposSoldado(config);
    const meus = Object.fromEntries(tipos.map((t) => [t, e.tropas[t] ?? 0]));
    const deles = Object.fromEntries(tipos.map((t) => [t, alvo.tropas[t] ?? 0]));
    const total = tipos.reduce((s, t) => s + deles[t], 0);
    relatorio.forcaDefesaEstimada = forca(
      config,
      "defesa",
      { estado: e, tropas: meus },
      { estado: alvo, tropas: deles },
      vista,
      { atacanteEspionouAlvo: true, defensorEspionouAtacante: false },
      SORTEIO_NEUTRO,
    ) * erro;
    relatorio.margemErro = margem;
    const en = config.engano;
    if (en && !engano.treino) {
      // erro extra: a estimativa ainda pode errar até `erro_extra` para mais ou para menos (a tela mostra uma faixa)
      relatorio.forcaDefesaEstimada *= 1 - en.erroExtra + 2 * en.erroExtra * sorteio.uniforme();
      relatorio.margemErro = (1 + margem) * (1 + en.erroExtra) - 1;
      if (engano.parecendoFraco) {
        if (chance >= en.reveladoComChance) relatorio.enganoDescoberto = true;
        else {
          relatorio.forcaDefesaEstimada *= en.fatorVisto;
          relatorio.enganado = true;
        }
      }
    }
    relatorio.composicao = Object.fromEntries(tipos.map((t) => [t, total > 0 ? deles[t] / total : 0]));
    relatorio.formacaoDefesa = vista;
    const fora = tipos.reduce((s, t) => s + (alvo.tropasFora?.[t] ?? 0), 0);
    relatorio.emMarcha = total + fora > 0 ? fora / (total + fora) : 0;
    e.prestigio += config.prestigio.espionagemBemSucedida;
  } else {
    relatorio.espioesPerdidos = Math.round(e.tropas[TIPO_ESPIAO] * config.espionagem.falhaPerdeEspioes);
    e.tropas[TIPO_ESPIAO] -= relatorio.espioesPerdidos;
  }
  return { ok: true, espiao: e, relatorio, turnosGastos: turnos, producao };
}

/**
 * Espionar ou sabotar encerra a proteção de início e a trégua de quem age (`encerra_protecao_e_tregua`),
 * menos contra um império de treino, que é só treino (decisão do dono).
 */
export function encerraAoEspionar(
  config: Config,
  quemAge: { protegido: boolean; emTregua: boolean },
  alvoTreino: boolean,
): { protecao: boolean; tregua: boolean } {
  const vale = config.espionagem.encerraProtecaoETregua && (!alvoTreino || config.espionagem.valeContraTreino);
  return { protecao: vale && quemAge.protegido, tregua: vale && quemAge.emTregua };
}
