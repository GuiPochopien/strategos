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
  /** Desconto no ouro das tropas para quem tem ao menos uma unidade (quartel). */
  descontoTropas: number;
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
    fome: { encolhePorTurno: number; moralPorTurno: number };
  };
  eficiencia: { divisor: number };
  construcoes: {
    custo: { ouro: number; pedra: number; turnos: number };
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
  };
  muralha: { custoPedraPorNivel: number; nivelMaximo: number; bonusPorNivel: number };
  exercicio: { ouroPorSoldado: number; moral: number; porDia: number };
  /** Aplicado a cada virada de dia do round (24 h desde o início). */
  desgaste: {
    /** Fração do prestígio perdida por dia (negativa: -0.03 = cai 3%). */
    prestigioPorDia: number;
    /** A muralha perde 1 nível a cada `muralhaACadaDias` dias. */
    muralhaACadaDias: number;
    moralPorDiaSemAcaoMilitar: number;
  };
  prestigio: { explorar: number; construir: number };
  riquezaPesos: Recursos;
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
  eloInicial: number;
  terrenos: string[];
  civilizacoes: Record<string, ConfigCivilizacao>;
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
    if (!ehObj(atual) || !(parte in atual)) throw new ErroConfig(caminho, "campo ausente");
    atual = atual[parte];
  }
  return atual;
}

function num(raiz: unknown, caminho: string): number {
  const v = pegar(raiz, caminho);
  if (typeof v !== "number" || !Number.isFinite(v)) throw new ErroConfig(caminho, "deveria ser um número");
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

function recursosParciais(raiz: unknown, caminho: string): Partial<Recursos> {
  const o = obj(raiz, caminho);
  const r: Partial<Recursos> = {};
  for (const rec of RECURSOS) if (rec in o) r[rec] = num(raiz, `${caminho}.${rec}`);
  return r;
}

function exigir(condicao: boolean, caminho: string, problema: string): void {
  if (!condicao) throw new ErroConfig(caminho, problema);
}

/** Chaves de `construcoes` que não são tipos de construção. */
const CONSTRUCOES_NAO_TIPO = new Set(["custo", "provincia_livre"]);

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
      descontoTropas: "desconto_tropas" in c ? num(json, `${base}.desconto_tropas`) : 0,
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
    };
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
    },
    muralha: {
      custoPedraPorNivel: num(json, "muralha.custo_pedra_por_nivel"),
      nivelMaximo: num(json, "muralha.nivel_maximo"),
      bonusPorNivel: num(json, "muralha.bonus_por_nivel"),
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
    },
    riquezaPesos: {
      ouro: num(json, "ranking.riqueza_pesos.ouro"),
      comida: num(json, "ranking.riqueza_pesos.comida"),
      pedra: num(json, "ranking.riqueza_pesos.pedra"),
      ferro: num(json, "ranking.riqueza_pesos.ferro"),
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
    eloInicial: num(json, "ranking.estratego_elo.inicial"),
    terrenos,
    civilizacoes,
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
  // Toda ação gasta ao menos um turno; isso também limita o tamanho dos lotes.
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

  return config;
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
