/**
 * Fórmulas de economia: eficiência, capacidade de população, produção por turno,
 * custo de explorar e riqueza. Todos os números vêm do Config.
 *
 * A produção acontece quando o jogador gasta turnos: cada turno gasto (governando,
 * construindo, explorando...) rende uma rodada de produção e de crescimento.
 */
import { BONUS_CIV_POR_CONSTRUCAO, civ, type Config, fatorCiv, RECURSOS, type Recursos } from "./config.ts";
import { clonar, type Contexto, type EstadoImperio } from "./estado.ts";

export function zeroRecursos(): Recursos {
  return { ouro: 0, comida: 0, pedra: 0, ferro: 0 };
}

export function eficiencia(config: Config, provincias: number): number {
  return 1 / (1 + provincias / config.eficiencia.divisor);
}

export function totalConstrucoes(estado: EstadoImperio): number {
  return Object.values(estado.construcoes).reduce((s, q) => s + q, 0);
}

export function provinciasLivres(estado: EstadoImperio): number {
  return estado.provincias - totalConstrucoes(estado);
}

export function capacidadePopulacao(config: Config, estado: EstadoImperio): number {
  const p = config.populacao;
  let cap = p.capacidadeCapital + p.capacidadePorProvincia * estado.provincias;
  for (const [tipo, q] of Object.entries(estado.construcoes)) {
    cap += q * tipoConstrucao(config, tipo).capacidadePopulacao;
  }
  return cap * fatorCiv(config, estado.civilizacao, "capacidade_populacao");
}

export function custoExplorar(config: Config, provinciasMax: number): number {
  const { base, a, b } = config.explorar;
  return base + a * provinciasMax ** b;
}

/** Províncias usadas no custo de explorar: o maior tamanho já alcançado, se o config mandar. */
export function provinciasParaExplorar(config: Config, estado: EstadoImperio): number {
  return config.explorar.usaMaiorTamanho ? Math.max(estado.provinciasMax, estado.provincias) : estado.provincias;
}

function tipoConstrucao(config: Config, tipo: string) {
  const t = config.construcoes.tipos[tipo];
  if (!t) throw new Error(`construção desconhecida: ${tipo}`);
  return t;
}

/** Produção bruta de um turno, antes da eficiência e sem manutenção. */
function producaoBase(config: Config, estado: EstadoImperio): Recursos {
  const r = zeroRecursos();
  for (const [tipo, q] of Object.entries(estado.construcoes)) {
    if (q === 0) continue;
    const t = tipoConstrucao(config, tipo);
    const chaveCiv = BONUS_CIV_POR_CONSTRUCAO[tipo];
    const fCiv = chaveCiv ? fatorCiv(config, estado.civilizacao, chaveCiv) : 1;
    const fTerreno = t.bonusTerreno[estado.terreno] ?? 1;
    for (const rec of RECURSOS) r[rec] += q * (t.producao[rec] ?? 0) * fCiv * fTerreno;
  }
  const livres = provinciasLivres(estado);
  for (const rec of RECURSOS) r[rec] += livres * (config.construcoes.provinciaLivre[rec] ?? 0);
  const p = config.populacao;
  r.ouro += estado.populacao * p.taxaPadrao * p.impostoFator;
  return r;
}

/** Manutenção de um turno: tropas e espiões (ouro e comida) e consumo da população (comida). */
export function manutencao(config: Config, estado: EstadoImperio): { tropas: Recursos; populacao: Recursos } {
  const tropas = zeroRecursos();
  for (const [tipo, q] of Object.entries(estado.tropas)) {
    const t = config.tropas[tipo];
    if (!t) throw new Error(`tropa desconhecida: ${tipo}`);
    tropas.ouro += q * t.manutOuro;
    tropas.comida += q * t.manutComida;
  }
  const populacao = zeroRecursos();
  populacao.comida = estado.populacao * config.populacao.consumoComidaPorHabitante;
  return { tropas, populacao };
}

