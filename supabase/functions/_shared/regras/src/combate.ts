/**
 * Combate: ataque de invasão ou saque contra outro império.
 *
 * O atacante escolhe quantas tropas de cada tipo envia e a formação de ataque; o
 * defensor luta com todos os soldados que tem no território, na formação de defesa
 * que deixou escolhida. As fórmulas seguem o simulador (Mundo.batalha e forca), com
 * os números do config. Diferenças decididas pelo dono do projeto: ver CLAUDE.md.
 *
 * O ataque tem duas partes:
 * - `prepararAtaque`: valida o pedido, gasta os turnos e paga os custos. É também a
 *   prévia: mostra só o custo, nunca a força do alvo.
 * - `resolverBatalha`: sorteia e aplica o resultado aos dois impérios.
 */
import {
  arredondar,
  type Config,
  type ConfigFormacao,
  type ConfigInvasaoFaixa,
  fatorCiv,
  RECURSOS,
  type Recursos,
  terrenoEfetivo,
  textoFaltaContador,
  TIPO_ESPIAO,
} from "./config.ts";
import { gastarContador, zeroRecursos } from "./economia.ts";
import { efeitoClima } from "./clima.ts";
import { clonar, type Contexto, type EstadoImperio } from "./estado.ts";
import { type Sorteio, SORTEIO_NEUTRO } from "./sorteio.ts";

export const TIPOS_ATAQUE = ["invasao", "saque"] as const;
export type TipoAtaque = typeof TIPOS_ATAQUE[number];

/** Tipo de tropa que a formação "fogo grego" destrói. */
const TIPO_CERCO = "cerco";
/** Terreno em que valem os bônus "em planície" (cavalaria atacando, carros de guerra). */
const PLANICIE = "planicie";
/** Abaixo disto a força de defesa conta como este valor (evita dividir por zero). */
const FORCA_MINIMA = 1e-9;

export interface PedidoAtaque {
  tipo: TipoAtaque;
  /** Tropas enviadas por tipo (soldados; espiões não atacam). */
  tropas: Record<string, number>;
  /** Formação de ataque, ou null para nenhuma. */
  formacao: string | null;
}

export interface Elo {
  elo: number;
  /** Batalhas já disputadas (o K do ELO diminui depois de um número delas). */
  batalhas: number;
}

/** O que o servidor sabe sobre os dois impérios no instante do ataque. */
export interface SituacaoAtaque {
  /** O defensor é um império de treino (sem dono): atacá-lo não encerra a proteção. */
  defensorTreino?: boolean;
  /** Formação de defesa escolhida pelo defensor, ou null. */
  formacaoDefesa: string | null;
  /**
   * Tropas da predefinição de defesa ativa (decisão 31): só elas lutam (até o que o defensor tem em casa); as outras
   * não lutam nem morrem. Sem ela (null ou ausente), todas as tropas em casa defendem.
   */
  tropasDefesa?: Record<string, number> | null;
  /** O atacante espionou o alvo com sucesso nas últimas 24 h. */
  atacanteEspionouAlvo: boolean;
  /** O defensor espionou o atacante com sucesso nas últimas 24 h (retirada fingida). */
  defensorEspionouAtacante: boolean;
  /** Horas desde o último ataque que o defensor sofreu (de qualquer um), ou null. */
  horasDesdeAtaqueAoDefensor: number | null;
  /** Horas desde a última invasão vitoriosa deste atacante a este alvo, ou null. */
  horasDesdeInvasaoAoAlvo: number | null;
  /** Ataques que o defensor já sofreu no dia do round. */
  ataquesSofridosHoje: number;
  atacanteProtegido: boolean;
  atacanteEmTregua: boolean;
  defensorProtegido: boolean;
  defensorEmTregua: boolean;
  elo: { atacante: Elo; defensor: Elo };
  /** Estratagema "marcha forçada" guardado pelo atacante (o próximo ataque gasta menos turnos). */
  marchaForcada?: boolean;
  /** Muralha temporária do defensor (estratagema "fortificar"); soma à muralha só na batalha. */
  muralhaTemporariaDefensor?: number;
  /** A aliança do atacante marcou a do defensor como inimiga (decisão 35): a vitória dá prestígio extra. */
  contraInimigo?: boolean;
  /** Horas até a próxima virada de dia do round (para dizer quando o alvo atacado demais volta a ficar disponível). */
  horasAteAmanha?: number;
}

export type MotivoRecusaAtaque =
  | "pedido_invalido"
  | "formacao_indisponivel"
  | "tropas_insuficientes"
  | "em_tregua"
  | "protegido"
  | "alvo_protegido"
  | "alvo_em_tregua"
  | "fora_do_alcance"
  | "alvo_atacado_demais"
  | "invasao_recente"
  | "turnos_insuficientes"
  | "ouro_insuficiente"
  | "comida_insuficiente";

export interface RecusaAtaque {
  ok: false;
  motivo: MotivoRecusaAtaque;
  mensagem: string;
}

export interface AtaquePreparado {
  ok: true;
  /** Atacante depois de gastar os turnos e pagar os custos, antes da batalha. */
  atacante: EstadoImperio;
  /** Tropas que vão à batalha, só os tipos com quantidade > 0. */
  enviadas: Record<string, number>;
  custo: Recursos;
  producao: Recursos;
  turnosGastos: number;
  /** O atacante estava protegido e perde a proteção ao atacar. */
  encerraProtecao: boolean;
  encerraTregua: boolean;
}

