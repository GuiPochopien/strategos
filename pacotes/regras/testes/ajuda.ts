import { BLOCOS_SO_EM_ROUND_NOVO, carregarConfig, type Config } from "../src/config.ts";

const RAIZ = new URL("../../../", import.meta.url);

export function lerJson(caminhoDaRaiz: string): unknown {
  return JSON.parse(Deno.readTextFileSync(new URL(caminhoDaRaiz, RAIZ)));
}

/**
 * O game_config.json com os números inteiros desligados (o simulador usa frações); os testes dos inteiros
 * ligam de novo (`configInteiros`).
 */
export function configJson(): Record<string, unknown> {
  const json = jsonModoAntigo() as Record<string, Record<string, Record<string, unknown>>>;
  // o simulador não tem requisitos de formação (decisão 31): os testes que comparam com ele os desligam
  for (const f of Object.values(json.formacoes)) if (typeof f === "object") delete f.requisitos;
  for (const civ of Object.values(json.civilizacoes)) {
    for (const f of Object.values((civ.formacao ?? {}) as Record<string, Record<string, unknown>>)) delete f.requisitos;
  }
  // o simulador tem as formações gerais (decisão 34 as desliga no jogo)
  (json.combate as Record<string, unknown>).formacoes_gerais = true;
  // o Domínio com os pesos do simulador (decisão 48 mudou os do jogo), lidos de simulador/regras_v03.json
  const sim = JSON.parse(Deno.readTextFileSync(new URL("../../../simulador/regras_v03.json", import.meta.url)));
  (json.ranking as Record<string, unknown>).dominio = {
    provincias: sim.w_P,
    riqueza_bruta: sim.w_riq,
    forca_exercito: sim.w_forca,
    prestigio: 1,
  };
  return { ...json, numeros_inteiros: false };
}

/** O config como no jogo: recursos inteiros, arredondados para baixo. */
export function configInteiros(): Config {
  return carregarConfig({ ...configJson(), numeros_inteiros: true });
}

/**
 * O game_config.json sem os blocos das decisões 39 a 42 (economia pelo relógio, energia, combate novo e engano): é o
 * config de um round criado antes delas. Os testes das outras partes usam o modo antigo; os do modo novo usam
 * `configRelogio()`. O tutorial volta a ter o passo de governar e os 2 turnos do explorar, como era.
 */
export function jsonModoAntigo(): Record<string, unknown> {
  const json = lerJson("game_config.json") as Record<string, unknown>;
  for (const b of BLOCOS_SO_EM_ROUND_NOVO) delete json[b];
  const tutorial = json.tutorial as Record<string, unknown>[];
  const explorar = tutorial.findIndex((p) => p.passo === "explorar");
  tutorial[explorar] = { ...tutorial[explorar], recompensa: { turnos: 2 } };
  tutorial.splice(explorar + 1, 0, { etapa: 1, passo: "governar_em_lote_5", recompensa: {} });
  return json;
}

/** O game_config.json como está: a economia pelo relógio e a energia (decisões 39 a 42). */
export function configRelogio(): Config {
  return carregarConfig(lerJson("game_config.json"));
}

/** O config do jogo no modo antigo, com os requisitos de formação e os números inteiros. */
export function configJogo(): Config {
  return carregarConfig(jsonModoAntigo());
}

/** O config do jogo com as formações gerais ligadas, para os testes das regras delas (a decisão 34 as desliga). */
export function configJogoComFormacoesGerais(): Config {
  const json = jsonModoAntigo() as Record<string, Record<string, unknown>>;
  return carregarConfig({ ...json, combate: { ...json.combate, formacoes_gerais: true } });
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
  // o simulador espiona qualquer um (o alcance dos espiões é decisão do dono)
  (json.espionagem as Record<string, unknown>).so_no_alcance = false;
  return carregarConfig(json);
}

/** Compara números com tolerância relativa (os cálculos usam ponto flutuante, como o simulador). */
export function quase(real: number, esperado: number, rotulo = "", tol = 1e-9): void {
  const escala = Math.max(1, Math.abs(esperado));
  if (!(Math.abs(real - esperado) <= tol * escala)) {
    throw new Error(`${rotulo}: esperado ${esperado}, obtido ${real}`);
  }
}
