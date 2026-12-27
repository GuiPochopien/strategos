/**
 * Economia pelo relógio (decisão 39): a cada turno de relógio (20 minutos com 3 por hora) o império produz, paga a
 * manutenção das obras, das tropas e da muralha, alimenta os habitantes e a população cresce ou encolhe. Nenhuma
 * ação gasta turnos de produção; o jogador decide o que construir, manter, demolir e dispensar para o saldo por
 * turno não ficar negativo.
 *
 * O servidor não tem tarefa agendada: a cada leitura aplica, um a um, os turnos inteiros que passaram desde a
 * última conta (`avancarEconomia`), com o clima do dia de cada turno. As sobras de unidade (tropas que desertam e
 * obras que fecham aos poucos) ficam em `estado.fracoes`, para o resultado não depender de quantas leituras houve.
 */
import {
  arredondar,
  civ,
  type Config,
  type ConfigEconomiaRelogio,
  RECURSOS,
  type Recursos,
  TIPO_ESPIAO,
} from "./config.ts";
import { aplicarDesgaste } from "./desgaste.ts";
import {
  capacidadePopulacao,
  eficiencia,
  manutencao,
  producaoPorFonte,
  taxaDe,
  totalConstrucoes,
  zeroRecursos,
} from "./economia.ts";
import { clonar, type Contexto, type EstadoImperio } from "./estado.ts";

const MS_POR_HORA = 3_600_000;

/** O bloco da economia pelo relógio; erro se o round está no modo antigo. */
export function economia(config: Config): ConfigEconomiaRelogio {
  if (!config.economiaRelogio) throw new Error("este round não usa a economia pelo relógio");
  return config.economiaRelogio;
}

export function msPorTurnoEconomia(config: Config): number {
  return MS_POR_HORA / economia(config).turnosPorHora;
}

/** Obras que precisam de trabalhadores: as que produzem algum recurso (mercado, fazenda, mina). */
function obrasProdutivas(config: Config, e: EstadoImperio): number {
  let n = 0;
  for (const [tipo, q] of Object.entries(e.construcoes)) {
    if (Object.keys(config.construcoes.tipos[tipo]?.producao ?? {}).length > 0) n += q;
  }
  return n;
}

/** Soldados (sem espiões), os em marcha incluídos: eles contam na população, mas não trabalham. */
function soldadosTodos(e: EstadoImperio): number {
  let n = 0;
  for (const fonte of [e.tropas, e.tropasFora ?? {}]) {
    for (const [tipo, q] of Object.entries(fonte)) if (tipo !== TIPO_ESPIAO) n += q;
  }
  return n;
}

/** Peso da manutenção das obras: cresce com o tamanho do império, até `maximo`. */
export function pesoManutencao(config: Config, e: EstadoImperio): number {
  const ec = economia(config);
  return Math.min(ec.manutencaoMaximo, 1 + Math.max(totalConstrucoes(e), e.provincias) / ec.manutencaoDivisor);
}

/** Trabalhadores: habitantes que não são soldados, as vagas das obras e a fração delas que tem gente. */
export interface Trabalho {
  vagas: number;
  soldados: number;
  trabalhadores: number;
  /** Fração das vagas com gente (1 = todas as obras trabalham). */
  fracao: number;
}

export function trabalho(config: Config, e: EstadoImperio): Trabalho {
  const ec = economia(config);
  const vagas = ec.trabalhadoresPorObra * obrasProdutivas(config, e);
  const soldados = soldadosTodos(e);
  const trabalhadores = Math.max(0, e.populacao - soldados);
  return { vagas, soldados, trabalhadores, fracao: Math.min(1, trabalhadores / Math.max(1, vagas)) };
}

/** Uma linha da conta do turno: de onde vem (positivo) ou para onde vai (negativo) cada recurso. */
export interface LinhaTurno {
  fonte: string;
  valor: number;
}

/**
 * A conta de um turno, sem mudar o estado: as linhas por recurso (a soma é o saldo antes de arredondar), o saldo
 * arredondado e a produção bruta (obras, províncias livres e imposto, sem gastos), que define o teto do armazém.
 */
export interface ContaDoTurno {
  linhas: Record<keyof Recursos, LinhaTurno[]>;
  saldo: Recursos;
  bruta: Recursos;
}