export interface RelatorioBatalha {
  tipo: TipoAtaque;
  formacaoAtaque: string | null;
  formacaoDefesa: string | null;
  forcaAtaque: number;
  forcaDefesa: number;
  /** R = força de ataque / força de defesa. */
  razao: number;
  atacanteVenceu: boolean;
  enviadas: Record<string, number>;
  /** Tropas perdidas por tipo (as do atacante incluem as destruídas pelo fogo grego). */
  perdas: { atacante: Record<string, number>; defensor: Record<string, number> };
  ganhos: {
    /** Fator aplicado aos ganhos (metade se o alvo foi atacado há pouco; menos contra quem tem bônus tardio). */
    fator: number;
    provincias: number;
    /** Construções que passaram ao atacante, por tipo. */
    construcoesRecebidas: Record<string, number>;
    /** Construções destruídas na invasão, por tipo. */
    construcoesDestruidas: Record<string, number>;
    /** Decisão 50: províncias vazias da faixa atingida que foram arrasadas (o defensor as perde; ninguém as ganha). */
    provinciasArrasadas?: number;
    /** Decisão 50: províncias da faixa atingida que ficaram com o defensor, intactas. */
    provinciasPreservadas?: number;
    ouro: number;
    comida: number;
    pedra: number;
    ferro: number;
  };
  moral: { atacante: number; defensor: number };
  /** Muralha do defensor: níveis derrubados pelo cerco antes da batalha e perdidos na derrota. */
  muralha: { antes: number; derrubadaCerco: number; perdidaDerrota: number; depois: number };
  prestigio: { atacante: number; defensor: number };
  /** A aliança do atacante marcou a do defensor como inimiga (decisão 35). */
  contraInimigo: boolean;
  elo: { atacante: number; defensor: number };
  /**
   * Prêmio da defesa vencida (decisão 41): tropas do atacante que viraram soldados do defensor, por tipo, e o ouro do
   * atacante que passou ao defensor. Vazio e zero quando o atacante vence ou no modo antigo.
   */
  prisioneiros?: Record<string, number>;
  ouroPremioDefesa?: number;
  /** Decisão 42: o atacante atacou com um relatório enganado pelo "parecer fraco" do defensor (o servidor marca). */
  enganoFuncionou?: boolean;
}

export interface BatalhaResolvida {
  atacante: EstadoImperio;
  defensor: EstadoImperio;
  elo: { atacante: Elo; defensor: Elo };
  relatorio: RelatorioBatalha;
}

/** "3 h", "40 min": tempo curto para as mensagens. */
function textoHoras(horas: number): string {
  return horas >= 1 ? `${Math.ceil(horas)} h` : `${Math.max(1, Math.ceil(horas * 60))} min`;
}

function recusar(motivo: MotivoRecusaAtaque, mensagem: string): RecusaAtaque {
  return { ok: false, motivo, mensagem };
}

/** Tipos de tropa que lutam (todos menos os espiões), na ordem do config. */
export function tiposSoldado(config: Config): string[] {
  return Object.keys(config.tropas).filter((t) => t !== TIPO_ESPIAO);
}

/** Turnos que um ataque gasta (os Mongóis têm um valor próprio). */
export function turnosAtaque(config: Config, civilizacao: string): number {
  const daCiv = config.civilizacoes[civilizacao]?.valores["turnos_ataque"];
  const en = config.energia;
  // energia (decisão 40): o ataque gasta `acoes.atacar`; cada turno que a civilização soma ou tira vale `porTurnoAntigo`
  if (en) return en.acoes["atacar"] + en.porTurnoAntigo * ((daCiv ?? en.turnosAtaqueAntigo) - en.turnosAtaqueAntigo);
  return daCiv ?? config.acoesTurnos.atacar;
}

/** Energia (ou turnos, no modo antigo) que o clima e a marcha forçada somam ao ataque. */
function extraAtaque(config: Config, turnos: number): number {
  return config.energia ? turnos * config.energia.porTurnoAntigo : turnos;
}

/** Formações que a civilização pode usar no papel dado. */
export function formacoesDisponiveis(config: Config, civilizacao: string, papel: "ataque" | "defesa"): string[] {
  return Object.entries(config.formacoes)
    .filter(([, f]) => f.civilizacao === civilizacao || (f.civilizacao === null && config.combate.formacoesGerais))
    .filter(([, f]) => papel === "ataque" ? !f.soDefesa : f.soDefesa || "defesa" in f.efeitos)
    .map(([nome]) => nome);
}

/** A formação vale para estas tropas: cada tipo pedido em `requisitos` tem ao menos a fração mínima. */
export function requisitosAtendidos(config: Config, formacao: string, tropas: Record<string, number>): boolean {
  const p = parcelas(config, tropas);
  return Object.entries(config.formacoes[formacao].requisitos).every(([t, min]) => (p[t] ?? 0) + 1e-9 >= min);
}

/** "60% de infantaria" (o que falta para a formação valer), para as mensagens. */
export function textoRequisitos(config: Config, formacao: string): string {
  return Object.entries(config.formacoes[formacao].requisitos)
    .map(([t, min]) => `${Math.round(min * 100)}% de ${t}`)
    .join(" e ");
}

/** Tropas que defendem: as da predefinição de defesa ativa (até o que há em casa) ou todas. */
export function tropasQueDefendem(
  config: Config,
  defensor: EstadoImperio,
  tropasDefesa: Record<string, number> | null | undefined,
): Record<string, number> {
  const todas = soldadosPorTipo(config, defensor);
  if (!tropasDefesa) return todas;
  return Object.fromEntries(Object.entries(todas).map(([t, q]) => [t, Math.min(q, Math.max(0, tropasDefesa[t] ?? 0))]));
}

/** Províncias que um alvo pode ter para estar ao alcance do atacante. */
export function alcance(config: Config, provinciasAtacante: number): { min: number; max: number } {
  const a = config.combate.alcance;
  return { min: a.min * provinciasAtacante, max: a.max * provinciasAtacante };
}

/** Fração de cada tipo nas tropas dadas (sem espiões). Sem soldados, tudo zero. */
function parcelas(config: Config, tropas: Record<string, number>): Record<string, number> {
  const tipos = tiposSoldado(config);
  const total = tipos.reduce((s, t) => s + Math.max(0, tropas[t] ?? 0), 0);
  return Object.fromEntries(tipos.map((t) => [t, total > 0 ? Math.max(0, tropas[t] ?? 0) / total : 0]));
}

/** Vantagem de um tipo de tropa contra outro (forte, fraca ou 1). */
function vantagem(config: Config, tipo: string, alvo: string): number {
  const t = config.tropas[tipo];
  if (t.forteContra.includes(alvo)) return config.combate.vantagem.forte;
  if (t.fracaContra.includes(alvo) || t.fracaContra.includes("todas")) return config.combate.vantagem.fraca;
  return 1;
}

/** Ruído de um tipo de tropa: normal cortada em ±corte (como no simulador, sorteia de novo fora do corte). */
function ruidoPorTipo(config: Config, sorteio: Sorteio): number {
  const { desvio, corte } = config.combate.ruidoPorTipo;
  for (;;) {
    const x = sorteio.normal(desvio);
    if (Math.abs(x) <= corte) return 1 + x;
  }
}

/** Um lado da batalha: o império e as tropas que lutam. */
export interface LadoCombate {
  estado: EstadoImperio;
  tropas: Record<string, number>;
}

