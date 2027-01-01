/**
 * Leitura e validação do game_config.json.
 *
 * O resto do pacote só enxerga o tipo `Config` devolvido por `carregarConfig`:
 * se faltar um campo ou ele tiver o tipo errado, o erro aparece aqui, com o
 * caminho do campo, e não no meio de um cálculo.
 */

export const RECURSOS = ["ouro", "comida", "pedra", "ferro"] as const;
export type Recurso = typeof RECURSOS[number];
export type Recursos = Record<Recurso, number>;

/** Nome do bônus/penalidade de civilização que multiplica a produção de cada construção. */
export const BONUS_CIV_POR_CONSTRUCAO: Readonly<Record<string, string>> = {
  mercado: "ouro_mercados",
  fazenda: "fazendas",
  mina: "minas",
};

export interface ConfigConstrucao {
  /** Produção por turno de cada unidade, antes da eficiência. */
  producao: Partial<Recursos>;
  /** Multiplicador da produção por terreno (ex.: minas em colina). */
  bonusTerreno: Record<string, number>;
  /** Capacidade de população que cada unidade acrescenta. */
  capacidadePopulacao: number;
  /**
   * Desconto no ouro das tropas (quartel): `maximo × n / (n + metadeEm)` com n unidades, ou seja,
   * cada unidade nova vale menos que a anterior e metade do máximo chega com `metadeEm` unidades.
   */
  descontoTropas: { maximo: number; metadeEm: number } | null;
}

/** Tipo de tropa que não conta como soldado (fora do limite do exército e do exercício). */
export const TIPO_ESPIAO = "espioes";

export interface ConfigTropa {
  /** Custo de treinar uma unidade, antes do fator da civilização e do quartel. */
  custo: Partial<Recursos>;
  manutOuro: number;
  manutComida: number;
  ataque: number;
  defesa: number;
  /** Multiplicador do ataque contra a muralha (cerco); 0 para quem não derruba muralha. */
  ataqueContraMuralhaMult: number;
  /** Tipos de tropa contra os quais esta tropa leva vantagem ou desvantagem ("todas" vale para qualquer tipo). */
  forteContra: string[];
  fracaContra: string[];
}

/** Uma formação: genérica (civilizacao null) ou própria de uma civilização. */
export interface ConfigFormacao {
  civilizacao: string | null;
  /** Só pode ser usada na defesa. */
  soDefesa: boolean;
  /** Ouro por soldado enviado, pago ao atacar com ela. */
  custoOuroPorSoldado: number;
  /** Efeitos numéricos como estão no config (ver combate.ts para o significado de cada chave). */
  efeitos: Record<string, number>;
  /** Efeitos não numéricos (ex.: emboscada: o que o espião vê). */
  textos: Record<string, string>;
  /** Fração mínima de cada tipo de tropa (entre as que lutam) para a formação valer. */
  requisitos: Record<string, number>;
}

/** Chaves de efeito de formação que o combate sabe aplicar. Outra chave no config é erro. */
export const EFEITOS_FORMACAO: ReadonlySet<string> = new Set([
  "ataque",
  "defesa",
  "infantaria",
  "cavalaria",
  "arqueiros",
  "infantaria_lanceiros",
  "se_inimigo_cavalaria_acima",
  "senao",
  "arqueiros_em_planicie",
  "cavalaria_se_defensor_nao_espionou_24h",
  "contra_arqueiros",
  "contra_cavalaria",
  "se_infantaria_lanceiros_ao_menos",
  "perdas_no_ataque",
  "destroi_cerco_inimigo",
  "revelada_se_chance_espionagem_acima",
]);

export interface ConfigCombate {
  vantagem: { forte: number; fraca: number };
  /** Fator da moral: base + fator * moral / 100. */
  moral: { base: number; fator: number };
  /** Força do atacante sem espionagem do alvo nas últimas 24 h. */
  infoSemEspionagem: number;
  terrenoDefesa: Record<string, number>;
  cavalariaAtacandoEmPlanicie: number;
  /** Força das tropas de quem está sem comida. */
  fomeForca: number;
  ruidoPorTipo: { desvio: number; corte: number };
  ruidoGeral: { desvio: number };
  perdas: { atacante: { coef: number; max: number }; defensor: { coef: number; max: number } };
  moralVitoria: number;
  moralDerrota: number;
  invasao: { porR: number; max: number; construcoesDestruidas: number; provinciasMinimasDefensor: number };
  /** O saque leva a mesma fração de cada um destes recursos do defensor. */
  saque: { porR: number; max: number; recursos: (keyof Recursos)[] };
  comidaMarchaPorSoldado: number;
  alcance: { min: number; max: number };
  mesmoAlvoInvasaoHoras: number;
  ganhosPelaMetadeHoras: number;
  limiteAtaquesSofridosPorDia: number;
  /** Fator dos ganhos contra quem ainda tem o bônus de entrada tardia. */
  ganhosContraBonusTardio:
    number; /** Atacar encerra a própria proteção de início (o app avisa antes); se false, quem está protegido não ataca. */
  atacarEncerraProtecao: boolean;
  /** Volta das tropas depois do ataque: minutos por tipo (vale o mais lento enviado), menos com a marcha forçada,
   * e um fator contra impérios de treino. */
  retorno: { minutos: Record<string, number>; marchaForcadaReducao: number; fatorTreino: number };
  /** Quantas composições próprias (tropas e formação) o jogador pode salvar para atacar e para defender. */
  predefinicoes: { ataque: number; defesa: number };
  /** Se false, só a formação da civilização existe, e ela vale sozinha quando as tropas atendem (decisão 34). */
  formacoesGerais: boolean;
}

export interface ConfigCivilizacao {
  /** Nome para exibir (ex.: "China Han"). */
  nome: string;
  /** Bônus e penalidades como estão no config, para exibir ao jogador. */
  bonus: Record<string, unknown>;
  penalidade: Record<string, unknown>;
  /**
   * Valores numéricos de bônus e penalidade, por chave. A maioria é multiplicador
   * (ex.: custo_construcoes 0.90); alguns são valores absolutos (ex.: moral +15).
   */
  valores: Record<string, number>;
  /** Penalidade de produção logo após a entrada no round (China Han). */
  producaoInicial: { fator: number; horas: number } | null;
}

export type CargoAlianca = "lider" | "conselheiro" | "membro";
export const CARGOS_ALIANCA: readonly CargoAlianca[] = ["lider", "conselheiro", "membro"];
export const PERMISSOES_ALIANCA = [
  "convidar",
  "responder_pedido",
  "expulsar",
  "mudar_cargo",
  "inimigos",
  "descricao",
  "passar_lideranca",
  "dissolver",
  "mural",
] as const;
export type PermissaoAlianca = typeof PERMISSOES_ALIANCA[number];

export interface ConfigAliancas {
  membrosMax: number;
  /** Se false, aliados não se atacam, não se espionam nem se sabotam. */
  ataqueEntreMembros: boolean;
  conselheirosMax: number;
  inimigosMax: number;
  prestigioExtraContraInimigo: number;
  esperaHorasAoSair: number;
  conviteValidadeHoras: number;
  nomeLetras: { min: number; max: number };
  siglaLetras: { min: number; max: number };
  textoMax: number;
  muralMostradas: number;
  permissoes: Record<PermissaoAlianca, CargoAlianca[]>;
}

