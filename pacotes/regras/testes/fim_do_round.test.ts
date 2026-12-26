import { assertEquals } from "@std/assert";
import { medalhasDoRound } from "../src/fim_do_round.ts";
import { configJogo } from "./ajuda.ts";

const c = configJogo();

Deno.test("fim do round: medalhas aos primeiros, só com valor acima de zero", () => {
  const m = medalhasDoRound(c, {
    dominio: [
      { id: "1", posicao: 1, valor: 900 },
      { id: "2", posicao: 2, valor: 800 },
      { id: "3", posicao: 3, valor: 700 },
      { id: "4", posicao: 4, valor: 600 },
    ],
    conquista: [{ id: "2", posicao: 1, valor: 0 }],
    saque: [{ id: "3", posicao: 1, valor: 50 }],
  });
  assertEquals(m.map((x) => [x.ranking, x.id, x.medalha]), [
    ["dominio", "1", c.fimDoRound.medalhas[0]],
    ["dominio", "2", c.fimDoRound.medalhas[1]],
    ["dominio", "3", c.fimDoRound.medalhas[2]],
    ["saque", "3", c.fimDoRound.medalhas[0]],
  ]);
  assertEquals(m[0].titulo, c.fimDoRound.titulos.dominio);
});