export interface InformacaoCombate {
  atacanteEspionouAlvo: boolean;
  defensorEspionouAtacante: boolean;
  /** Clima do dia da batalha (efeitos em `clima_do_dia`). */
  clima?: string | null;
}

/**
 * Força de um lado da batalha (Mundo.forca do simulador). `atacante` e `defensor`
 * são os dois lados; `papel` diz de qual deles é a força.
 */
export function forca(
  config: Config,
  papel: "ataque" | "defesa",
  atacante: LadoCombate,
  defensor: LadoCombate,
  formacao: string | null,
  info: InformacaoCombate,
  sorteio: Sorteio,
): number {
  const c = config.combate;
  const eu = papel === "ataque" ? atacante : defensor;
  const inimigo = papel === "ataque" ? defensor : atacante;
  const fatorEu = (chave: string) => fatorCiv(config, eu.estado.civilizacao, chave);
  const tipos = tiposSoldado(config);
  const pInimigo = parcelas(config, inimigo.tropas);
  const inimigoSemSoldados = tipos.every((t) => pInimigo[t] === 0);
  const f: ConfigFormacao | undefined = formacao ? config.formacoes[formacao] : undefined;
  const ef = f?.efeitos ?? {};
  const emPlanicie = terrenoEfetivo(config, defensor.estado.terreno) === PLANICIE;
  const clima = efeitoClima(config, info.clima);

  let total = 0;
  for (const t of tipos) {
    const q = eu.tropas[t] ?? 0;
    if (q <= 0) continue;
    // Vantagem média contra a composição do inimigo; contra quem não tem soldados, neutra.
    const v = inimigoSemSoldados ? 1 : tipos.reduce((s, j) => s + pInimigo[j] * vantagem(config, t, j), 0);
    let m = 1;
    if (papel === "ataque") {
      if (t === "infantaria" || t === "lanceiros") m *= fatorEu("ataque_infantaria_lanceiros");
      if (t === "cavalaria") m *= fatorEu("cavalaria");
      if (t === TIPO_CERCO) m *= fatorEu("cerco");
      if (t === "cavalaria" && emPlanicie) m *= c.cavalariaAtacandoEmPlanicie;
      m *= clima.ataqueTropa[t] ?? 1;
      if ("infantaria_lanceiros" in ef && (t === "infantaria" || t === "lanceiros")) {
        m *= pInimigo["cavalaria"] <= ef["se_inimigo_cavalaria_acima"] ? ef["infantaria_lanceiros"] : ef["senao"];
      }
      if ("arqueiros_em_planicie" in ef && t === "arqueiros" && emPlanicie) m *= ef["arqueiros_em_planicie"];
      if ("cavalaria_se_defensor_nao_espionou_24h" in ef && t === "cavalaria") {
        m *= info.defensorEspionouAtacante ? ef["senao"] : ef["cavalaria_se_defensor_nao_espionou_24h"];
      }
    } else if (t === "infantaria") {
      m *= fatorEu("defesa_infantaria");
    }
    // Multiplicador por tipo da formação (flanco: cavalaria e infantaria; besteiros: arqueiros).
    if (t in ef) m *= ef[t];
    total += q * (papel === "ataque" ? config.tropas[t].ataque : config.tropas[t].defesa) * v * m *
      ruidoPorTipo(config, sorteio);
  }

  let r = total;
  const moral = Math.min(config.moral.maximo, Math.max(config.moral.minimo, eu.estado.moral));
  r *= c.moral.base + c.moral.fator * moral / 100;
  if (eu.estado.recursos.comida <= 0) r *= c.fomeForca;
  if (papel === "ataque") {
    r *= fatorEu("ataque");
    if (!info.atacanteEspionouAlvo) r *= c.infoSemEspionagem;
    if (f && !f.soDefesa && "ataque" in ef) r *= ef["ataque"];
  } else {
    r *= fatorEu("defesa");
    r *= c.terrenoDefesa[terrenoEfetivo(config, eu.estado.terreno) ?? ""] ?? 1;
    r *= clima.defesa;
    r *= 1 + bonusMuralha(config, eu.estado.muralha) * fatorCiv(config, atacante.estado.civilizacao, "efeito_muralha");
    if ("defesa" in ef) {
      const minimo = ef["se_infantaria_lanceiros_ao_menos"];
      const p = parcelas(config, eu.tropas);
      if (minimo === undefined || p["infantaria"] + p["lanceiros"] >= minimo) r *= ef["defesa"];
    }
    // testudo: melhor contra arqueiros, pior contra cavalaria, na proporção do exército atacante (somados)
    let testudo = 1;
    for (const [chave, tipo] of [["contra_arqueiros", "arqueiros"], ["contra_cavalaria", "cavalaria"]]) {
      if (chave in ef) testudo += (ef[chave] - 1) * pInimigo[tipo];
    }
    r *= testudo;
  }
  return r * (1 + sorteio.normal(c.ruidoGeral.desvio));
}

/** Soldados de um império (sem espiões), por tipo. */
function soldadosPorTipo(config: Config, e: EstadoImperio): Record<string, number> {
  return Object.fromEntries(tiposSoldado(config).map((t) => [t, e.tropas[t] ?? 0]));
}

/**
 * Valida o ataque, gasta os turnos e paga os custos. Serve de prévia: devolve o custo
 * e o estado do atacante antes da batalha, sem nada sobre a força do alvo.
 */
