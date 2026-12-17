import { carregarConfig, type Config } from "../src/config.ts";

const RAIZ = new URL("../../../", import.meta.url);

export function lerJson(caminhoDaRaiz: string): unknown {
  return JSON.parse(Deno.readTextFileSync(new URL(caminhoDaRaiz, RAIZ)));
}

export function configJson(): Record<string, unknown> {
  return lerJson("game_config.json") as Record<string, unknown>;
}

export function config(): Config {
  return carregarConfig(configJson());
}

/** Compara números com tolerância relativa (os cálculos usam ponto flutuante, como o simulador). */
export function quase(real: number, esperado: number, rotulo = "", tol = 1e-9): void {
  const escala = Math.max(1, Math.abs(esperado));
  if (!(Math.abs(real - esperado) <= tol * escala)) {
    throw new Error(`${rotulo}: esperado ${esperado}, obtido ${real}`);
  }
}
