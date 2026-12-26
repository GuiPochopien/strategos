import { assert, assertEquals } from "@std/assert";
import {
  horasParaEntrar,
  normalizarSigla,
  podeExpulsar,
  podeNaAlianca,
  validarNomeAlianca,
  validarSigla,
  validarTextoAlianca,
} from "../src/aliancas.ts";
import { carregarConfig } from "../src/config.ts";
import { configJogo, lerJson } from "./ajuda.ts";

const c = configJogo();

Deno.test("alianças: nome, sigla e textos nos limites do config", () => {
  assertEquals(validarNomeAlianca(c, "  Legião do Norte "), null);
  assert(validarNomeAlianca(c, "ab"));
  assert(validarNomeAlianca(c, "x".repeat(c.aliancas.nomeLetras.max + 1)));
  assertEquals(normalizarSigla(" leg "), "LEG");
  assertEquals(validarSigla(c, "leg"), null);
  assert(validarSigla(c, "L"));
  assert(validarSigla(c, "LEGIO"));
  assert(validarSigla(c, "LE")); // só 3
  assert(validarSigla(c, "LÉG"));
  assertEquals(validarTextoAlianca(c, "", true), null);
  assert(validarTextoAlianca(c, "   ", false));
  assert(validarTextoAlianca(c, "x".repeat(c.aliancas.textoMax + 1), true));
});

Deno.test("alianças: o que cada cargo pode fazer", () => {
  assert(podeNaAlianca(c, "lider", "dissolver"));
  assert(!podeNaAlianca(c, "conselheiro", "dissolver"));
  assert(podeNaAlianca(c, "conselheiro", "convidar"));
  assert(!podeNaAlianca(c, "membro", "convidar"));
  assert(podeNaAlianca(c, "membro", "mural"));
  // o conselheiro só expulsa membros; o líder, qualquer um abaixo dele
  assert(podeExpulsar(c, "lider", "conselheiro"));
  assert(podeExpulsar(c, "conselheiro", "membro"));
  assert(!podeExpulsar(c, "conselheiro", "conselheiro"));
  assert(!podeExpulsar(c, "membro", "membro"));
});

Deno.test("alianças: espera para entrar em outra depois de sair", () => {
  const h = 3_600_000;
  assertEquals(horasParaEntrar(c, null, 0), 0);
  assertEquals(horasParaEntrar(c, 0, c.aliancas.esperaHorasAoSair * h), 0);
  assertEquals(horasParaEntrar(c, 0, h), c.aliancas.esperaHorasAoSair - 1);
});

Deno.test("alianças: config com cargo desconhecido é recusado", () => {
  const json = lerJson("game_config.json") as Record<string, Record<string, Record<string, unknown>>>;
  json.aliancas.permissoes.mural = ["rei"];
  let erro = "";
  try {
    carregarConfig(json);
  } catch (e) {
    erro = String(e);
  }
  assert(erro.includes("aliancas.permissoes.mural"), erro);
});