export function prepararAtaque(
  config: Config,
  atacante: EstadoImperio,
  ctx: Contexto,
  defensor: EstadoImperio,
  situacao: SituacaoAtaque,
  pedido: PedidoAtaque,
): AtaquePreparado | RecusaAtaque {
  const c = config.combate;
  if (!TIPOS_ATAQUE.includes(pedido.tipo)) return recusar("pedido_invalido", "tipo de ataque desconhecido");
  if (typeof pedido.tropas !== "object" || pedido.tropas === null) {
    return recusar("pedido_invalido", "informe as tropas enviadas");
  }
  const tipos = tiposSoldado(config);
  const enviadas: Record<string, number> = {};
  for (const [tipo, n] of Object.entries(pedido.tropas)) {
    if (!tipos.includes(tipo)) return recusar("pedido_invalido", `tropa que não ataca: ${tipo}`);
    if (!Number.isInteger(n) || n < 0) return recusar("pedido_invalido", "as quantidades devem ser inteiros ≥ 0");
    if (n > (atacante.tropas[tipo] ?? 0)) {
      return recusar("tropas_insuficientes", `há só ${atacante.tropas[tipo] ?? 0} de ${tipo}`);
    }
    if (n > 0) enviadas[tipo] = n;
  }
  const nEnviados = Object.values(enviadas).reduce((s, n) => s + n, 0);
  if (nEnviados < 1) return recusar("pedido_invalido", "envie ao menos uma tropa");
  if (
    pedido.formacao !== null && !formacoesDisponiveis(config, atacante.civilizacao, "ataque").includes(pedido.formacao)
  ) {
    return recusar("formacao_indisponivel", `formação indisponível para atacar: ${pedido.formacao}`);
  }
  if (pedido.formacao !== null && !requisitosAtendidos(config, pedido.formacao, enviadas)) {
    return recusar(
      "formacao_indisponivel",
      `a formação pede ao menos ${textoRequisitos(config, pedido.formacao)} entre as tropas enviadas`,
    );
  }

  if (situacao.atacanteEmTregua && !config.tregua.podeAtacarDurante && !config.tregua.atacarEncerra) {
    return recusar("em_tregua", "durante a trégua não se pode atacar");
  }
  if (situacao.atacanteProtegido && !c.atacarEncerraProtecao) {
    return recusar("protegido", "durante a proteção de início não se pode atacar");
  }
  if (situacao.defensorProtegido) return recusar("alvo_protegido", "o alvo ainda está sob a proteção de início");
  if (situacao.defensorEmTregua) return recusar("alvo_em_tregua", "o alvo está em trégua");
  const { min, max } = alcance(config, atacante.provincias);
  if (defensor.provincias < min || defensor.provincias > max) {
    return recusar(
      "fora_do_alcance",
      `só é possível atacar impérios com ${Math.ceil(min)} a ${Math.floor(max)} províncias`,
    );
  }
  if (c.limiteAtaquesSofridosPorDia > 0 && situacao.ataquesSofridosHoje >= c.limiteAtaquesSofridosPorDia) {
    const volta = situacao.horasAteAmanha === undefined
      ? ""
      : `; volta a ficar disponível em ${textoHoras(situacao.horasAteAmanha)}`;
    const n = situacao.ataquesSofridosHoje;
    return recusar("alvo_atacado_demais", `o alvo já sofreu ${n} ${n === 1 ? "ataque" : "ataques"} hoje${volta}`);
  }
  if (
    pedido.tipo === "invasao" && situacao.horasDesdeInvasaoAoAlvo !== null &&
    situacao.horasDesdeInvasaoAoAlvo < c.mesmoAlvoInvasaoHoras
  ) {
    return recusar("invasao_recente", `você invadiu este alvo há menos de ${c.mesmoAlvoInvasaoHoras} h`);
  }

  const turnos = Math.max(
    1,
    turnosAtaque(config, atacante.civilizacao) +
      extraAtaque(
        config,
        efeitoClima(config, ctx.clima).turnosAtaque +
          (situacao.marchaForcada ? config.estratagemas.marchaForcadaTurnos : 0),
      ),
  );
  if (atacante.turnos < turnos) {
    return recusar("turnos_insuficientes", textoFaltaContador(config, "o ataque", turnos, atacante.turnos));
  }
  // Como no simulador: a marcha gasta os turnos (que rendem produção) e depois paga os custos.
  const custo = zeroRecursos();
  custo.ouro = arredondar(
    config,
    (pedido.formacao ? config.formacoes[pedido.formacao].custoOuroPorSoldado : 0) * nEnviados,
  );
  custo.comida = arredondar(config, c.comidaMarchaPorSoldado * nEnviados);
  const e = gastarContador(config, atacante, ctx, turnos);
  if (e.recursos.ouro < custo.ouro) {
    return recusar("ouro_insuficiente", `falta ouro: a formação custa ${Math.ceil(custo.ouro)}`);
  }
  if (e.recursos.comida < custo.comida) {
    return recusar("comida_insuficiente", `falta comida para a marcha: ${Math.ceil(custo.comida)}`);
  }
  for (const rec of RECURSOS) e.recursos[rec] -= custo[rec];

  const producao = zeroRecursos();
  for (const rec of RECURSOS) producao[rec] = e.recursos[rec] - atacante.recursos[rec] + custo[rec];
  return {
    ok: true,
    atacante: e,
    enviadas,
    custo,
    producao,
    turnosGastos: turnos,
    // império de treino: só encerra a proteção se eles simulam jogadores (decisões 26 e 50)
    encerraProtecao: situacao.atacanteProtegido && (!situacao.defensorTreino || config.espionagem.valeContraTreino),
    // decisão 50: atacar em trégua encerra a trégua
    encerraTregua: situacao.atacanteEmTregua && !config.tregua.podeAtacarDurante,
  };
}

/**
 * Força do ataque como o atacante pode estimá-la antes da batalha, usando só o que ele sabe:
 * as tropas enviadas, a formação e a composição do último relatório de espionagem dele
 * (`composicaoConhecida`, frações por tipo). Sem relatório, a vantagem por tipo é neutra.
 * Sem sorteio. O terreno do alvo não é público, então o bônus de planície não conta; nas
 * formações que dependem de o defensor ter espionado, conta como se não tivesse (como na
 * estimativa do espião).
 */
export function forcaAtaqueEstimada(
  config: Config,
  preparado: AtaquePreparado,
  formacao: string | null,
  composicaoConhecida: Record<string, number> | null,
  atacanteEspionouAlvo: boolean,
  clima: string | null = null,
): number {
  const ladoA: LadoCombate = { estado: preparado.atacante, tropas: preparado.enviadas };
  // Um "alvo" só com o que o atacante sabe: a composição do relatório e nenhum terreno.
  const ladoD: LadoCombate = { estado: { ...preparado.atacante, terreno: "" }, tropas: composicaoConhecida ?? {} };
  const info: InformacaoCombate = { atacanteEspionouAlvo, defensorEspionouAtacante: false, clima };
  return forca(config, "ataque", ladoA, ladoD, formacao, info, SORTEIO_NEUTRO);
}

/**
 * Bônus de defesa da muralha no nível `nivel`: `bonusPorNivel` por nível até `bonusReduzido.aPartirDoNivel`
 * e `bonusReduzido.bonusPorNivel` por nível acima dele.
 */
