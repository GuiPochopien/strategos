/**
 * Sorteio reproduzível: a mesma semente dá a mesma sequência de números.
 *
 * As batalhas guardam a semente; com ela e os estados registrados, o resultado
 * pode ser recalculado (para investigar reclamações e trapaças).
 */

export interface Sorteio {
  /** Número uniforme em [0, 1). */
  uniforme(): number;
  /** Número com distribuição normal de média 0 e o desvio dado. */
  normal(desvio: number): number;
}

/** Sorteio pela semente (inteiro de 32 bits sem sinal). Gerador mulberry32 e Box-Muller. */
export function criarSorteio(semente: number): Sorteio {
  if (!Number.isInteger(semente) || semente < 0 || semente > 0xffffffff) {
    throw new Error("a semente deve ser um inteiro de 32 bits sem sinal");
  }
  let a = semente;
  const uniforme = () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  return {
    uniforme,
    normal(desvio) {
      // 1 - u evita log(0)
      const u1 = 1 - uniforme();
      const u2 = uniforme();
      return desvio * Math.sqrt(-2 * Math.log(u1)) * Math.cos(2 * Math.PI * u2);
    },
  };
}

/** Sorteio sem ruído (normal sempre 0): usado nas prévias e nos testes contra o simulador. */
export const SORTEIO_NEUTRO: Sorteio = { uniforme: () => 0.5, normal: () => 0 };

/** Semente nova para uma batalha. */
export function novaSemente(): number {
  return crypto.getRandomValues(new Uint32Array(1))[0];
}
