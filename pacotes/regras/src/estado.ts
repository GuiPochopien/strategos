/** Estado de um império, como o pacote de regras o enxerga (sem banco). */
import type { Recursos } from "./config.ts";

export interface EstadoImperio {
  civilizacao: string;
  terreno: string;
  provincias: number;
  /** Maior número de províncias já alcançado (o custo de explorar usa este valor). */
  provinciasMax: number;
  recursos: Recursos;
  populacao: number;
  moral: number;
  prestigio: number;
  /** Quantidade por tipo de construção. Províncias livres = províncias − soma das construções. */
  construcoes: Record<string, number>;
  /** Quantidade por tipo de tropa, espiões incluídos. */
  tropas: Record<string, number>;
  /** Tropas em marcha de volta de um ataque: fora de casa (não defendem nem atacam), mas pagam manutenção e
   * contam no limite do exército e na força do ranking. Não são gravadas com o estado (vêm da tabela `marchas`). */
  tropasFora?: Record<string, number>;
  turnos: number;
  /** Bônus de produção de quem entrou tarde no round; desliga de vez ao alcançar a mediana. */
  bonusTardio: boolean;
  /** Nível da muralha. */
  muralha: number;
  /**
   * Próximo dia do round cujo desgaste ainda não foi aplicado. Os dias contam a partir
   * de 0, de 24 em 24 h desde o início do round; o desgaste do dia d roda quando ele acaba.
   */
  desgasteDia: number;
  /** Último dia do round com ação militar (exercício; depois, ataques), ou null. */
  diaAcaoMilitar: number | null;
  /** Exercícios feitos no dia `exerciciosDia` (o limite por dia vem do config). */
  exercicios: { dia: number; quantidade: number } | null;
  /** Taxa de imposto escolhida pelo jogador; ausente, vale a taxa padrão do config. */
  taxa?: number;
  /**
   * Economia pelo relógio: partes de unidade ainda não perdidas por turno de falta (tropas que desertam e obras que
   * fecham aos poucos), por chave ("obras", "tropa:infantaria"...). Assim 72 turnos de uma vez ou em várias leituras
   * dão o mesmo resultado.
   */
  fracoes?: Record<string, number>;
  /** Economia pelo relógio: até onde (ms desde a época Unix) a produção já foi calculada. Ausente no modo antigo. */
  economiaEm?: number;
}

/** Dados do round que a regra precisa, além do próprio império. */
export interface Contexto {
  /** Horas desde que o império entrou no round. */
  horasDesdeEntrada: number;
  /** Mediana de províncias dos impérios ativos no round. */
  medianaProvincias: number;
  /** Dia atual do round (0 no primeiro dia). */
  diaDoRound: number;
  /** Se o império está sob sabotagem (produção cortada em `espionagem.sabotagem.corte_producao`). */
  sabotado?: boolean;
  /** Estratagema "celeiros cheios" ativo (manutenção de comida das tropas menor). */
  celeirosCheios?: boolean;
  /** Clima do dia (chave de `clima_do_dia.climas`); ausente, sem efeito de clima. */
  clima?: string | null;
}

/** Dia do round (0 no primeiro dia) para um instante dado em horas desde o início. */
export function diaDoRound(horasDesdeInicioRound: number): number {
  return Math.floor(horasDesdeInicioRound / 24);
}

export function clonar(e: EstadoImperio): EstadoImperio {
  return {
    ...e,
    recursos: { ...e.recursos },
    construcoes: { ...e.construcoes },
    tropas: { ...e.tropas },
    exercicios: e.exercicios && { ...e.exercicios },
    fracoes: e.fracoes && { ...e.fracoes },
  };
}