export function bonusMuralha(config: Config, nivel: number): number {
  const { bonusPorNivel, bonusReduzido } = config.muralha;
  const cheios = Math.min(nivel, bonusReduzido.aPartirDoNivel);
  return cheios * bonusPorNivel + Math.max(0, nivel - cheios) * bonusReduzido.bonusPorNivel;
}

/**
 * Níveis de muralha que as tropas de cerco derrubam antes da batalha: cada unidade soma
 * ataque × multiplicador contra muralha × fator "cerco" da civilização; cada
 * `cercoPontosPorNivel` pontos derrubam 1 nível (sem passar da muralha que existe).
 */
export function niveisDerrubadosPeloCerco(
  config: Config,
  civilizacaoAtacante: string,
  tropas: Record<string, number>,
  muralha: number,
): number {
  let pontos = 0;
  for (const [t, q] of Object.entries(tropas)) {
    const tropa = config.tropas[t];
    if (tropa && q > 0) pontos += q * tropa.ataque * tropa.ataqueContraMuralhaMult;
  }
  pontos *= fatorCiv(config, civilizacaoAtacante, "cerco");
  return Math.min(muralha, Math.floor(pontos / config.muralha.cercoPontosPorNivel));
}

/** Sorteia a batalha e aplica o resultado. `preparado` vem de `prepararAtaque`. */
export function resolverBatalha(
  config: Config,
  preparado: AtaquePreparado,
  ctx: Contexto,
  defensorAntes: EstadoImperio,
  situacao: SituacaoAtaque,
  pedido: PedidoAtaque,
  sorteio: Sorteio,
): BatalhaResolvida {
  const c = config.combate;
  const atacante = clonar(preparado.atacante);
  const defensor = clonar(defensorAntes);
  const defendem = tropasQueDefendem(config, defensor, situacao.tropasDefesa);
  // a formação só vale se as tropas que defendem atendem aos requisitos dela
  const formacaoDefesa = situacao.formacaoDefesa !== null &&
      formacoesDisponiveis(config, defensor.civilizacao, "defesa").includes(situacao.formacaoDefesa) &&
      requisitosAtendidos(config, situacao.formacaoDefesa, defendem)
    ? situacao.formacaoDefesa
    : null;
  const fDef = formacaoDefesa ? config.formacoes[formacaoDefesa] : undefined;

  const perdasAtacante: Record<string, number> = {};
  const lutam = { ...preparado.enviadas };
  // Fogo grego: parte do cerco atacante é destruída antes da batalha.
  const fogo = fDef?.efeitos["destroi_cerco_inimigo"];
  if (fogo !== undefined && (lutam[TIPO_CERCO] ?? 0) > 0) {
    const k = Math.round(lutam[TIPO_CERCO] * fogo);
    lutam[TIPO_CERCO] -= k;
    perdasAtacante[TIPO_CERCO] = k;
  }

  // Cerco: derruba níveis da muralha antes da batalha (o que sobrou depois do fogo grego).
  const muralhaAntes = defensor.muralha;
  const derrubadaCerco = niveisDerrubadosPeloCerco(config, atacante.civilizacao, lutam, defensor.muralha);
  defensor.muralha -= derrubadaCerco;

  const ladoA: LadoCombate = { estado: atacante, tropas: lutam };
  // a muralha temporária (fortificar) só conta na força; o estado gravado fica com a muralha de verdade
  const temporaria = situacao.muralhaTemporariaDefensor ?? 0;
  const ladoD: LadoCombate = {
    estado: temporaria > 0 ? { ...defensor, muralha: defensor.muralha + temporaria } : defensor,
    tropas: defendem,
  };
  const info: InformacaoCombate = {
    atacanteEspionouAlvo: situacao.atacanteEspionouAlvo,
    defensorEspionouAtacante: situacao.defensorEspionouAtacante,
    clima: ctx.clima,
  };
  const forcaAtaque = forca(config, "ataque", ladoA, ladoD, pedido.formacao, info, sorteio);
  const forcaDefesa = forca(config, "defesa", ladoA, ladoD, formacaoDefesa, info, sorteio);
  const razao = forcaAtaque / Math.max(forcaDefesa, FORCA_MINIMA);

  // Perdas (frações do simulador; tropas inteiras, arredondadas por tipo).
  const fA = pedido.formacao ? config.formacoes[pedido.formacao].efeitos["perdas_no_ataque"] ?? 1 : 1;
  const la = Math.min(c.perdas.atacante.max, c.perdas.atacante.coef / Math.sqrt(razao)) * fA;
  const ld = Math.min(c.perdas.defensor.max, c.perdas.defensor.coef * Math.sqrt(razao));
  for (const [t, q] of Object.entries(lutam)) {
    perdasAtacante[t] = (perdasAtacante[t] ?? 0) + Math.round(q * la);
  }
  const perdasDefensor: Record<string, number> = {};
  for (const [t, q] of Object.entries(ladoD.tropas)) if (q > 0) perdasDefensor[t] = Math.round(q * ld);
  for (const [t, k] of Object.entries(perdasAtacante)) atacante.tropas[t] -= k;
  for (const [t, k] of Object.entries(perdasDefensor)) defensor.tropas[t] -= k;

  const venceu = razao > 1;
  let fator =
    situacao.horasDesdeAtaqueAoDefensor !== null && situacao.horasDesdeAtaqueAoDefensor < c.ganhosPelaMetadeHoras
      ? 0.5
      : 1;
  if (defensorAntes.bonusTardio) fator *= c.ganhosContraBonusTardio;

  const ganhos: RelatorioBatalha["ganhos"] = {
    fator,
    provincias: 0,
    construcoesRecebidas: {},
    construcoesDestruidas: {},
    ouro: 0,
    comida: 0,
    pedra: 0,
    ferro: 0,
  };
  const faixa = config.combateNovo?.invasaoFaixa ?? null;
  if (venceu && pedido.tipo === "invasao" && faixa) {
    invadirPelaFaixa(faixa, c.invasao.provinciasMinimasDefensor, razao, fator, atacante, defensor, ganhos);
  } else if (venceu && pedido.tipo === "invasao") {
    const P = defensor.provincias;
    let k = Math.floor(P * Math.min(c.invasao.max, c.invasao.porR * razao) * fator);
    k = Math.min(k, Math.max(0, P - c.invasao.provinciasMinimasDefensor));
    if (k > 0) {
      const perdidas = construcoesPerdidas(defensor.construcoes, k / P, P - k);
      for (const [tipo, n] of Object.entries(perdidas)) {
        const recebidas = Math.floor(n * (1 - c.invasao.construcoesDestruidas));
        defensor.construcoes[tipo] -= n;
        atacante.construcoes[tipo] = (atacante.construcoes[tipo] ?? 0) + recebidas;
        if (recebidas > 0) ganhos.construcoesRecebidas[tipo] = recebidas;
        if (n - recebidas > 0) ganhos.construcoesDestruidas[tipo] = n - recebidas;
      }
      defensor.provincias -= k;
      atacante.provincias += k;
      atacante.provinciasMax = Math.max(atacante.provinciasMax, atacante.provincias);
      ganhos.provincias = k;
    }
  } else if (venceu) {
    const fr = Math.min(c.saque.max, c.saque.porR * razao) * fator;
    for (const rec of c.saque.recursos) {
      const levado = arredondar(config, Math.max(0, defensor.recursos[rec]) * fr);
      ganhos[rec] = levado;
      defensor.recursos[rec] -= levado;
      atacante.recursos[rec] += levado;
    }
  }

  const moralAntes = { atacante: atacante.moral, defensor: defensor.moral };
  const ajustarMoral = (m: number, d: number) => Math.min(config.moral.maximo, Math.max(config.moral.minimo, m + d));
  atacante.moral = ajustarMoral(atacante.moral, venceu ? c.moralVitoria : c.moralDerrota);
  defensor.moral = ajustarMoral(defensor.moral, venceu ? c.moralDerrota : c.moralVitoria);

  // Defensor derrotado: a muralha perde níveis.
  const perdidaDerrota = venceu ? Math.min(defensor.muralha, config.muralha.derrotaPerdeNiveis) : 0;
  defensor.muralha -= perdidaDerrota;

  const prestigio = { atacante: 0, defensor: 0 };
  if (venceu) {
    prestigio.atacante = config.prestigio.vitoriaPorR * Math.min(razao, config.prestigio.vitoriaRMaximo) *
      (situacao.contraInimigo ? 1 + config.aliancas.prestigioExtraContraInimigo : 1);
  } else prestigio.defensor = config.prestigio.defesaBemSucedida;
  atacante.prestigio += prestigio.atacante;
  defensor.prestigio += prestigio.defensor;

  // Defesa vencida (decisão 41): parte das tropas enviadas vira soldado do defensor e parte do ouro passa a ele.
  const prisioneiros: Record<string, number> = {};
  let ouroPremioDefesa = 0;
  const premio = config.combateNovo?.premioDefesa;
  if (!venceu && premio) {
    for (const [t, q] of Object.entries(preparado.enviadas)) {
      const vivos = Math.max(0, q - (perdasAtacante[t] ?? 0));
      const n = Math.min(Math.floor(q * premio.tropasEnviadas), Math.floor(vivos * premio.maxSobreviventes));
      if (n <= 0) continue;
      prisioneiros[t] = n;
      atacante.tropas[t] -= n;
      defensor.tropas[t] = (defensor.tropas[t] ?? 0) + n;
    }
    ouroPremioDefesa = arredondar(config, Math.max(0, atacante.recursos.ouro) * premio.ouro);
    atacante.recursos.ouro -= ouroPremioDefesa;
    defensor.recursos.ouro += ouroPremioDefesa;
  }
  // economia pelo relógio: o soldado conta na população; morto ou preso, a população diminui junto
  if (config.economiaRelogio) {
    const soma = (r: Record<string, number>) => Object.values(r).reduce((s, n) => s + n, 0);
    const presos = soma(prisioneiros);
    atacante.populacao = Math.max(0, atacante.populacao - soma(perdasAtacante) - presos);
    defensor.populacao = Math.max(0, defensor.populacao - soma(perdasDefensor) + presos);
  }

  const elo = novoElo(config, situacao.elo.atacante, situacao.elo.defensor, venceu);
  atacante.diaAcaoMilitar = ctx.diaDoRound;
  defensor.diaAcaoMilitar = ctx.diaDoRound;

  return {
    atacante,
    defensor,
    elo,
    relatorio: {
      tipo: pedido.tipo,
      formacaoAtaque: pedido.formacao,
      formacaoDefesa,
      forcaAtaque,
      forcaDefesa,
      razao,
      atacanteVenceu: venceu,
      enviadas: preparado.enviadas,
      perdas: { atacante: perdasAtacante, defensor: perdasDefensor },
      ganhos,
      moral: { atacante: atacante.moral - moralAntes.atacante, defensor: defensor.moral - moralAntes.defensor },
      muralha: { antes: muralhaAntes, derrubadaCerco, perdidaDerrota, depois: defensor.muralha },
      prestigio,
      contraInimigo: situacao.contraInimigo ?? false,
      elo: {
        atacante: elo.atacante.elo - situacao.elo.atacante.elo,
        defensor: elo.defensor.elo - situacao.elo.defensor.elo,
      },
      ...(premio ? { prisioneiros, ouroPremioDefesa } : {}),
    },
  };
}

