import { assertEquals, assertThrows } from "@std/assert";
import { acumularTurnos, msAteProximoTurno, turnosPerdidos } from "../src/turnos.ts";
import { config } from "./ajuda.ts";

const c = config();
const MIN = 60_000;
const H = 60 * MIN;
const T0 = Date.UTC(2026, 11, 17, 12, 0, 0);

Deno.test("3 turnos por hora", () => {
  assertEquals(acumularTurnos(c, { turnos: 0, calculadosEm: T0 }, T0 + H), { turnos: 3, calculadosEm: T0 + H });
});

Deno.test("sobra de tempo não se perde entre acessos", () => {
  // 25 min rende 1 turno e sobram 5 min; mais 15 min completa o segundo turno.
  const a = acumularTurnos(c, { turnos: 10, calculadosEm: T0 }, T0 + 25 * MIN);
  assertEquals(a, { turnos: 11, calculadosEm: T0 + 20 * MIN });
  const b = acumularTurnos(c, a, T0 + 40 * MIN);
  assertEquals(b, { turnos: 12, calculadosEm: T0 + 40 * MIN });
});

Deno.test("acessos frequentes rendem o mesmo que um acesso só", () => {
  let r = { turnos: 0, calculadosEm: T0 };
  for (let m = 7; m <= 10 * 60; m += 7) r = acumularTurnos(c, r, T0 + m * MIN);
  r = acumularTurnos(c, r, T0 + 10 * H);
  assertEquals(r.turnos, acumularTurnos(c, { turnos: 0, calculadosEm: T0 }, T0 + 10 * H).turnos);
});

Deno.test("máximo de 108 acumulados", () => {
  assertEquals(acumularTurnos(c, { turnos: 100, calculadosEm: T0 }, T0 + 3 * H), {
    turnos: 108,
    calculadosEm: T0 + 3 * H,
  });
  assertEquals(acumularTurnos(c, { turnos: 0, calculadosEm: T0 }, T0 + 30 * 24 * H).turnos, 108);
  // depois de bater no máximo, a sobra foi descartada: gastar e voltar 10 min depois não rende turno
  const r = acumularTurnos(c, { turnos: 100, calculadosEm: T0 + 5 * MIN }, T0 + 3 * H);
  assertEquals(acumularTurnos(c, { ...r, turnos: 50 }, T0 + 3 * H + 10 * MIN).turnos, 50);
});

Deno.test("entrada tardia acima do máximo não perde turnos nem ganha novos", () => {
  assertEquals(acumularTurnos(c, { turnos: 250, calculadosEm: T0 }, T0 + 5 * H), {
    turnos: 250,
    calculadosEm: T0 + 5 * H,
  });
});

Deno.test("relógio para trás não muda nada", () => {
  assertEquals(acumularTurnos(c, { turnos: 5, calculadosEm: T0 }, T0 - H), { turnos: 5, calculadosEm: T0 });
});

Deno.test("turnos inválidos são recusados", () => {
  assertThrows(() => acumularTurnos(c, { turnos: -1, calculadosEm: T0 }, T0));
  assertThrows(() => acumularTurnos(c, { turnos: 1.5, calculadosEm: T0 }, T0));
});

Deno.test("tempo até o próximo turno", () => {
  assertEquals(msAteProximoTurno(c, { turnos: 0, calculadosEm: T0 }, T0 + 25 * MIN), 15 * MIN);
  assertEquals(msAteProximoTurno(c, { turnos: 108, calculadosEm: T0 }, T0), null);
});

Deno.test("turnos perdidos: só o que passou do máximo", () => {
  const max = c.turnos.maximoAcumulado;
  const hora = 3_600_000;
  // sem bater no máximo, nada se perde
  assertEquals(turnosPerdidos(c, { turnos: 0, calculadosEm: 0 }, 2 * hora), 0);
  // a 2 turnos do máximo, 10 horas renderiam 10 × por_hora: perde o resto
  const rendidos = 10 * c.turnos.porHora;
  assertEquals(turnosPerdidos(c, { turnos: max - 2, calculadosEm: 0 }, 10 * hora), rendidos - 2);
  // já no máximo: tudo o que o relógio rendeu se perde
  assertEquals(turnosPerdidos(c, { turnos: max, calculadosEm: 0 }, 10 * hora), rendidos);
});
