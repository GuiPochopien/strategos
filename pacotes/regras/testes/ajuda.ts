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

/** O config com o terreno próprio de cada império valendo, como no simulador (divergência 25). */
export function configComTerreno(): Config {
  return carregarConfig({ ...configJson(), terreno_proprio: true });
}

/**
 * Config com as regras que não existem no simulador desligadas (decididas pelo dono do projeto: muralha com
 * níveis altos valendo menos, manutenção em pedra, derrota e cerco derrubando níveis; construções que encarecem; saque de pedra e ferro),
 * para os testes que comparam com o simulador.
 */
export function configSimulador(): Config {
  const json = configJson();
  const m = json.muralha as Record<string, unknown>;
  m.bonus_reduzido = { a_partir_do_nivel: 1e9, bonus_por_nivel: 0 };
  m.manutencao_pedra_por_nivel_por_provincia = 0;
  m.derrota_perde_niveis = 0;
  m.cerco_pontos_por_nivel = 1e12;
  const custo = (json.construcoes as Record<string, Record<string, unknown>>).custo;
  custo.crescimento = { ouro_por_construcao: 0, pedra_por_construcao: 0 };
  const ganhos = (json.combate as Record<string, Record<string, Record<string, unknown>>>).ganhos;
  ganhos.saque.recursos = ["ouro", "comida"];
  json.terreno_proprio = true;
  return carregarConfig(json);
}

/** Compara números com tolerância relativa (os cálculos usam ponto flutuante, como o simulador). */
export function quase(real: number, esperado: number, rotulo = "", tol = 1e-9): void {
  const escala = Math.max(1, Math.abs(esperado));
  if (!(Math.abs(real - esperado) <= tol * escala)) {
    throw new Error(`${rotulo}: esperado ${esperado}, obtido ${real}`);
  }
}