/**
 * Construções perdidas pelo defensor na invasão: a fração `frac` de cada tipo,
 * arredondada; se ainda sobrarem mais construções que províncias, tira mais das
 * construções mais numerosas.
 */
/**
 * Invasão pela faixa atingida (decisão 50): a vitória atinge `porR × R` das províncias do defensor (até `max`). Na
 * faixa, uma parte é destruída (a construção some e a província fica vazia; a província que já era vazia é arrasada e o
 * defensor a perde), uma parte vai ao atacante com a construção, e o resto fica com o defensor, intacto. A parte
 * destruída cresce com a fração de províncias vazias do defensor; a do atacante, com R. Construídas e vazias entram
 * na proporção em que o defensor as tem.
 */
function invadirPelaFaixa(
  f: ConfigInvasaoFaixa,
  provinciasMinimas: number,
  razao: number,
  fator: number,
  atacante: EstadoImperio,
  defensor: EstadoImperio,
  ganhos: RelatorioBatalha["ganhos"],
): void {
  const P = defensor.provincias;
  if (P <= 0) return;
  const k = Math.min(Math.floor(P * Math.min(f.max, f.porR * razao) * fator), Math.max(0, P - provinciasMinimas));
  if (k <= 0) return;
  const construidas = Math.min(P, Object.values(defensor.construcoes).reduce((s, n) => s + n, 0));
  const fracVazias = (P - construidas) / P;
  const destruidas = Math.round(k * (f.destruidas + f.destruidasExtraVazias * fracVazias));
  const paraAtacante = Math.min(
    k - destruidas,
    Math.round(k * Math.min(f.atacanteMax, f.atacanteBase + f.atacantePorR * Math.max(0, razao - 1))),
  );

  // o que vai ao atacante: províncias com as construções que estiverem nelas
  const levadas = Math.min(construidas, Math.round(paraAtacante * (1 - fracVazias)));
  for (const [tipo, n] of Object.entries(tirarConstrucoes(defensor.construcoes, levadas))) {
    atacante.construcoes[tipo] = (atacante.construcoes[tipo] ?? 0) + n;
    ganhos.construcoesRecebidas[tipo] = n;
  }
  defensor.provincias -= paraAtacante;
  atacante.provincias += paraAtacante;
  atacante.provinciasMax = Math.max(atacante.provinciasMax, atacante.provincias);
  ganhos.provincias = paraAtacante;

  // o que é destruído: as construções somem; as províncias vazias são arrasadas
  const restantes = Object.values(defensor.construcoes).reduce((s, n) => s + n, 0);
  const semConstrucao = Math.min(restantes, Math.round(destruidas * (1 - fracVazias)));
  for (const [tipo, n] of Object.entries(tirarConstrucoes(defensor.construcoes, semConstrucao))) {
    ganhos.construcoesDestruidas[tipo] = n;
  }
  const arrasadas = Math.min(destruidas - semConstrucao, Math.max(0, defensor.provincias - restantes + semConstrucao));
  defensor.provincias -= arrasadas;
  ganhos.provinciasArrasadas = arrasadas;
  ganhos.provinciasPreservadas = k - paraAtacante - destruidas;
}