/**
 * Multiplicador de produção do turno: eficiência × penalidade inicial da civilização ×
 * sabotagem × bônus de entrada tardia. Também diz se o bônus tardio continua ligado.
 */
export function fatorProducao(
  config: Config,
  estado: EstadoImperio,
  ctx: Contexto,
): { fator: number; bonusTardio: boolean } {
  let fator = eficiencia(config, estado.provincias);
  const inicial = civ(config, estado.civilizacao).producaoInicial;
  if (inicial && ctx.horasDesdeEntrada < inicial.horas) fator *= inicial.fator;
  if (ctx.sabotado) fator *= 1 - config.espionagem.sabotagem.corteProducao;
  let bonusTardio = estado.bonusTardio;
  if (bonusTardio) {
    const t = config.entradaTardia;
    if (estado.provincias >= t.bonusAteFracaoMediana * ctx.medianaProvincias) bonusTardio = false;
    else fator *= t.bonusProducao;
  }
  return { fator, bonusTardio };
}

/** Produção líquida de um turno (produção menos manutenção). Não altera o estado. */
export function producaoTurno(
  config: Config,
  estado: EstadoImperio,
  ctx: Contexto,
): { liquida: Recursos; bonusTardio: boolean } {
  const { fator, bonusTardio } = fatorProducao(config, estado, ctx);
  const base = producaoBase(config, estado);
  const m = manutencao(config, estado);
  if (ctx.celeirosCheios) m.tropas.comida *= 1 + config.estratagemas.celeirosCheios.manutencaoComida;
  const liquida = zeroRecursos();
  for (const rec of RECURSOS) liquida[rec] = base[rec] * fator - m.tropas[rec] - m.populacao[rec];
  return { liquida, bonusTardio };
}

/**
 * Gasta `n` turnos: cada um rende produção e depois crescimento da população, ou fome
 * se a comida ficar negativa (a comida volta a zero, a população encolhe e a moral cai).
 * Devolve um novo estado; o original não muda. Não confere custo de ação: só turnos.
 */
export function gastarTurnos(config: Config, estado: EstadoImperio, ctx: Contexto, n: number): EstadoImperio {
  if (!Number.isInteger(n) || n < 0) throw new Error(`número de turnos inválido: ${n}`);
  if (n > estado.turnos) throw new Error(`turnos insuficientes: precisa de ${n}, tem ${estado.turnos}`);
  const e = clonar(estado);
  const p = config.populacao;
  for (let i = 0; i < n; i++) {
    const { liquida, bonusTardio } = producaoTurno(config, e, ctx);
    e.bonusTardio = bonusTardio;
    for (const rec of RECURSOS) e.recursos[rec] += liquida[rec];
    if (e.recursos.comida < 0) {
      e.recursos.comida = 0;
      e.populacao *= 1 - p.fome.encolhePorTurno;
      e.moral = Math.max(config.moral.minimo, Math.min(config.moral.maximo, e.moral + p.fome.moralPorTurno));
    } else {
      e.populacao = Math.min(
        capacidadePopulacao(config, e),
        e.populacao * (1 + p.crescimentoPorTurno) + p.crescimentoFixoPorTurno,
      );
    }
  }
  e.turnos -= n;
  return e;
}

/**
 * Riqueza bruta: produção de um turno sem descontar a manutenção do exército
 * (o consumo da população continua descontado), ponderada por recurso.
 * Usa só a eficiência, sem bônus ou penalidades temporários.
 */
export function riquezaBruta(config: Config, estado: EstadoImperio): number {
  const base = producaoBase(config, estado);
  const E = eficiencia(config, estado.provincias);
  const consumo = manutencao(config, estado).populacao;
  let total = 0;
  for (const rec of RECURSOS) total += (base[rec] * E - consumo[rec]) * config.riquezaPesos[rec];
  return total;
}
