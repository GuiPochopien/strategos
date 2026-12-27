/**
 * Fórmulas de economia: eficiência, capacidade de população, produção por turno,
 * custo de explorar e riqueza. Todos os números vêm do Config.
 *
 * A produção acontece quando o jogador gasta turnos: cada turno gasto (governando,
 * construindo, explorando...) rende uma rodada de produção e de crescimento.
 */
import {
  arredondar,
  BONUS_CIV_POR_CONSTRUCAO,
  civ,
  type Config,
  fatorCiv,
  RECURSOS,
  type Recursos,
  terrenoEfetivo,
} from "./config.ts";
import { efeitoClima } from "./clima.ts";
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
    const porCasa = tipoConstrucao(config, tipo).capacidadePopulacao;
    // economia pelo relógio: a casa vale `capacidade_por_casa` do bloco novo (80 no lugar de 25)
    cap += q * (porCasa > 0 && config.economiaRelogio ? config.economiaRelogio.capacidadePorCasa : porCasa);
  }
  return cap * fatorCiv(config, estado.civilizacao, "capacidade_populacao");
}

export function custoExplorar(config: Config, provinciasMax: number): number {
  const { base, a, b } = config.explorar;
  return arredondar(config, base + a * provinciasMax ** b);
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

/**
 * Produção bruta de um turno por fonte, antes da eficiência e sem manutenção: uma entrada por
 * tipo de construção que produz, "provincias_livres" e "imposto".
 */
export function producaoPorFonte(
  config: Config,
  estado: EstadoImperio,
  clima?: string | null,
): Record<string, Recursos> {
  const fClima = efeitoClima(config, clima).producaoConstrucao;
  const fontes: Record<string, Recursos> = {};
  for (const [tipo, q] of Object.entries(estado.construcoes)) {
    if (q === 0) continue;
    const t = tipoConstrucao(config, tipo);
    if (Object.keys(t.producao).length === 0) continue;
    const chaveCiv = BONUS_CIV_POR_CONSTRUCAO[tipo];
    const fCiv = chaveCiv ? fatorCiv(config, estado.civilizacao, chaveCiv) : 1;
    const fTerreno = t.bonusTerreno[terrenoEfetivo(config, estado.terreno) ?? ""] ?? 1;
    const r = zeroRecursos();
    const f = fCiv * fTerreno * (fClima[tipo] ?? 1);
    for (const rec of RECURSOS) r[rec] = q * (t.producao[rec] ?? 0) * f;
    fontes[tipo] = r;
  }
  const livres = provinciasLivres(estado);
  const rLivres = zeroRecursos();
  for (const rec of RECURSOS) rLivres[rec] = livres * (config.construcoes.provinciaLivre[rec] ?? 0);
  fontes["provincias_livres"] = rLivres;
  const imposto = zeroRecursos();
  imposto.ouro = estado.populacao * taxaDe(config, estado) * config.populacao.impostoFator;
  fontes["imposto"] = imposto;
  return fontes;
}

/** Produção bruta de um turno, antes da eficiência e sem manutenção (com o clima do dia, se houver). */
export function producaoBase(config: Config, estado: EstadoImperio, clima?: string | null): Recursos {
  const r = zeroRecursos();
  for (const f of Object.values(producaoPorFonte(config, estado, clima))) for (const rec of RECURSOS) r[rec] += f[rec];
  return r;
}

/** Taxa de imposto do império (a padrão do config, se ele nunca escolheu outra). */
export function taxaDe(config: Config, estado: EstadoImperio): number {
  return estado.taxa ?? config.populacao.taxaPadrao;
}

/**
 * Manutenção de um turno: tropas e espiões (ouro e comida), consumo da população (comida)
 * e muralha (pedra: nível × províncias × fator do config).
 */
export function manutencao(
  config: Config,
  estado: EstadoImperio,
): { tropas: Recursos; populacao: Recursos; muralha: Recursos } {
  const tropas = zeroRecursos();
  // as tropas em marcha também comem e recebem soldo
  for (const [tipo, q] of [...Object.entries(estado.tropas), ...Object.entries(estado.tropasFora ?? {})]) {
    const t = config.tropas[tipo];
    if (!t) throw new Error(`tropa desconhecida: ${tipo}`);
    tropas.ouro += q * t.manutOuro;
    tropas.comida += q * t.manutComida;
  }
  const populacao = zeroRecursos();
  populacao.comida = estado.populacao * config.populacao.consumoComidaPorHabitante;
  const muralha = zeroRecursos();
  muralha.pedra = estado.muralha * estado.provincias * config.muralha.manutencaoPedraPorNivelPorProvincia;
  return { tropas, populacao, muralha };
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
  const base = producaoBase(config, estado, ctx.clima);
  const m = manutencao(config, estado);
  if (ctx.celeirosCheios) m.tropas.comida *= 1 + config.estratagemas.celeirosCheios.manutencaoComida;
  const liquida = zeroRecursos();
  for (const rec of RECURSOS) {
    liquida[rec] = arredondar(config, base[rec] * fator - m.tropas[rec] - m.populacao[rec] - m.muralha[rec]);
  }
  return { liquida, bonusTardio };
}

/** Uma linha da conta de um recurso: de onde vem (positivo) ou para onde vai (negativo), por turno. */
export interface LinhaProducao {
  /** Tipo de construção, "provincias_livres", "imposto", "tropas", "populacao" ou "muralha". */
  fonte: string;
  valor: number;
}

/**
 * A conta da produção de um turno, recurso por recurso, para o jogador entender de onde vem e para
 * onde vai cada recurso. As fontes já vêm com o fator do turno (eficiência, sabotagem...), então a
 * soma das linhas de um recurso é a produção líquida de `producaoTurno`. Linhas zeradas ficam de fora.
 */
export function producaoDetalhada(
  config: Config,
  estado: EstadoImperio,
  ctx: Contexto,
): { fator: number; linhas: Record<keyof Recursos, LinhaProducao[]> } {
  const { fator } = fatorProducao(config, estado, ctx);
  const m = manutencao(config, estado);
  if (ctx.celeirosCheios) m.tropas.comida *= 1 + config.estratagemas.celeirosCheios.manutencaoComida;
  const linhas = { ouro: [], comida: [], pedra: [], ferro: [] } as Record<keyof Recursos, LinhaProducao[]>;
  const fontes: [string, Recursos, number][] = [
    ...Object.entries(producaoPorFonte(config, estado, ctx.clima)).map(([f, r]) =>
      [f, r, fator] as [string, Recursos, number]
    ),
    ["tropas", m.tropas, -1],
    ["populacao", m.populacao, -1],
    ["muralha", m.muralha, -1],
  ];
  for (const [fonte, r, mult] of fontes) {
    for (const rec of RECURSOS) if (r[rec] !== 0) linhas[rec].push({ fonte, valor: r[rec] * mult });
  }
  return { fator, linhas };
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
    // sem ouro para pagar o exército, parte das tropas deserta (o ouro nunca fica negativo por isso)
    if (e.recursos.ouro < 0) {
      e.recursos.ouro = 0;
      for (const [tipo, q] of Object.entries(e.tropas)) {
        if (q > 0) e.tropas[tipo] = q - Math.min(q, Math.ceil(q * config.treino.desercaoSemOuroFracaoPorTurno));
      }
    }
    // sem pedra para manter a muralha, ela cai (a pedra nunca fica negativa por isso)
    if (e.recursos.pedra < 0 && e.muralha > 0) {
      e.recursos.pedra = 0;
      e.muralha = Math.max(0, e.muralha - config.muralha.semPedraPerdeNiveisPorTurno);
    }
    // imposto acima da padrão tira moral e freia o crescimento; abaixo, o contrário
    const d = taxaDe(config, e) - p.taxaPadrao;
    if (d !== 0) {
      e.moral = Math.max(
        config.moral.minimo,
        Math.min(config.moral.maximo, e.moral - d * p.efeitoTaxa.moralPorTurnoPorPonto),
      );
    }
    if (e.recursos.comida < 0) {
      e.recursos.comida = 0;
      e.populacao *= 1 - p.fome.encolhePorTurno;
      e.moral = Math.max(config.moral.minimo, Math.min(config.moral.maximo, e.moral + p.fome.moralPorTurno));
    } else {
      const crescimento = p.crescimentoPorTurno * Math.max(0, 1 - d * p.efeitoTaxa.crescimentoPorPonto);
      e.populacao = Math.min(
        capacidadePopulacao(config, e),
        e.populacao * (1 + crescimento) + p.crescimentoFixoPorTurno,
      );
      // imposto acima do padrão: parte da população foge (vale também com a população no máximo)
      if (d > 0) e.populacao *= 1 - d * p.efeitoTaxa.fugaPopulacaoPorPonto;
    }
  }
  e.turnos -= n;
  return e;
}

/**
 * Gasta `n` do contador do império: no modo antigo são turnos, que rendem produção (`gastarTurnos`); com a economia
 * pelo relógio é energia, que só diminui (a produção anda sozinha).
 */
export function gastarContador(config: Config, estado: EstadoImperio, ctx: Contexto, n: number): EstadoImperio {
  if (!config.economiaRelogio) return gastarTurnos(config, estado, ctx, n);
  if (n > estado.turnos) throw new Error(`energia insuficiente: precisa de ${n}, tem ${estado.turnos}`);
  const e = clonar(estado);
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