/** Tira `q` construções do defensor, na proporção de cada tipo (maiores restos primeiro); devolve o que tirou. */
function tirarConstrucoes(construcoes: Record<string, number>, q: number): Record<string, number> {
  const total = Object.values(construcoes).reduce((s, n) => s + n, 0);
  const tiradas: Record<string, number> = {};
  if (q <= 0 || total <= 0) return tiradas;
  const alvo = Math.min(q, total);
  const partes = Object.entries(construcoes).map(([t, n]) => ({ t, n, exato: (n * alvo) / total }));
  let soma = 0;
  for (const p of partes) {
    tiradas[p.t] = Math.floor(p.exato);
    soma += tiradas[p.t];
  }
  for (const p of [...partes].sort((a, b) => (b.exato % 1) - (a.exato % 1))) {
    if (soma >= alvo) break;
    if (tiradas[p.t] < p.n) {
      tiradas[p.t] += 1;
      soma += 1;
    }
  }
  for (const [t, n] of Object.entries(tiradas)) {
    construcoes[t] -= n;
    if (n === 0) delete tiradas[t];
  }
  return tiradas;
}

function construcoesPerdidas(
  construcoes: Record<string, number>,
  frac: number,
  provinciasRestantes: number,
): Record<string, number> {
  const perdidas: Record<string, number> = {};
  let restantes = 0;
  for (const [tipo, n] of Object.entries(construcoes)) {
    perdidas[tipo] = Math.min(n, Math.round(n * frac));
    restantes += n - perdidas[tipo];
  }
  while (restantes > provinciasRestantes) {
    const [tipo] = Object.entries(construcoes)
      .map(([t, n]) => [t, n - perdidas[t]] as const)
      .reduce((a, b) => (b[1] > a[1] ? b : a));
    perdidas[tipo] += 1;
    restantes -= 1;
  }
  for (const tipo of Object.keys(perdidas)) if (perdidas[tipo] === 0) delete perdidas[tipo];
  return perdidas;
}

/** ELO depois da batalha (K maior nas primeiras batalhas de cada um). */
function novoElo(config: Config, a: Elo, d: Elo, atacanteVenceu: boolean): { atacante: Elo; defensor: Elo } {
  const k = (x: Elo) => x.batalhas < config.elo.batalhasAteKMenor ? config.elo.kInicial : config.elo.kDepois;
  const esperado = 1 / (1 + 10 ** ((d.elo - a.elo) / 400));
  const s = atacanteVenceu ? 1 : 0;
  return {
    atacante: { elo: a.elo + k(a) * (s - esperado), batalhas: a.batalhas + 1 },
    defensor: { elo: d.elo + k(d) * ((1 - s) - (1 - esperado)), batalhas: d.batalhas + 1 },
  };
}

/**
 * Minutos até as tropas enviadas voltarem: o exército anda no passo do tipo mais lento que foi junto
 * (`combate.retorno.minutos`); a marcha forçada corta `marcha_forcada_reducao`; contra império de treino, vezes
 * `fator_treino` (decisões do dono).
 */
export function minutosDeRetorno(
  config: Config,
  enviadas: Record<string, number>,
  opcoes: { marchaForcada: boolean; alvoTreino: boolean },
): number {
  const r = config.combate.retorno;
  let minutos = 0;
  for (const [tipo, n] of Object.entries(enviadas)) {
    if (n > 0) minutos = Math.max(minutos, r.minutos[tipo] ?? 0);
  }
  if (opcoes.marchaForcada) minutos *= 1 - r.marchaForcadaReducao;
  if (opcoes.alvoTreino) minutos *= r.fatorTreino;
  return minutos;
}

/** Tropas e saque que voltam em marcha depois de um ataque. */
export interface MarchaDeVolta {
  tropas: Record<string, number>;
  saque: Recursos;
  minutos: number;
}

/**
 * Depois da batalha: os sobreviventes do que foi enviado e o saque saem do império e voltam em marcha.
 * Devolve o atacante só com o que ficou em casa e a marcha. As províncias tomadas na invasão ficam na hora.
 */
