import { assertEquals, assertThrows } from "@std/assert";
import { carregarConfig, ErroConfig, fatorCiv } from "../src/config.ts";
import { config, configJson } from "./ajuda.ts";

Deno.test("config v0.3 carrega com os valores esperados", () => {
  const c = config();
  assertEquals(c.turnos, { porHora: 3, maximoAcumulado: 108, iniciais: 36 });
  assertEquals(c.eficiencia.divisor, 1500);
  assertEquals(Object.keys(c.construcoes.tipos).sort(), ["casa", "fazenda", "mercado", "mina", "quartel"]);
  assertEquals(c.construcoes.tipos.mina.bonusTerreno, { colina: 1.5, montanha: 1.5 });
  assertEquals(c.terrenos, ["planicie", "floresta", "colina", "montanha"]);
  assertEquals(Object.keys(c.civilizacoes).length, 9);
});

Deno.test("bônus e penalidades de civilização", () => {
  const c = config();
  assertEquals(fatorCiv(c, "cartago", "ouro_mercados"), 1.12);
  assertEquals(fatorCiv(c, "macedonia", "custo_construcoes"), 1.10);
  assertEquals(fatorCiv(c, "roma", "custo_construcoes"), 0.90);
  assertEquals(fatorCiv(c, "roma", "ouro_mercados"), 1);
  assertEquals(c.civilizacoes.china_han.producaoInicial, { fator: 0.9, horas: 72 });
  assertEquals(c.civilizacoes.roma.producaoInicial, null);
  assertEquals(c.civilizacoes.china_han.nome, "China Han");
});

Deno.test("campo ausente gera erro com o caminho", () => {
  const json = configJson();
  delete (json.populacao as Record<string, unknown>).crescimento_por_turno;
  const erro = assertThrows(() => carregarConfig(json), ErroConfig);
  assertEquals(erro.message, "game_config.json: populacao.crescimento_por_turno: campo ausente");
});

Deno.test("tipo errado gera erro", () => {
  const json = configJson();
  (json.explorar as Record<string, unknown>).base = "30";
  assertThrows(() => carregarConfig(json), ErroConfig, "explorar.base: deveria ser um número");
});

Deno.test("valores duplicados precisam concordar", () => {
  const json = configJson();
  (json.populacao as Record<string, unknown>).capacidade_por_casa = 30;
  assertThrows(() => carregarConfig(json), ErroConfig, "populacao.capacidade_por_casa");
});

Deno.test("mesma chave em bônus e penalidade é recusada", () => {
  const json = configJson();
  const roma = (json.civilizacoes as Record<string, Record<string, Record<string, number>>>).roma;
  roma.penalidade.custo_construcoes = 1.05;
  assertThrows(() => carregarConfig(json), ErroConfig, "aparece em bonus e em penalidade");
});