export interface Config {
  versao: string;
  turnos: { porHora: number; maximoAcumulado: number; iniciais: number };
  moral: { minimo: number; maximo: number };
  populacao: {
    capacidadeCapital: number;
    capacidadePorProvincia: number;
    crescimentoPorTurno: number;
    crescimentoFixoPorTurno: number;
    consumoComidaPorHabitante: number;
    impostoFator: number;
    taxaPadrao: number;
    /** Imposto ajustável pelo jogador entre `taxaMinima` e `taxaMaxima`, em passos de `taxaPasso`. */
    taxaAjustavel: boolean;
    taxaMinima: number;
    taxaMaxima: number;
    taxaPasso: number;
    /**
     * Com d = taxa − padrão (em fração: 0,25 = 25 pontos), a cada turno gasto: moral −d × `moralPorTurnoPorPonto`;
     * crescimento da população × (1 − d × `crescimentoPorPonto`).
     */
    efeitoTaxa: { moralPorTurnoPorPonto: number; crescimentoPorPonto: number; fugaPopulacaoPorPonto: number };
    fome: { encolhePorTurno: number; moralPorTurno: number };
  };
  eficiencia: { divisor: number };
  construcoes: {
    /**
     * Custo de uma construção; o ouro e a pedra crescem com as construções que o império já tem:
     * × (1 + n × `crescimento.ouroPorConstrucao`) e × (1 + n × `crescimento.pedraPorConstrucao`).
     */
    custo: {
      ouro: number;
      pedra: number;
      turnos: number;
      crescimento: { ouroPorConstrucao: number; pedraPorConstrucao: number };
    };
    tipos: Record<string, ConfigConstrucao>;
    provinciaLivre: Partial<Recursos>;
  };
  explorar: { turnos: number; base: number; a: number; b: number; usaMaiorTamanho: boolean };
  acoesTurnos: Record<string, number>;
  tropas: Record<string, ConfigTropa>;
  treino: {
    /** Soldados (sem espiões) podem ser no máximo esta fração da população. */
    limiteExercitoFracaoPopulacao: number;
    /** Cada lote de turnos de treino forma no máximo esta fração da população. */
    maxFracaoPopulacaoPorTurno: number;
    /** Turno gasto que deixa o ouro negativo: o ouro volta a zero e cada tipo de tropa perde esta fração. */
    desercaoSemOuroFracaoPorTurno: number;
  };
  muralha: {
    custoPedraPorNivel: number;
    nivelMaximo: number;
    bonusPorNivel: number;
    /** A partir deste nível (exclusive), cada nível vale `bonusReduzido.bonusPorNivel`. */
    bonusReduzido: { aPartirDoNivel: number; bonusPorNivel: number };
    /** Pedra por turno gasto: nível × províncias × este valor. */
    manutencaoPedraPorNivelPorProvincia: number;
    /** Níveis perdidos a cada turno gasto em que a pedra não cobre a manutenção. */
    semPedraPerdeNiveisPorTurno: number;
    /** Níveis perdidos pelo defensor derrotado. */
    derrotaPerdeNiveis: number;
    /** Pontos de cerco (ataque × multiplicador contra muralha) que derrubam 1 nível antes da batalha. */
    cercoPontosPorNivel: number;
  };
  exercicio: { ouroPorSoldado: number; moral: number; porDia: number };
  /** Aplicado a cada virada de dia do round (24 h desde o início). */
  desgaste: {
    /** Fração do prestígio perdida por dia (negativa: -0.03 = cai 3%). */
    prestigioPorDia: number;
    /** A muralha perde 1 nível a cada `muralhaACadaDias` dias. */
    muralhaACadaDias: number;
    moralPorDiaSemAcaoMilitar: number;
  };
  prestigio: {
    explorar: number;
    construir: number;
    vitoriaPorR: number;
    vitoriaRMaximo: number;
    defesaBemSucedida: number;
    espionagemBemSucedida: number;
  };
  espionagem: {
    pesoDefensor: number;
    chanceMin: number;
    chanceMax: number;
    /** Margem de erro do relatório: `apertado` com chance até 50%, caindo até `folgado` na chance máxima. */
    margem: { apertado: number; folgado: number };
    falhaPerdeEspioes: number;
    validadeHoras: number;
    /** Sabotagem: chance como a da espionagem com outro peso do defensor; corta a produção do alvo. */
    sabotagem: { pesoDefensor: number; corteProducao: number; duracaoHoras: number };
    /** Espionar ou sabotar encerra a proteção de início e a trégua de quem age (nunca contra treino). */
    encerraProtecaoETregua: boolean;
    /** Decisão 50: os impérios de treino simulam jogadores (espionar, sabotar ou atacar um deles também encerra). */
    valeContraTreino: boolean;
    /** Espionar e sabotar só alvos no alcance do ataque. */
    soNoAlcance: boolean;
  };
  /** Alianças (decisão 35): limites, prestígio extra contra inimigos e o que cada cargo pode fazer. */
  aliancas: ConfigAliancas;
  /** Estratagemas: comprados com prestígio, usados sem gastar turnos, um de cada tipo ativo por vez. */
  estratagemas: {
    custoPrestigio: number;
    /** Quantos estratagemas, de qualquer tipo, cada império usa nas últimas 24 horas (decisão 48). */
    usosPor24h: number;
    /** Turnos a somar no próximo ataque (negativo: -1 = um a menos). */
    marchaForcadaTurnos: number;
    fortificar: { muralhaTemporaria: number; duracaoHoras: number };
    /** Fração somada à manutenção de comida das tropas (negativa: -0,3 = 30% a menos). */
    celeirosCheios: { manutencaoComida: number; duracaoHoras: number };
  };
  tregua: {
    duracaoHoras: number;
    custoOuroBase: number;
    custoOuroPorProvincia: number;
    custoComidaPorSoldado: number;
    usosPorDia: number;
    /** Horas depois do fim de uma trégua até poder começar outra. */
    recargaHoras: number;
    podeAtacarDurante: boolean;
    /** Decisão 50: quem está em trégua pode atacar, e a trégua acaba na hora. */
    atacarEncerra: boolean;
  };
  combate: ConfigCombate;
  /** Formações por nome (as das civilizações incluídas). */
  formacoes: Record<string, ConfigFormacao>;
  elo: { inicial: number; kInicial: number; batalhasAteKMenor: number; kDepois: number };
  riquezaPesos: Recursos;
  /** Pesos do Domínio: províncias, riqueza bruta, força do exército e prestígio. */
  dominio: { provincias: number; riquezaBruta: number; forcaExercito: number; prestigio: number };
  /** Fim do round: medalhas dos primeiros de cada ranking e o título de cada um. */
  fimDoRound: { medalhas: string[]; mostradosPorRanking: number; titulos: Record<string, string> };
  /** Lista de alvos: tantos acima e abaixo no Domínio, o máximo da busca e a faixa de força "parecida". */
  alvos: { acima: number; abaixo: number; buscaMaximo: number; parecidoDe: number; parecidoAte: number };
  /** Rankings de batalha: o que conta como vitória arrasadora e se batalhas contra treino contam. */
  rankingBatalhas: { arrasadoSoldadosMax: number; arrasadoRecursosMax: number; contraTreinoContam: boolean };
  inicio: {
    provincias: number;
    recursos: Recursos;
    populacao: number;
    moral: number;
    prestigio: number;
    /** Tropas iniciais por tipo, espiões incluídos. */
    tropas: Record<string, number>;
    protecaoHoras: number;
  };
  entradaTardia: {
    bonusProducao: number;
    bonusAteFracaoMediana: number;
    turnosPorDia: number;
    turnosMax: number;
    ouroPorDia: number;
    diaLimite: number;
  };
  terrenos: string[];
  /** Climas do dia (um é sorteado para cada dia do round; o sorteio usa os nomes em ordem alfabética). */
  climaDoDia: Record<string, ConfigClima>;
  civilizacoes: Record<string, ConfigCivilizacao>;
  /** Passos do tutorial, na ordem do config. */
  tutorial: PassoTutorial[];
  /** Enquanto o tutorial não termina (ou não é pulado), só a ação do passo atual é aceita. */
  tutorialObrigatorio: boolean;
  /** Sem tutorial no app: as recompensas de todos os passos entram na criação do império (só em round novo). */
  tutorialNaEntrada: boolean;
  /** O terreno sorteado de cada império vale (como no simulador)? Senão, só o terreno do dia. */
  terrenoProprio: boolean;
  /** Recursos inteiros: produção, custos e saque arredondados para baixo (decisão do dono). */
  inteiros: boolean;
  /**
   * Economia pelo relógio (decisão 39): a produção anda sozinha a cada turno de relógio e as obras custam e gastam
   * recursos. null nos rounds criados antes dela (sem o bloco `economia_relogio` no config gravado): modo antigo.
   */
  economiaRelogio: ConfigEconomiaRelogio | null;
  /**
   * Energia (decisão 40): só com a economia pelo relógio. O contador `turnos` do império passa a ser a energia
   * (`turnos.porHora`, `maximoAcumulado` e `iniciais` vêm daqui) e só atacar, sabotar, espionar e parecer fraco gastam.
   */
  energia: ConfigEnergia | null;
  /** Prêmio da defesa vencida e recuperação da moral (decisão 41); null nos rounds antigos. */
  combateNovo: {
    /** Decisão 50: invasão pela faixa atingida (null = a regra de antes: tudo o que é tomado vai ao atacante). */
    invasaoFaixa: ConfigInvasaoFaixa | null;
    moralRecupera: { porDia: number; ate: number };
    premioDefesa: ConfigPremioDefesa;
  } | null;
  /** Erro extra do espião e "parecer fraco" (decisão 42); null nos rounds antigos. */
  engano: { erroExtra: number; fatorVisto: number; horas: number; reveladoComChance: number } | null;
}

