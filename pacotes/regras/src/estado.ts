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
  turnos: number;
  /** Bônus de produção de quem entrou tarde no round; desliga de vez ao alcançar a mediana. */
  bonusTardio: boolean;
}

/** Dados do round que a regra precisa, além do próprio império. */
export interface Contexto {
  /** Horas desde que o império entrou no round. */
  horasDesdeEntrada: number;
  /** Mediana de províncias dos impérios ativos no round. */
  medianaProvincias: number;
}

export function clonar(e: EstadoImperio): EstadoImperio {
  return { ...e, recursos: { ...e.recursos }, construcoes: { ...e.construcoes }, tropas: { ...e.tropas } };
}