export function contaDoTurno(config: Config, e: EstadoImperio, ctx: Contexto): ContaDoTurno {
  const ec = economia(config);
  const ef = eficiencia(config, e.provincias);
  const k = pesoManutencao(config, e);
  const w = trabalho(config, e).fracao;
  // bônus de civilização, clima e sabotagem valem sobre a produção das obras (e a penalidade inicial da China)
  let fObras = ef * w;
  const inicial = civ(config, e.civilizacao).producaoInicial;
  if (inicial && ctx.horasDesdeEntrada < inicial.horas) fObras *= inicial.fator;
  if (ctx.sabotado) fObras *= 1 - config.espionagem.sabotagem.corteProducao;

  const linhas = { ouro: [], comida: [], pedra: [], ferro: [] } as Record<keyof Recursos, LinhaTurno[]>;
  const bruta = zeroRecursos();
  const somar = (fonte: string, rec: keyof Recursos, v: number, conta = false) => {
    if (v === 0) return;
    linhas[rec].push({ fonte, valor: v });
    if (conta) bruta[rec] += v;
  };
  const fontes = producaoPorFonte(config, e, ctx.clima);
  for (const [fonte, r] of Object.entries(fontes)) {
    if (fonte === "provincias_livres" || fonte === "imposto") continue;
    for (const rec of RECURSOS) somar(fonte, rec, r[rec] * fObras, true);
  }
  // Províncias livres: o ouro cai com o peso da manutenção (a comida e a pedra não, como nos casos de referência).
  const solo = Math.max(0, 1 - (k - 1) / ec.divisorProvinciaLivre);
  const livres = fontes["provincias_livres"];
  for (const rec of RECURSOS) somar("provincias_livres", rec, livres[rec] * ef * (rec === "ouro" ? solo : 1), true);
  somar("imposto", "ouro", e.populacao * taxaDe(config, e) * config.populacao.impostoFator, true);

  for (const [tipo, q] of Object.entries(e.construcoes)) {
    const gasto = ec.manutencao[tipo];
    if (!gasto || q === 0) continue;
    for (const rec of RECURSOS) somar(`manutencao_${tipo}`, rec, -q * (gasto[rec] ?? 0) * k);
  }
  const m = manutencao(config, e);
  if (ctx.celeirosCheios) m.tropas.comida *= 1 + config.estratagemas.celeirosCheios.manutencaoComida;
  for (const rec of RECURSOS) {
    somar("tropas", rec, -m.tropas[rec]);
    somar("populacao", rec, -m.populacao[rec]);
    somar("muralha", rec, -m.muralha[rec]);
  }
  const saldo = zeroRecursos();
  for (const rec of RECURSOS) saldo[rec] = arredondar(config, linhas[rec].reduce((s, l) => s + l.valor, 0));
  return { linhas, saldo, bruta };
}

/** Ouro da próxima exploração e a comida que ela pede (P atual, ou o maior já alcançado se o config mandar). */
export function custoExplorarNovo(config: Config, e: EstadoImperio): Recursos {
  const x = economia(config).explorar;
  const p = x.usaMaiorTamanho ? Math.max(e.provinciasMax, e.provincias) : e.provincias;
  const c = zeroRecursos();
  c.ouro = arredondar(config, x.base + x.a * p ** x.b);
  c.comida = arredondar(config, x.comidaPorProvincia * p);
  return c;
}

/** Teto de cada recurso no armazém: o maior entre o mínimo, N turnos da produção bruta e M explorações de ouro. */
export function tetoArmazem(config: Config, e: EstadoImperio, bruta: Recursos): Recursos {
  const a = economia(config).armazem;
  const explorar = custoExplorarNovo(config, e).ouro * a.exploracoes;
  const teto = zeroRecursos();
  for (const rec of RECURSOS) teto[rec] = Math.max(a.minimo, a.turnos * bruta[rec], explorar);
  return teto;
}

/** Tira `fracao` de `q` unidades, guardando a sobra em `fracoes[chave]`; devolve quantas saem agora. */
function perderAosPoucos(e: EstadoImperio, chave: string, q: number, fracao: number): number {
  if (q <= 0 || fracao <= 0) return 0;
  e.fracoes ??= {};
  const acumulado = (e.fracoes[chave] ?? 0) + q * fracao;
  const perde = Math.min(q, Math.floor(acumulado + 1e-9));
  e.fracoes[chave] = acumulado - perde;
  return perde;
}

function desertar(e: EstadoImperio, fracao: number, motivo: string) {
  for (const [tipo, q] of Object.entries(e.tropas)) {
    if (tipo === TIPO_ESPIAO) continue;
    e.tropas[tipo] = q - perderAosPoucos(e, `${motivo}:${tipo}`, q, fracao);
  }
}