/** Números da economia pelo relógio (bloco `economia_relogio`). */
export interface ConfigEconomiaRelogio {
  turnosPorHora: number;
  /** Custo inicial de cada obra; cresce `custoCrescimentoPorConstrucao` por obra que o império já tem. */
  custos: Record<string, Partial<Recursos>>;
  custoCrescimentoPorConstrucao: number;
  /** Gasto por turno de cada obra, × k = min(`maximo`, 1 + max(obras, P) / `divisor`). */
  manutencao: Record<string, Partial<Recursos>>;
  manutencaoDivisor: number;
  manutencaoMaximo: number;
  /** O ouro da província livre cai com o peso da manutenção: × max(0, 1 − (k − 1) / este valor). */
  divisorProvinciaLivre: number;
  trabalhadoresPorObra: number;
  capacidadePorCasa: number;
  crescimentoPopulacao: { fracao: number; fixo: number; efeitoImpostoMinimo: number };
  excessoPopulacaoPorTurno: number;
  exercito: { fracaoPopulacao: number; vagasPorQuartel: number };
  /** Decisão 50: limite próprio dos espiões (fração da população). */
  espioes: { fracaoPopulacao: number };
  explorar: { base: number; a: number; b: number; comidaPorProvincia: number; usaMaiorTamanho: boolean };
  demolirDevolve: number;
  armazem: { turnos: number; minimo: number; exploracoes: number };
  semComida: { populacao: number; tropas: number; moral: number; obrasFecham: number };
  semOuro: { tropas: number };
  /** Entrada aceita até esta fração da duração do round (sem bônus de entrada tardia). */
  entradaAteFracaoDoRound: number;
}

export interface ConfigEnergia {
  maximo: number;
  porHora: number;
  inicial: number;
  /** Energia de cada turno que o config soma ou tira do ataque (civilização, clima, marcha forçada). */
  porTurnoAntigo: number;
  /** Turnos do ataque no config antigo (`acoes_turnos.atacar`), base da conversão acima. */
  turnosAtaqueAntigo: number;
  acoes: Record<string, number>;
  /** Unidades treinadas por turno gasto (`treino_por_turno`); sem ele, treinar não tem lote. */
  treinoPorTurno: number | null;
  /** Decisão 50: soldados já no exército que somam +1 turno por lote de treino (null = custo fixo). */
  treinoCrescimento: number | null;
}

export interface ConfigInvasaoFaixa {
  porR: number;
  max: number;
  destruidas: number;
  destruidasExtraVazias: number;
  atacanteBase: number;
  atacantePorR: number;
  atacanteMax: number;
}

export interface ConfigPremioDefesa {
  /** Fração das tropas enviadas pelo atacante (por tipo) que viram soldados do defensor que venceu. */
  tropasEnviadas: number;
  /** Fração do ouro do atacante que passa ao defensor. */
  ouro: number;
  /** Os prisioneiros nunca passam desta fração dos sobreviventes do atacante (por tipo). */
  maxSobreviventes: number;
}

/** Efeitos de um clima do dia: valem para todos os impérios, o dia inteiro. Neutro = 1 (ou 0 turnos). */
export interface ConfigClima {
  /** Multiplicador do ataque por tipo de tropa. */
  ataqueTropa: Record<string, number>;
  /** Multiplicador da força de defesa. */
  defesa: number;
  /** Multiplicador da produção por tipo de construção. */
  producaoConstrucao: Record<string, number>;
  /** Turnos a mais (ou a menos) que um ataque gasta. */
  turnosAtaque: number;
}

/** O que conta como cumprir um passo do tutorial (vem do nome do passo no config). */
export type RequisitoTutorial =
  | { tipo: "construir"; construcoes: string[] }
  | { tipo: "explorar" }
  | { tipo: "governar_lote"; n: number }
  | { tipo: "treinar" }
  | { tipo: "formacao_defesa" }
  | { tipo: "espionar_treino" }
  | { tipo: "composicao" }
  | { tipo: "atacar_treino" };

export interface RecompensaTutorial {
  recursos: Partial<Recursos>;
  turnos: number;
  /** Tropas por tipo, espiões incluídos. */
  tropas: Record<string, number>;
  construcoes: Record<string, number>;
  estratagemas: number;
}

export interface PassoTutorial {
  etapa: number;
  passo: string;
  requisito: RequisitoTutorial;
  recompensa: RecompensaTutorial;
}

export class ErroConfig extends Error {
  constructor(caminho: string, problema: string) {
    super(`game_config.json: ${caminho}: ${problema}`);
    this.name = "ErroConfig";
  }
}

type Obj = Record<string, unknown>;