export function separarMarcha(
  config: Config,
  batalha: BatalhaResolvida,
  opcoes: { marchaForcada: boolean; alvoTreino: boolean },
): { atacante: EstadoImperio; marcha: MarchaDeVolta } {
  const atacante = clonar(batalha.atacante);
  atacante.tropas = { ...atacante.tropas };
  const tropas: Record<string, number> = {};
  for (const [tipo, n] of Object.entries(batalha.relatorio.enviadas)) {
    const presos = batalha.relatorio.prisioneiros?.[tipo] ?? 0;
    const vivos = Math.max(0, n - (batalha.relatorio.perdas.atacante[tipo] ?? 0) - presos);
    if (vivos <= 0) continue;
    tropas[tipo] = vivos;
    atacante.tropas[tipo] = (atacante.tropas[tipo] ?? 0) - vivos;
    if (atacante.tropas[tipo] < 0) throw new Error(`marcha maior que as tropas de ${tipo}`);
  }
  const saque = zeroRecursos();
  for (const rec of RECURSOS) {
    saque[rec] = batalha.relatorio.ganhos[rec];
    atacante.recursos[rec] -= saque[rec];
  }
  return {
    atacante,
    marcha: { tropas, saque, minutos: minutosDeRetorno(config, batalha.relatorio.enviadas, opcoes) },
  };
}

/** Composição salva pelo jogador (decisão 31): para atacar ou para defender, com tropas por tipo e formação. */
export interface Predefinicao {
  nome: string;
  papel: "ataque" | "defesa";
  tropas: Record<string, number>;
  formacao: string | null;
}

/**
 * A formação própria da civilização, se ela tiver uma que sirva para o papel (as `so_defesa` não atacam). Ela vem
 * pronta, com todas as tropas em casa, e não ocupa uma das posições de `combate.predefinicoes`.
 */
export function formacaoDaCivilizacao(config: Config, civilizacao: string, papel: "ataque" | "defesa"): string | null {
  const propria = Object.entries(config.formacoes).find(([, f]) => f.civilizacao === civilizacao);
  if (!propria) return null;
  // as `so_defesa` não atacam; para defender, só as que têm efeito na defesa (os carros do Egito só atacam)
  const [nome, f] = propria;
  const serve = papel === "ataque" ? !f.soDefesa : f.soDefesa || "defesa" in f.efeitos;
  return serve ? nome : null;
}

/**
 * A formação que vale para estas tropas sem o jogador escolher (decisão 34, com `formacoes_gerais: false`): a da
 * civilização no papel, se as tropas que lutam têm a parte pedida; senão nenhuma.
 */
export function formacaoAutomatica(
  config: Config,
  civilizacao: string,
  papel: "ataque" | "defesa",
  tropas: Record<string, number>,
): string | null {
  const f = formacaoDaCivilizacao(config, civilizacao, papel);
  return f !== null && requisitosAtendidos(config, f, tropas) ? f : null;
}

/**
 * As tropas da montagem da civilização (decisão 34): o jeito de cada civilização se proteger (ou atacar) no começo.
 * Vão todas as tropas dos tipos que a formação pede e, dos outros tipos, só o que cabe sem a parte pedida cair abaixo
 * do mínimo (repartido na proporção de cada tipo, para baixo). Sem formação no papel ou sem requisitos, vão todas.
 */
export function tropasDaCivilizacao(
  config: Config,
  civilizacao: string,
  papel: "ataque" | "defesa",
  emCasa: Record<string, number>,
): Record<string, number> {
  const todas: Record<string, number> = {};
  for (const t of tiposSoldado(config)) if ((emCasa[t] ?? 0) > 0) todas[t] = emCasa[t];
  const f = formacaoDaCivilizacao(config, civilizacao, papel);
  const req = f === null ? {} : config.formacoes[f].requisitos;
  if (Object.keys(req).length === 0) return todas;
  const pedidas = Object.keys(req).reduce((s, t) => s + (todas[t] ?? 0), 0);
  const outros = Object.entries(todas).filter(([t]) => !(t in req));
  const totalOutros = outros.reduce((s, [, q]) => s + q, 0);
  // cada tipo pedido t precisa de q_t ≥ min_t × (pedidas + x): os outros podem somar até x
  let x = totalOutros;
  for (const [t, min] of Object.entries(req)) if (min > 0) x = Math.min(x, (todas[t] ?? 0) / min - pedidas);
  if (pedidas === 0 || x < 0) return todas; // nem só com os tipos pedidos a formação vale: vão todas (ela não vai valer)
  const r: Record<string, number> = {};
  for (const t of Object.keys(req)) if ((todas[t] ?? 0) > 0) r[t] = todas[t];
  for (const [t, q] of outros) {
    const parte = totalOutros === 0 ? 0 : Math.floor(q * x / totalOutros + 1e-9);
    if (parte > 0) r[t] = parte;
  }
  return r;
}

/**
 * Quantas composições o jogador pode montar no papel: as do config e, sem formações gerais, mais uma (decisão 48:
 * a formação da civilização não tem cartão próprio, entra sozinha no "com todas" e nas montagens que atendem).
 * `civilizacao` fica para quando o número depender dela.
 */
export function espacosPredefinicao(config: Config, _civilizacao: string, papel: "ataque" | "defesa"): number {
  const base = config.combate.predefinicoes[papel];
  return config.combate.formacoesGerais ? base : base + 1;
}

/**
 * Confere uma predefinição antes de salvar: posição dentro do limite do config para o papel; tropas de soldado (não
 * espiões) em números inteiros, ao menos uma; formação disponível para o papel e com os requisitos atendidos pela
 * composição. Não confere se o império tem as tropas agora.
 */
export function validarPredefinicao(
  config: Config,
  civilizacao: string,
  posicao: number,
  p: Predefinicao,
): string | null {
  if (p.papel !== "ataque" && p.papel !== "defesa") return 'papel deve ser "ataque" ou "defesa"';
  const limite = espacosPredefinicao(config, civilizacao, p.papel);
  if (!Number.isInteger(posicao) || posicao < 0 || posicao >= limite) {
    return `posição inválida: são ${limite} de ${p.papel}`;
  }
  const soldado = new Set(tiposSoldado(config));
  let total = 0;
  for (const [tipo, q] of Object.entries(p.tropas)) {
    if (!soldado.has(tipo)) return `tropa que não luta: ${tipo}`;
    if (!Number.isInteger(q) || q < 0) return "a quantidade de cada tropa deve ser um inteiro não negativo";
    total += q;
  }
  if (total < 1) return "escolha ao menos uma tropa";
  if (p.formacao !== null) {
    if (!formacoesDisponiveis(config, civilizacao, p.papel).includes(p.formacao)) {
      return `formação indisponível para ${p.papel === "ataque" ? "atacar" : "defender"}: ${p.formacao}`;
    }
    if (!requisitosAtendidos(config, p.formacao, p.tropas)) {
      return `a formação pede ao menos ${textoRequisitos(config, p.formacao)}`;
    }
  }
  return null;
}