/** Um turno de relógio: produção, gastos, armazém, falta de recursos e população. Devolve um estado novo. */
export function turnoRelogio(config: Config, estado: EstadoImperio, ctx: Contexto): EstadoImperio {
  const ec = economia(config);
  const e = clonar(estado);
  const { saldo, bruta } = contaDoTurno(config, estado, ctx);
  const teto = tetoArmazem(config, estado, bruta);
  for (const rec of RECURSOS) {
    const v = saldo[rec];
    // acima do teto não se perde nada: só para de acumular
    if (v > 0) e.recursos[rec] = Math.max(e.recursos[rec], Math.min(teto[rec], e.recursos[rec] + v));
    else e.recursos[rec] += v;
  }

  let fome = false;
  if (e.recursos.comida < 0) {
    fome = true;
    e.recursos.comida = 0;
    e.populacao *= 1 - ec.semComida.populacao;
    desertar(e, ec.semComida.tropas, "fome");
    e.moral = Math.max(config.moral.minimo, e.moral + ec.semComida.moral);
    // fecham primeiro as obras que gastam mais comida (mercado, depois mina); a província fica livre
    let fecham = perderAosPoucos(e, "obras", totalConstrucoes(e), ec.semComida.obrasFecham);
    const ordem = Object.keys(e.construcoes)
      .filter((t) => (ec.manutencao[t]?.comida ?? 0) > 0)
      .sort((a, b) => (ec.manutencao[b].comida ?? 0) - (ec.manutencao[a].comida ?? 0));
    for (const tipo of ordem) {
      const sai = Math.min(fecham, e.construcoes[tipo] ?? 0);
      e.construcoes[tipo] -= sai;
      fecham -= sai;
    }
  }
  if (e.recursos.ouro < 0) {
    e.recursos.ouro = 0;
    desertar(e, ec.semOuro.tropas, "ouro");
  }
  if (e.recursos.pedra < 0) {
    e.recursos.pedra = 0;
    if (e.muralha > 0) e.muralha = Math.max(0, e.muralha - config.muralha.semPedraPerdeNiveisPorTurno);
  }
  if (e.recursos.ferro < 0) e.recursos.ferro = 0;

  // imposto acima do padrão tira moral e afasta gente; abaixo, o contrário (como no modo antigo, por turno)
  const p = config.populacao;
  const d = taxaDe(config, e) - p.taxaPadrao;
  if (d !== 0) {
    e.moral = Math.max(
      config.moral.minimo,
      Math.min(config.moral.maximo, e.moral - d * p.efeitoTaxa.moralPorTurnoPorPonto),
    );
  }
  const cap = capacidadePopulacao(config, e);
  if (e.populacao > cap) {
    e.populacao = Math.max(cap, e.populacao * (1 - ec.excessoPopulacaoPorTurno));
  } else if (!fome) {
    const c = ec.crescimentoPopulacao;
    const efeito = Math.max(c.efeitoImpostoMinimo, 1 - d * p.efeitoTaxa.crescimentoPorPonto);
    e.populacao = Math.min(cap, e.populacao + (e.populacao * c.fracao + c.fixo) * efeito);
  }
  if (d > 0) e.populacao *= 1 - d * p.efeitoTaxa.fugaPopulacaoPorPonto;
  return e;
}

/** Algo que acontece num instante e muda o império (ex.: um exército que volta com o saque). */
export interface EventoRelogio {
  em: number;
  aplicar: (e: EstadoImperio) => EstadoImperio;
}

/**
 * Aplica os turnos de relógio inteiros entre `de` e `ate` (milissegundos), na ordem: antes de cada turno, os eventos
 * que já aconteceram e o desgaste dos dias que viraram. `contexto(t)` dá o contexto do round no instante t (clima,
 * sabotagem...). Devolve o estado e até onde o tempo já virou turno (a sobra fica para a próxima conta).
 */
export function avancarEconomia(
  config: Config,
  estado: EstadoImperio,
  de: number,
  ate: number,
  contexto: (t: number) => Contexto,
  eventos: EventoRelogio[] = [],
): { estado: EstadoImperio; em: number } {
  const intervalo = msPorTurnoEconomia(config);
  const n = Math.max(0, Math.floor((ate - de) / intervalo));
  const fila = [...eventos].sort((a, b) => a.em - b.em);
  let e = estado;
  for (let i = 0; i < n; i++) {
    const t = de + i * intervalo;
    while (fila.length > 0 && fila[0].em <= t) e = fila.shift()!.aplicar(e);
    const ctx = contexto(t);
    e = aplicarDesgaste(config, e, ctx.diaDoRound);
    e = turnoRelogio(config, e, ctx);
  }
  for (const ev of fila) if (ev.em <= ate) e = ev.aplicar(e);
  const em = de + n * intervalo;
  return { estado: { ...e, economiaEm: em }, em };
}