function ehObj(v: unknown): v is Obj {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

function pegar(raiz: unknown, caminho: string): unknown {
  let atual: unknown = raiz;
  for (const parte of caminho.split(".")) {
    // listas: a parte do caminho é o índice (ex.: "tutorial.0.passo")
    const dentro = Array.isArray(atual)
      ? /^\d+$/.test(parte) && Number(parte) < atual.length
      : ehObj(atual) && parte in atual;
    if (!dentro) throw new ErroConfig(caminho, "campo ausente");
    atual = (atual as Record<string, unknown>)[parte];
  }
  return atual;
}

function num(raiz: unknown, caminho: string): number {
  const v = pegar(raiz, caminho);
  if (typeof v !== "number" || !Number.isFinite(v)) throw new ErroConfig(caminho, "deveria ser um número");
  return v;
}

function inteiroPositivo(raiz: unknown, caminho: string): number {
  const v = num(raiz, caminho);
  if (!Number.isInteger(v) || v <= 0) throw new ErroConfig(caminho, "deveria ser um inteiro maior que zero");
  return v;
}

function bool(raiz: unknown, caminho: string): boolean {
  const v = pegar(raiz, caminho);
  if (typeof v !== "boolean") throw new ErroConfig(caminho, "deveria ser true ou false");
  return v;
}

function obj(raiz: unknown, caminho: string): Obj {
  const v = pegar(raiz, caminho);
  if (!ehObj(v)) throw new ErroConfig(caminho, "deveria ser um objeto");
  return v;
}

function mapaNum(raiz: unknown, caminho: string): Record<string, number> {
  const o = obj(raiz, caminho);
  const r: Record<string, number> = {};
  for (const k of Object.keys(o)) if (!k.startsWith("_")) r[k] = num(raiz, `${caminho}.${k}`);
  return r;
}

function textos(raiz: unknown, caminho: string): string[] {
  const v = pegar(raiz, caminho);
  if (!Array.isArray(v) || !v.every((x) => typeof x === "string")) {
    throw new ErroConfig(caminho, "deveria ser uma lista de textos");
  }
  return v;
}

function recursosParciais(raiz: unknown, caminho: string): Partial<Recursos> {
  const o = obj(raiz, caminho);
  const r: Partial<Recursos> = {};
  for (const rec of RECURSOS) if (rec in o) r[rec] = num(raiz, `${caminho}.${rec}`);
  return r;
}

function lerFimDoRound(json: unknown): Config["fimDoRound"] {
  const medalhas = pegar(json, "fim_do_round.medalhas");
  exigir(
    Array.isArray(medalhas) && medalhas.length > 0 && medalhas.every((m) => typeof m === "string"),
    "fim_do_round.medalhas",
    "deve ser uma lista de nomes",
  );
  const titulos: Record<string, string> = {};
  for (const [k, v] of Object.entries(obj(json, "fim_do_round.titulos"))) {
    if (k.startsWith("_")) continue;
    exigir(typeof v === "string" && v.length > 0, `fim_do_round.titulos.${k}`, "deve ser um texto");
    titulos[k] = v as string;
  }
  return {
    medalhas: medalhas as string[],
    mostradosPorRanking: num(json, "fim_do_round.mostrados_por_ranking"),
    titulos,
  };
}

function lerAliancas(json: unknown): ConfigAliancas {
  const permissoes = {} as Record<PermissaoAlianca, CargoAlianca[]>;
  for (const p of PERMISSOES_ALIANCA) {
    const caminho = `aliancas.permissoes.${p}`;
    const v = obj(json, "aliancas.permissoes")[p];
    exigir(
      Array.isArray(v) && v.every((c) => (CARGOS_ALIANCA as readonly unknown[]).includes(c)),
      caminho,
      `deve ser uma lista de cargos (${CARGOS_ALIANCA.join(", ")})`,
    );
    permissoes[p] = v as CargoAlianca[];
  }
  const faixa = (c: string) => {
    const f = { min: num(json, `${c}.min`), max: num(json, `${c}.max`) };
    exigir(f.min >= 1 && f.min <= f.max, c, "min deve ser ao menos 1 e no máximo max");
    return f;
  };
  return {
    membrosMax: num(json, "aliancas.max_membros"),
    ataqueEntreMembros: bool(json, "aliancas.ataque_entre_membros"),
    conselheirosMax: num(json, "aliancas.conselheiros_max"),
    inimigosMax: num(json, "aliancas.inimigos_max"),
    prestigioExtraContraInimigo: num(json, "aliancas.prestigio_extra_contra_inimigo"),
    esperaHorasAoSair: num(json, "aliancas.espera_apos_sair_horas"),
    conviteValidadeHoras: num(json, "aliancas.convite_validade_horas"),
    nomeLetras: faixa("aliancas.nome_letras"),
    siglaLetras: faixa("aliancas.sigla_letras"),
    textoMax: num(json, "aliancas.texto_max"),
    muralMostradas: num(json, "aliancas.mural_mostradas"),
    permissoes,
  };
}

function exigir(condicao: boolean, caminho: string, problema: string): void {
  if (!condicao) throw new ErroConfig(caminho, problema);
}

const CHAVES_CLIMA = new Set(["ataque_tropa", "defesa", "producao_construcao", "turnos_ataque"]);

function lerClimas(json: unknown, construcoes: string[], tropas: string[]): Record<string, ConfigClima> {
  const climas: Record<string, ConfigClima> = {};
  const raiz = "clima_do_dia.climas";
  for (const nome of Object.keys(obj(json, raiz))) {
    if (nome.startsWith("_")) continue;
    const base = `${raiz}.${nome}`;
    const c = obj(json, base);
    for (const k of Object.keys(c)) {
      exigir(k.startsWith("_") || CHAVES_CLIMA.has(k), `${base}.${k}`, "efeito de clima desconhecido");
    }
    const ataqueTropa = "ataque_tropa" in c ? mapaNum(json, `${base}.ataque_tropa`) : {};
    for (const t of Object.keys(ataqueTropa)) {
      exigir(tropas.includes(t), `${base}.ataque_tropa.${t}`, "tropa desconhecida");
    }
    const producaoConstrucao = "producao_construcao" in c ? mapaNum(json, `${base}.producao_construcao`) : {};
    for (const t of Object.keys(producaoConstrucao)) {
      exigir(construcoes.includes(t), `${base}.producao_construcao.${t}`, "construção desconhecida");
    }
    climas[nome] = {
      ataqueTropa,
      defesa: "defesa" in c ? num(json, `${base}.defesa`) : 1,
      producaoConstrucao,
      turnosAtaque: "turnos_ataque" in c ? num(json, `${base}.turnos_ataque`) : 0,
    };
  }
  return climas;
}

/** Chaves de `construcoes` que não são tipos de construção. */
const CONSTRUCOES_NAO_TIPO = new Set(["custo", "provincia_livre"]);

/** Arredonda para baixo quando o config pede números inteiros (a folga evita 29,9999 virar 29). */
export function arredondar(config: Config, v: number): number {
  return config.inteiros ? Math.floor(v + 1e-9) : v;
}

/** O terreno do império que vale nas contas: o sorteado, se `terreno_proprio`; senão nenhum. */
export function terrenoEfetivo(config: Config, terreno: string): string | null {
  return config.terrenoProprio ? terreno : null;
}

export function carregarConfig(json: unknown): Config {
  exigir(ehObj(json), "(raiz)", "deveria ser um objeto");

  const terrenos = Object.keys(mapaNum(json, "combate.terreno_defesa"));

  const tiposConstrucao: Record<string, ConfigConstrucao> = {};
  for (const tipo of Object.keys(obj(json, "construcoes"))) {
    if (tipo.startsWith("_") || CONSTRUCOES_NAO_TIPO.has(tipo)) continue;
    const base = `construcoes.${tipo}`;
    const c = obj(json, base);
    const bonusTerreno = "bonus_terreno" in c ? mapaNum(json, `${base}.bonus_terreno`) : {};
    for (const t of Object.keys(bonusTerreno)) {
      exigir(terrenos.includes(t), `${base}.bonus_terreno.${t}`, "terreno desconhecido");
    }
    tiposConstrucao[tipo] = {
      producao: recursosParciais(json, base),
      bonusTerreno,
      capacidadePopulacao: "capacidade_populacao" in c ? num(json, `${base}.capacidade_populacao`) : 0,
      descontoTropas: "desconto_tropas" in c
        ? {
          maximo: num(json, `${base}.desconto_tropas.maximo`),
          metadeEm: num(json, `${base}.desconto_tropas.metade_em`),
        }
        : null,
    };
  }

  const tropas: Record<string, ConfigTropa> = {};
  for (const tipo of Object.keys(obj(json, "tropas.tipos"))) {
    const base = `tropas.tipos.${tipo}`;
    const t = obj(json, base);
    const custo = recursosParciais(json, base);
    exigir(Object.keys(custo).length > 0, base, "sem custo de treino (ouro, ferro ou pedra)");
    tropas[tipo] = {
      custo,
      manutOuro: num(json, `${base}.manut_ouro`),
      manutComida: num(json, `${base}.manut_comida`),
      ataque: "ataque" in t ? num(json, `${base}.ataque`) : 0,
      defesa: "defesa" in t ? num(json, `${base}.defesa`) : 0,
      ataqueContraMuralhaMult: "ataque_contra_muralha_mult" in t ? num(json, `${base}.ataque_contra_muralha_mult`) : 0,
      forteContra: "forte_contra" in t ? textos(json, `${base}.forte_contra`) : [],
      fracaContra: "fraca_contra" in t ? textos(json, `${base}.fraca_contra`) : [],
    };
  }
  // Alvos de vantagem: outro tipo de tropa, "todas" ou "muralha" (o efeito contra a muralha vem de ataque_contra_muralha_mult).
  for (const [tipo, t] of Object.entries(tropas)) {
    for (const alvo of [...t.forteContra, ...t.fracaContra]) {
      exigir(
        alvo in tropas || alvo === "todas" || alvo === "muralha",
        `tropas.tipos.${tipo}`,
        `alvo desconhecido: ${alvo}`,
      );
    }
  }

  const formacoes: Record<string, ConfigFormacao> = {};
  const lerFormacao = (caminho: string, nome: string, civilizacao: string | null) => {
    exigir(!(nome in formacoes), caminho, "formação com nome repetido");
    const efeitos: Record<string, number> = {};
    const txt: Record<string, string> = {};
    let soDefesa = false;
    let custoOuroPorSoldado = 0;
    const requisitos: Record<string, number> = {};
    for (const [chave, v] of Object.entries(obj(json, caminho))) {
      if (chave.startsWith("_")) continue;
      if (chave === "requisitos") {
        for (const tipo of Object.keys(obj(json, `${caminho}.requisitos`))) {
          exigir(tipo in tropas && tipo !== TIPO_ESPIAO, `${caminho}.requisitos.${tipo}`, "tipo de tropa desconhecido");
          requisitos[tipo] = num(json, `${caminho}.requisitos.${tipo}`);
          exigir(
            requisitos[tipo] > 0 && requisitos[tipo] <= 1,
            `${caminho}.requisitos.${tipo}`,
            "deve estar entre 0 e 1",
          );
        }
      } else if (chave === "so_defesa") soDefesa = bool(json, `${caminho}.so_defesa`);
      else if (chave === "custo_ouro_por_soldado") custoOuroPorSoldado = num(json, `${caminho}.${chave}`);
      else if (typeof v === "string") txt[chave] = v;
      else {
        exigir(EFEITOS_FORMACAO.has(chave), `${caminho}.${chave}`, "efeito de formação desconhecido");
        efeitos[chave] = num(json, `${caminho}.${chave}`);
      }
    }
    formacoes[nome] = { civilizacao, soDefesa, custoOuroPorSoldado, efeitos, textos: txt, requisitos };
  };
  for (const nome of Object.keys(obj(json, "formacoes"))) {
    if (nome.startsWith("_") || nome === "slots_salvos") continue;
    lerFormacao(`formacoes.${nome}`, nome, null);
  }

  const civilizacoes: Record<string, ConfigCivilizacao> = {};
  for (const civ of Object.keys(obj(json, "civilizacoes"))) {
    const valores: Record<string, number> = {};
    let producaoInicial: ConfigCivilizacao["producaoInicial"] = null;
    for (const lado of ["bonus", "penalidade"]) {
      const base = `civilizacoes.${civ}.${lado}`;
      for (const [chave, v] of Object.entries(obj(json, base))) {
        if (chave === "producao_inicial") {
          producaoInicial = { fator: num(json, `${base}.${chave}.fator`), horas: num(json, `${base}.${chave}.horas`) };
        } else if (typeof v === "number") {
          exigir(!(chave in valores), `${base}.${chave}`, "aparece em bonus e em penalidade");
          valores[chave] = v;
        }
      }
    }
    const nome = pegar(json, `civilizacoes.${civ}.nome`);
    exigir(typeof nome === "string" && nome.length > 0, `civilizacoes.${civ}.nome`, "deveria ser um texto");
    for (const nome of Object.keys(obj(json, `civilizacoes.${civ}.formacao`))) {
      lerFormacao(`civilizacoes.${civ}.formacao.${nome}`, nome, civ);
    }
    civilizacoes[civ] = {
      nome: nome as string,
      bonus: obj(json, `civilizacoes.${civ}.bonus`),
      penalidade: obj(json, `civilizacoes.${civ}.penalidade`),
      valores,
      producaoInicial,
    };
  }

  const acoesTurnos = mapaNum(json, "acoes_turnos");

  const config: Config = {
    versao: String(pegar(json, "_versao")),
    turnos: {
      porHora: num(json, "turnos.por_hora"),
      maximoAcumulado: num(json, "turnos.maximo_acumulado"),
      iniciais: num(json, "turnos.iniciais"),
    },
    moral: { minimo: num(json, "moral.minimo"), maximo: num(json, "moral.maximo") },
    populacao: {
      capacidadeCapital: num(json, "populacao.capacidade_capital"),
      capacidadePorProvincia: num(json, "populacao.capacidade_por_provincia"),
      crescimentoPorTurno: num(json, "populacao.crescimento_por_turno"),
      crescimentoFixoPorTurno: num(json, "populacao.crescimento_fixo_por_turno"),
      consumoComidaPorHabitante: num(json, "populacao.consumo_comida_por_habitante"),
      impostoFator: num(json, "populacao.imposto_fator"),
      taxaPadrao: num(json, "populacao.taxa_padrao"),
      taxaAjustavel: bool(json, "populacao.taxa_ajustavel"),
      taxaMinima: num(json, "populacao.taxa_minima"),
      taxaMaxima: num(json, "populacao.taxa_maxima"),
      taxaPasso: num(json, "populacao.taxa_passo"),
      efeitoTaxa: {
        moralPorTurnoPorPonto: num(json, "populacao.efeito_taxa.moral_por_turno_por_ponto"),
        crescimentoPorPonto: num(json, "populacao.efeito_taxa.crescimento_por_ponto"),
        fugaPopulacaoPorPonto: num(json, "populacao.efeito_taxa.fuga_populacao_por_ponto"),
      },
      fome: {
        encolhePorTurno: num(json, "populacao.fome.encolhe_por_turno"),
        moralPorTurno: num(json, "populacao.fome.moral_por_turno"),
      },
    },
    eficiencia: { divisor: num(json, "eficiencia.divisor") },
    construcoes: {
      custo: {
        ouro: num(json, "construcoes.custo.ouro"),
        pedra: num(json, "construcoes.custo.pedra"),
        turnos: num(json, "construcoes.custo.turnos"),
        crescimento: {
          ouroPorConstrucao: num(json, "construcoes.custo.crescimento.ouro_por_construcao"),
          pedraPorConstrucao: num(json, "construcoes.custo.crescimento.pedra_por_construcao"),
        },
      },
      tipos: tiposConstrucao,
      provinciaLivre: recursosParciais(json, "construcoes.provincia_livre"),
    },
    explorar: {
      turnos: num(json, "explorar.turnos"),
      base: num(json, "explorar.base"),
      a: num(json, "explorar.a"),
      b: num(json, "explorar.b"),
      usaMaiorTamanho: bool(json, "explorar.usa_maior_tamanho"),
    },
    acoesTurnos,
    tropas,
    treino: {
      limiteExercitoFracaoPopulacao: num(json, "tropas.limite_exercito_fracao_populacao"),
      maxFracaoPopulacaoPorTurno: num(json, "tropas.treino_max_fracao_populacao_por_turno"),
      desercaoSemOuroFracaoPorTurno: num(json, "tropas.desercao_sem_ouro_fracao_por_turno"),
    },
    muralha: {
      custoPedraPorNivel: num(json, "muralha.custo_pedra_por_nivel"),
      nivelMaximo: num(json, "muralha.nivel_maximo"),
      bonusPorNivel: num(json, "muralha.bonus_por_nivel"),
      bonusReduzido: {
        aPartirDoNivel: num(json, "muralha.bonus_reduzido.a_partir_do_nivel"),
        bonusPorNivel: num(json, "muralha.bonus_reduzido.bonus_por_nivel"),
      },
      manutencaoPedraPorNivelPorProvincia: num(json, "muralha.manutencao_pedra_por_nivel_por_provincia"),
      semPedraPerdeNiveisPorTurno: num(json, "muralha.sem_pedra_perde_niveis_por_turno"),
      derrotaPerdeNiveis: num(json, "muralha.derrota_perde_niveis"),
      cercoPontosPorNivel: num(json, "muralha.cerco_pontos_por_nivel"),
    },
    exercicio: {
      ouroPorSoldado: num(json, "exercicio_militar.ouro_por_soldado"),
      moral: num(json, "exercicio_militar.moral"),
      porDia: num(json, "exercicio_militar.por_dia"),
    },
    desgaste: {
      prestigioPorDia: num(json, "desgaste.prestigio_por_dia"),
      muralhaACadaDias: num(json, "muralha.perde_1_nivel_a_cada_horas") / 24,
      moralPorDiaSemAcaoMilitar: num(json, "desgaste.moral_por_dia_sem_acao_militar"),
    },
    prestigio: {
      explorar: num(json, "prestigio.explorar"),
      construir: num(json, "prestigio.construir"),
      vitoriaPorR: num(json, "prestigio.vitoria_por_R"),
      vitoriaRMaximo: num(json, "prestigio.vitoria_r_maximo"),
      defesaBemSucedida: num(json, "prestigio.defesa_bem_sucedida"),
      espionagemBemSucedida: num(json, "prestigio.espionagem_bem_sucedida"),
    },
    espionagem: {
      pesoDefensor: num(json, "espionagem.peso_defensor"),
      chanceMin: num(json, "espionagem.chance_min"),
      chanceMax: num(json, "espionagem.chance_max"),
      margem: {
        apertado: num(json, "espionagem.margem_erro.sucesso_apertado"),
        folgado: num(json, "espionagem.margem_erro.sucesso_folgado"),
      },
      falhaPerdeEspioes: num(json, "espionagem.falha_perde_espioes"),
      validadeHoras: num(json, "espionagem.validade_horas"),
      sabotagem: {
        pesoDefensor: num(json, "espionagem.sabotagem.peso_defensor"),
        corteProducao: num(json, "espionagem.sabotagem.corte_producao"),
        duracaoHoras: num(json, "espionagem.sabotagem.duracao_horas"),
      },
      encerraProtecaoETregua: bool(json, "espionagem.encerra_protecao_e_tregua"),
      valeContraTreino: bool(json, "espionagem.vale_contra_treino"),
      soNoAlcance: bool(json, "espionagem.so_no_alcance"),
    },
    aliancas: lerAliancas(json),
    estratagemas: {
      custoPrestigio: num(json, "estratagemas.custo_prestigio"),
      usosPor24h: num(json, "estratagemas.usos_por_24h"),
      marchaForcadaTurnos: num(json, "estratagemas.marcha_forcada.turnos_ataque"),
      fortificar: {
        muralhaTemporaria: num(json, "estratagemas.fortificar.muralha_temporaria"),
        duracaoHoras: num(json, "estratagemas.fortificar.duracao_horas"),
      },
      celeirosCheios: {
        manutencaoComida: num(json, "estratagemas.celeiros_cheios.manutencao_comida"),
        duracaoHoras: num(json, "estratagemas.celeiros_cheios.duracao_horas"),
      },
    },
    tregua: {
      duracaoHoras: num(json, "tregua.duracao_horas"),
      custoOuroBase: num(json, "tregua.custo_ouro_base"),
      custoOuroPorProvincia: num(json, "tregua.custo_ouro_por_provincia"),
      custoComidaPorSoldado: num(json, "tregua.custo_comida_por_soldado"),
      usosPorDia: num(json, "tregua.usos_por_dia"),
      recargaHoras: num(json, "tregua.recarga_horas"),
      podeAtacarDurante: bool(json, "tregua.pode_atacar_durante"),
      atacarEncerra: bool(json, "tregua.atacar_encerra"),
    },
    combate: {
      vantagem: { forte: num(json, "tropas.vantagem.forte"), fraca: num(json, "tropas.vantagem.fraca") },
      moral: { base: num(json, "combate.moral.base"), fator: num(json, "combate.moral.fator") },
      infoSemEspionagem: num(json, "combate.informacao_sem_espionagem_24h"),
      terrenoDefesa: mapaNum(json, "combate.terreno_defesa"),
      cavalariaAtacandoEmPlanicie: num(json, "combate.cavalaria_atacando_em_planicie"),
      fomeForca: num(json, "populacao.fome.forca_tropas"),
      ruidoPorTipo: {
        desvio: num(json, "combate.ruido_por_tipo.desvio"),
        corte: num(json, "combate.ruido_por_tipo.corte"),
      },
      ruidoGeral: { desvio: num(json, "combate.ruido_geral.desvio") },
      perdas: {
        atacante: { coef: num(json, "combate.perdas.atacante.coef"), max: num(json, "combate.perdas.atacante.max") },
        defensor: { coef: num(json, "combate.perdas.defensor.coef"), max: num(json, "combate.perdas.defensor.max") },
      },
      moralVitoria: num(json, "combate.moral_vitoria"),
      moralDerrota: num(json, "combate.moral_derrota"),
      invasao: {
        porR: num(json, "combate.ganhos.invasao.por_R"),
        max: num(json, "combate.ganhos.invasao.max"),
        construcoesDestruidas: num(json, "combate.ganhos.invasao.construcoes_destruidas"),
        provinciasMinimasDefensor: num(json, "combate.ganhos.invasao.provincias_minimas_defensor"),
      },
      saque: {
        porR: num(json, "combate.ganhos.saque.por_R"),
        max: num(json, "combate.ganhos.saque.max"),
        recursos: textos(json, "combate.ganhos.saque.recursos").map((r) => {
          exigir(
            (RECURSOS as readonly string[]).includes(r),
            "combate.ganhos.saque.recursos",
            `recurso desconhecido: ${r}`,
          );
          return r as keyof Recursos;
        }),
      },
      comidaMarchaPorSoldado: num(json, "combate.comida_marcha_por_soldado"),
      alcance: { min: num(json, "combate.alcance.min"), max: num(json, "combate.alcance.max") },
      mesmoAlvoInvasaoHoras: num(json, "combate.mesmo_alvo_invasao_intervalo_horas"),
      ganhosPelaMetadeHoras: num(json, "combate.ganhos_pela_metade_se_atacado_nas_ultimas_horas"),
      limiteAtaquesSofridosPorDia: num(json, "combate.limite_ataques_sofridos_por_dia"),
      ganhosContraBonusTardio: num(json, "entrada_tardia.ganhos_contra_quem_tem_bonus"),
      atacarEncerraProtecao: bool(json, "combate.atacar_encerra_protecao_com_aviso"),
      retorno: {
        minutos: Object.fromEntries(
          Object.keys(obj(json, "combate.retorno.minutos")).map((t) => [t, num(json, `combate.retorno.minutos.${t}`)]),
        ),
        marchaForcadaReducao: num(json, "combate.retorno.marcha_forcada_reducao"),
        fatorTreino: num(json, "combate.retorno.fator_treino"),
      },
      predefinicoes: {
        ataque: num(json, "combate.predefinicoes.ataque"),
        defesa: num(json, "combate.predefinicoes.defesa"),
      },
      formacoesGerais: bool(json, "combate.formacoes_gerais"),
    },
    formacoes,
    elo: {
      inicial: num(json, "ranking.estratego_elo.inicial"),
      kInicial: num(json, "ranking.estratego_elo.k_inicial"),
      batalhasAteKMenor: num(json, "ranking.estratego_elo.batalhas_ate_k_menor"),
      kDepois: num(json, "ranking.estratego_elo.k_depois"),
    },
    riquezaPesos: {
      ouro: num(json, "ranking.riqueza_pesos.ouro"),
      comida: num(json, "ranking.riqueza_pesos.comida"),
      pedra: num(json, "ranking.riqueza_pesos.pedra"),
      ferro: num(json, "ranking.riqueza_pesos.ferro"),
    },
    dominio: {
      provincias: num(json, "ranking.dominio.provincias"),
      riquezaBruta: num(json, "ranking.dominio.riqueza_bruta"),
      forcaExercito: num(json, "ranking.dominio.forca_exercito"),
      prestigio: num(json, "ranking.dominio.prestigio"),
    },
    fimDoRound: lerFimDoRound(json),
    alvos: {
      acima: inteiroPositivo(json, "alvos.acima"),
      abaixo: inteiroPositivo(json, "alvos.abaixo"),
      buscaMaximo: inteiroPositivo(json, "alvos.busca_maximo"),
      parecidoDe: num(json, "alvos.parecido_de"),
      parecidoAte: num(json, "alvos.parecido_ate"),
    },
    rankingBatalhas: {
      arrasadoSoldadosMax: num(json, "ranking.arrasado.soldados_max"),
      arrasadoRecursosMax: num(json, "ranking.arrasado.recursos_max"),
      contraTreinoContam: bool(json, "ranking.batalhas_contra_treino_contam"),
    },
    inicio: {
      provincias: num(json, "inicio.provincias"),
      recursos: {
        ouro: num(json, "inicio.ouro"),
        comida: num(json, "inicio.comida"),
        pedra: num(json, "inicio.pedra"),
        ferro: num(json, "inicio.ferro"),
      },
      populacao: num(json, "inicio.populacao"),
      moral: num(json, "inicio.moral"),
      prestigio: num(json, "inicio.prestigio"),
      tropas: { ...mapaNum(json, "inicio.exercito"), espioes: num(json, "inicio.espioes") },
      protecaoHoras: num(json, "inicio.protecao_horas"),
    },
    entradaTardia: {
      bonusProducao: num(json, "entrada_tardia.bonus_producao"),
      bonusAteFracaoMediana: num(json, "entrada_tardia.bonus_ate_fracao_mediana"),
      turnosPorDia: num(json, "entrada_tardia.turnos.por_dia_passado"),
      turnosMax: num(json, "entrada_tardia.turnos.max"),
      ouroPorDia: num(json, "entrada_tardia.ouro.por_dia_passado"),
      diaLimite: num(json, "entrada_tardia.dia_limite_para_entrar"),
    },
    terrenos,
    climaDoDia: lerClimas(json, Object.keys(tiposConstrucao), Object.keys(tropas)),
    civilizacoes,
    tutorial: lerTutorial(json, Object.keys(tiposConstrucao), Object.keys(tropas)),
    tutorialObrigatorio: bool(json, "tutorial_obrigatorio"),
    tutorialNaEntrada: (json as Record<string, unknown>)["tutorial_na_entrada"] === true,
    terrenoProprio: bool(json, "terreno_proprio"),
    inteiros: bool(json, "numeros_inteiros"),
    economiaRelogio: null,
    energia: null,
    combateNovo: null,
    engano: null,
  };

  // Valores que aparecem em dois lugares do config precisam concordar.
  exigir(
    num(json, "acoes_turnos.construir") === config.construcoes.custo.turnos,
    "acoes_turnos.construir",
    "difere de construcoes.custo.turnos",
  );
  exigir(
    num(json, "entrada_tardia.turnos.base") === config.turnos.iniciais,
    "entrada_tardia.turnos.base",
    "difere de turnos.iniciais",
  );
  exigir(
    num(json, "entrada_tardia.ouro.base") === config.inicio.recursos.ouro,
    "entrada_tardia.ouro.base",
    "difere de inicio.ouro",
  );
  for (const tipo of Object.keys(config.inicio.tropas)) {
    exigir(tipo in tropas, `inicio.exercito.${tipo}`, "tipo de tropa desconhecido");
  }
  // Toda ação gasta ao menos um turno; isso também limita o tamanho dos lotes. (No modo novo, as ações deixam
  // de gastar turnos: os números antigos continuam no config e são conferidos do mesmo jeito.)
  exigir(num(json, "acoes_turnos.governar") > 0, "acoes_turnos.governar", "deveria ser maior que zero");
  exigir(config.construcoes.custo.turnos > 0, "construcoes.custo.turnos", "deveria ser maior que zero");
  exigir(config.explorar.turnos > 0, "explorar.turnos", "deveria ser maior que zero");
  const casa = tiposConstrucao["casa"];
  exigir(
    casa !== undefined && casa.capacidadePopulacao === num(json, "populacao.capacidade_por_casa"),
    "populacao.capacidade_por_casa",
    "difere de construcoes.casa.capacidade_populacao",
  );
  exigir(config.turnos.porHora > 0, "turnos.por_hora", "deveria ser maior que zero");
  exigir(config.eficiencia.divisor > 0, "eficiencia.divisor", "deveria ser maior que zero");
  exigir(config.moral.minimo <= config.moral.maximo, "moral", "minimo maior que maximo");
  exigir(TIPO_ESPIAO in tropas, `tropas.tipos.${TIPO_ESPIAO}`, "campo ausente");
  for (const acao of ["treinar", "reforcar_muralha", "exercicio"]) {
    exigir((acoesTurnos[acao] ?? 0) > 0, `acoes_turnos.${acao}`, "deveria ser maior que zero");
  }
  exigir(
    config.treino.maxFracaoPopulacaoPorTurno > 0,
    "tropas.treino_max_fracao_populacao_por_turno",
    "deveria ser maior que zero",
  );
  exigir(
    Number.isInteger(config.exercicio.porDia) && config.exercicio.porDia >= 1,
    "exercicio_militar.por_dia",
    "deveria ser um inteiro ≥ 1",
  );
  // O desgaste roda nas viradas de dia; "perde 1 nível a cada N horas" precisa cair numa virada
  // e concordar com "muralha_niveis_por_48h".
  const dias = config.desgaste.muralhaACadaDias;
  exigir(Number.isInteger(dias) && dias >= 1, "muralha.perde_1_nivel_a_cada_horas", "deveria ser múltiplo de 24");
  exigir(
    num(json, "desgaste.muralha_niveis_por_48h") === -48 / (dias * 24),
    "desgaste.muralha_niveis_por_48h",
    "difere de muralha.perde_1_nivel_a_cada_horas",
  );

  for (const tipo of Object.keys(config.tropas)) {
    if (tipo === TIPO_ESPIAO) continue;
    exigir(
      (config.combate.retorno.minutos[tipo] ?? 0) > 0,
      `combate.retorno.minutos.${tipo}`,
      "falta o tempo de volta",
    );
  }
  exigir(
    0 <= config.combate.retorno.marchaForcadaReducao && config.combate.retorno.marchaForcadaReducao < 1,
    "combate.retorno.marcha_forcada_reducao",
    "deveria ficar entre 0 e 1",
  );
  exigir((acoesTurnos["espionar"] ?? 0) > 0, "acoes_turnos.espionar", "deveria ser maior que zero");
  exigir(
    0 < config.espionagem.chanceMin && config.espionagem.chanceMin <= config.espionagem.chanceMax &&
      config.espionagem.chanceMax < 1 && config.espionagem.chanceMax > 0.5,
    "espionagem",
    "chance_min e chance_max deveriam ficar entre 0 e 1, com chance_max acima de 0,5",
  );
  exigir(
    Number.isInteger(config.tregua.usosPorDia) && config.tregua.usosPorDia >= 1,
    "tregua.usos_por_dia",
    "deveria ser um inteiro ≥ 1",
  );
  exigir((acoesTurnos["atacar"] ?? 0) > 0, "acoes_turnos.atacar", "deveria ser maior que zero");
  exigir(config.combate.moral.base + config.combate.moral.fator > 0, "combate.moral", "força sempre zero");
  exigir(
    config.combate.invasao.construcoesDestruidas >= 0 && config.combate.invasao.construcoesDestruidas <= 1,
    "combate.ganhos.invasao.construcoes_destruidas",
    "deveria estar entre 0 e 1",
  );
  for (const t of terrenos) {
    exigir(t in config.combate.terrenoDefesa, `combate.terreno_defesa.${t}`, "campo ausente");
  }

  aplicarModoNovo(json as Obj, config);
  return config;
}

/** Blocos da economia pelo relógio, da energia, do combate novo e do engano (decisões 39 a 42), se o config os tem. */
function aplicarModoNovo(json: Obj, config: Config): void {
  if ("economia_relogio" in json) {
    const b = "economia_relogio";
    const porTipo = (c: string) => {
      const r: Record<string, Partial<Recursos>> = {};
      for (const tipo of Object.keys(obj(json, c))) {
        if (tipo.startsWith("_") || !(tipo in config.construcoes.tipos)) continue;
        r[tipo] = recursosParciais(json, `${c}.${tipo}`);
      }
      return r;
    };
    const custos = porTipo(`${b}.custos`);
    for (const tipo of Object.keys(config.construcoes.tipos)) {
      exigir(tipo in custos, `${b}.custos.${tipo}`, "falta o custo da obra");
    }
    config.economiaRelogio = {
      turnosPorHora: num(json, `${b}.turnos_por_hora`),
      custos,
      custoCrescimentoPorConstrucao: num(json, `${b}.custo_crescimento_por_construcao`),
      manutencao: porTipo(`${b}.manutencao`),
      manutencaoDivisor: num(json, `${b}.manutencao.divisor`),
      manutencaoMaximo: num(json, `${b}.manutencao.maximo`),
      divisorProvinciaLivre: num(json, `${b}.manutencao.divisor_provincia_livre`),
      trabalhadoresPorObra: num(json, `${b}.trabalhadores_por_obra`),
      capacidadePorCasa: num(json, `${b}.capacidade_por_casa`),
      crescimentoPopulacao: {
        fracao: num(json, `${b}.crescimento_populacao.fracao`),
        fixo: num(json, `${b}.crescimento_populacao.fixo`),
        efeitoImpostoMinimo: num(json, `${b}.crescimento_populacao.efeito_imposto_minimo`),
      },
      excessoPopulacaoPorTurno: num(json, `${b}.excesso_populacao_por_turno`),
      exercito: {
        fracaoPopulacao: num(json, `${b}.exercito.fracao_populacao`),
        vagasPorQuartel: num(json, `${b}.exercito.vagas_por_quartel`),
      },
      espioes: { fracaoPopulacao: num(json, `${b}.espioes.fracao_populacao`) },
      explorar: {
        base: num(json, `${b}.explorar.base`),
        a: num(json, `${b}.explorar.a`),
        b: num(json, `${b}.explorar.b`),
        comidaPorProvincia: num(json, `${b}.explorar.comida_por_provincia`),
        usaMaiorTamanho: bool(json, `${b}.explorar.usa_maior_tamanho`),
      },
      demolirDevolve: num(json, `${b}.demolir_devolve`),
      armazem: {
        turnos: num(json, `${b}.armazem.turnos`),
        minimo: num(json, `${b}.armazem.minimo`),
        exploracoes: num(json, `${b}.armazem.exploracoes`),
      },
      semComida: {
        populacao: num(json, `${b}.sem_comida.populacao`),
        tropas: num(json, `${b}.sem_comida.tropas`),
        moral: num(json, `${b}.sem_comida.moral`),
        obrasFecham: num(json, `${b}.sem_comida.obras_fecham`),
      },
      semOuro: { tropas: num(json, `${b}.sem_ouro.tropas`) },
      entradaAteFracaoDoRound: num(json, `${b}.entrada_ate_fracao_do_round`),
    };
    exigir(config.economiaRelogio.turnosPorHora > 0, `${b}.turnos_por_hora`, "deveria ser maior que zero");
  }

  if ("energia" in json) {
    exigir(config.economiaRelogio !== null, "energia", "só vale junto com economia_relogio");
    const acoes = mapaNum(json, "energia.acoes");
    config.energia = {
      maximo: num(json, "energia.maximo"),
      porHora: num(json, "energia.por_hora"),
      inicial: num(json, "energia.inicial"),
      porTurnoAntigo: num(json, "energia.por_turno_antigo"),
      turnosAtaqueAntigo: config.acoesTurnos["atacar"],
      acoes,
      treinoPorTurno: "treino_por_turno" in obj(json, "energia") ? num(json, "energia.treino_por_turno") : null,
      treinoCrescimento: "treino_crescimento" in obj(json, "energia") ? num(json, "energia.treino_crescimento") : null,
    };
    // O contador de turnos do império vira a energia; as ações que não estão na lista não gastam nada.
    config.turnos = {
      porHora: config.energia.porHora,
      maximoAcumulado: config.energia.maximo,
      iniciais: config.energia.inicial,
    };
    config.acoesTurnos = Object.fromEntries(Object.keys(config.acoesTurnos).map((a) => [a, acoes[a] ?? 0]));
    for (const [a, v] of Object.entries(acoes)) config.acoesTurnos[a] = v;
    // construir, explorar, demolir, treinar, muralha e exercício gastam turnos se estiverem em `energia.acoes`
    config.construcoes.custo.turnos = acoes["construir"] ?? 0;
    config.explorar.turnos = acoes["explorar"] ?? 0;
  } else {
    exigir(config.economiaRelogio === null, "economia_relogio", "precisa do bloco energia");
  }

  if ("combate_novo" in json) {
    const b = "combate_novo";
    config.combate.invasao.porR = num(json, `${b}.invasao.por_R`);
    config.combate.invasao.max = num(json, `${b}.invasao.max`);
    config.combate.moralVitoria = num(json, `${b}.moral_vitoria`);
    config.combate.limiteAtaquesSofridosPorDia = num(json, `${b}.limite_ataques_sofridos_por_dia`);
    const f = `${b}.invasao_faixa`;
    config.combateNovo = {
      invasaoFaixa: "invasao_faixa" in obj(json, b)
        ? {
          porR: num(json, `${f}.por_R`),
          max: num(json, `${f}.max`),
          destruidas: num(json, `${f}.destruidas`),
          destruidasExtraVazias: num(json, `${f}.destruidas_extra_vazias`),
          atacanteBase: num(json, `${f}.atacante_base`),
          atacantePorR: num(json, `${f}.atacante_por_R`),
          atacanteMax: num(json, `${f}.atacante_max`),
        }
        : null,
      moralRecupera: { porDia: num(json, `${b}.moral_recupera.por_dia`), ate: num(json, `${b}.moral_recupera.ate`) },
      premioDefesa: {
        tropasEnviadas: num(json, `${b}.premio_defesa.tropas_enviadas`),
        ouro: num(json, `${b}.premio_defesa.ouro`),
        maxSobreviventes: num(json, `${b}.premio_defesa.max_sobreviventes`),
      },
    };
  }

  if ("engano" in json) {
    config.engano = {
      erroExtra: num(json, "engano.erro_extra"),
      fatorVisto: num(json, "engano.fator_visto"),
      horas: num(json, "engano.horas"),
      reveladoComChance: num(json, "engano.revelado_com_chance"),
    };
  }
}

/**
 * Blocos que `completarConfig` não pode acrescentar a um config gravado: sem eles, o round continua no modo antigo
 * (um round em andamento não muda de economia no meio).
 */
export const BLOCOS_SO_EM_ROUND_NOVO = [
  "economia_relogio",
  "energia",
  "combate_novo",
  "engano",
  "tutorial_na_entrada",
] as const;

/**
 * "faltam turnos: espionar gasta 5, você tem 3". No modo novo o contador é a energia, mas o jogador o conhece como
 * turnos (decisão do dono); no antigo, "faltam turnos: espionar gasta 1, restam 0".
 */
export function textoFaltaContador(config: Config, acao: string, gasta: number, tem: number): string {
  return config.energia
    ? `faltam turnos: ${acao} gasta ${gasta}, você tem ${tem}`
    : `faltam turnos: ${acao} gasta ${gasta}, restam ${tem}`;
}

/** Palavra do contador do império nas mensagens: sempre "turnos" (no modo novo, a energia se chama turnos no jogo). */
export function nomeContador(_config: Config): string {
  return "turnos";
}

/**
 * Passos do tutorial. O requisito sai do nome do passo (ex.: "construir_fazenda_e_mercado",
 * "governar_em_lote_5"); um nome que o jogo não sabe conferir é erro de config.
 */
function lerTutorial(json: unknown, construcoes: string[], tropas: string[]): PassoTutorial[] {
  const lista = pegar(json, "tutorial");
  exigir(Array.isArray(lista), "tutorial", "deveria ser uma lista");
  const vistos = new Set<string>();
  return (lista as unknown[]).map((_, i) => {
    const base = `tutorial.${i}`;
    const passo = pegar(json, `${base}.passo`);
    exigir(typeof passo === "string" && !vistos.has(passo), `${base}.passo`, "deveria ser um texto único");
    vistos.add(passo as string);
    return {
      etapa: num(json, `${base}.etapa`),
      passo: passo as string,
      requisito: requisitoDoPasso(passo as string, `${base}.passo`, construcoes),
      recompensa: lerRecompensa(json, `${base}.recompensa`, construcoes, tropas),
    };
  });
}

function requisitoDoPasso(passo: string, caminho: string, construcoes: string[]): RequisitoTutorial {
  const fixos: Record<string, RequisitoTutorial> = {
    explorar: { tipo: "explorar" },
    treinar_tropas: { tipo: "treinar" },
    salvar_formacao: { tipo: "formacao_defesa" },
    espionar_imperio_treino: { tipo: "espionar_treino" },
    montar_composicao: { tipo: "composicao" },
    atacar_imperio_treino: { tipo: "atacar_treino" },
  };
  if (passo in fixos) return fixos[passo];
  const lote = passo.match(/^governar_em_lote_(\d+)$/);
  if (lote) return { tipo: "governar_lote", n: Number(lote[1]) };
  const construir = passo.match(/^construir_(.+)$/);
  if (construir) {
    const tipos = construir[1].split("_e_");
    for (const t of tipos) exigir(construcoes.includes(t), caminho, `construção desconhecida: ${t}`);
    return { tipo: "construir", construcoes: tipos };
  }
  throw new ErroConfig(caminho, `passo que o jogo não sabe conferir: ${passo}`);
}

function lerRecompensa(json: unknown, caminho: string, construcoes: string[], tropas: string[]): RecompensaTutorial {
  const o = obj(json, caminho);
  const r: RecompensaTutorial = { recursos: {}, turnos: 0, tropas: {}, construcoes: {}, estratagemas: 0 };
  const inteiroPositivo = (c: string) => {
    const v = num(json, c);
    exigir(Number.isInteger(v) && v > 0, c, "deveria ser um inteiro maior que zero");
    return v;
  };
  for (const chave of Object.keys(o)) {
    const c = `${caminho}.${chave}`;
    if (chave.startsWith("_") || chave === "quantidade") continue;
    if ((RECURSOS as readonly string[]).includes(chave)) r.recursos[chave as Recurso] = num(json, c);
    else if (chave === "turnos" || chave === "energia") r.turnos = inteiroPositivo(c);
    else if (chave === "espioes") r.tropas[TIPO_ESPIAO] = inteiroPositivo(c);
    else if (chave === "estratagema") r.estratagemas = inteiroPositivo(c);
    else if (chave === "tropas") {
      for (const t of Object.keys(obj(json, c))) {
        exigir(tropas.includes(t), `${c}.${t}`, "tipo de tropa desconhecido");
        r.tropas[t] = inteiroPositivo(`${c}.${t}`);
      }
    } else if (chave === "construcao") {
      const tipo = pegar(json, c);
      exigir(typeof tipo === "string" && construcoes.includes(tipo), c, "construção desconhecida");
      r.construcoes[tipo as string] = inteiroPositivo(`${caminho}.quantidade`);
    } else throw new ErroConfig(c, "recompensa desconhecida");
  }
  return r;
}

/** Multiplicador de civilização para uma chave (1 se a civilização não tiver essa chave). */
export function fatorCiv(config: Config, civilizacao: string, chave: string): number {
  return civ(config, civilizacao).valores[chave] ?? 1;
}

export function civ(config: Config, civilizacao: string): ConfigCivilizacao {
  const c = config.civilizacoes[civilizacao];
  if (!c) throw new Error(`civilização desconhecida: ${civilizacao}`);
  return c;
}
