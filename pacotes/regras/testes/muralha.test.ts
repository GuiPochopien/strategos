/**
 * Regras da muralha que não existem no simulador (decididas pelo dono do projeto): níveis
 * acima de 15 valem metade, manutenção em pedra por turno, derrota e cerco derrubando níveis.
 */
import { assert, assertEquals } from "@std/assert";
import {
  bonusMuralha,
  niveisDerrubadosPeloCerco,
  type PedidoAtaque,
  prepararAtaque,
  resolverBatalha,
  type SituacaoAtaque,
} from "../src/combate.ts";
import { gastarTurnos, manutencao, producaoTurno } from "../src/economia.ts";
import type { Contexto, EstadoImperio } from "../src/estado.ts";
import { SORTEIO_NEUTRO } from "../src/sorteio.ts";
import { config, quase } from "./ajuda.ts";

const c = config();
const CTX: Contexto = { horasDesdeEntrada: 120, medianaProvincias: 100, diaDoRound: 5 };

function imperio(civilizacao: string, extra: Partial<EstadoImperio> = {}): EstadoImperio {
  return {
    civilizacao,
    terreno: "floresta",
    provincias: 100,
    provinciasMax: 100,
    recursos: { ouro: 20000, comida: 5000, pedra: 1000, ferro: 1000 },
    populacao: 2000,
    moral: 80,
    prestigio: 100,
    construcoes: { mercado: 30, fazenda: 20, mina: 10, casa: 10 },
    tropas: { infantaria: 200, lanceiros: 100, arqueiros: 100, cavalaria: 50, cerco: 0, espioes: 20 },
    turnos: 50,
    bonusTardio: false,
    muralha: 10,
    desgasteDia: 5,
    diaAcaoMilitar: null,
    exercicios: null,
    ...extra,
  };
}

const SITUACAO: SituacaoAtaque = {
  formacaoDefesa: null,
  atacanteEspionouAlvo: true,
  defensorEspionouAtacante: false,
  horasDesdeAtaqueAoDefensor: null,
  horasDesdeInvasaoAoAlvo: null,
  ataquesSofridosHoje: 0,
  atacanteProtegido: false,
  atacanteEmTregua: false,
  defensorProtegido: false,
  defensorEmTregua: false,
  elo: { atacante: { elo: 1200, batalhas: 0 }, defensor: { elo: 1200, batalhas: 0 } },
};

function atacar(atacante: EstadoImperio, defensor: EstadoImperio, tropas: Record<string, number>) {
  const pedido: PedidoAtaque = { tipo: "saque", tropas, formacao: null };
  const p = prepararAtaque(c, atacante, CTX, defensor, SITUACAO, pedido);
  if (!p.ok) throw new Error(p.mensagem);
  return resolverBatalha(c, p, CTX, defensor, SITUACAO, pedido, SORTEIO_NEUTRO);
}

Deno.test("muralha: níveis acima de 15 valem metade", () => {
  quase(bonusMuralha(c, 0), 0);
  quase(bonusMuralha(c, 10), 0.2);
  quase(bonusMuralha(c, 15), 0.3);
  quase(bonusMuralha(c, 20), 0.35);
  quase(bonusMuralha(c, 25), 0.4); // Bizâncio
});

Deno.test("muralha: manutenção em pedra = nível × províncias × 0,02 por turno", () => {
  const e = imperio("roma", { muralha: 10, provincias: 100 });
  quase(manutencao(c, e).muralha.pedra, 20);
  const sem = producaoTurno(c, { ...e, muralha: 0 }, CTX).liquida.pedra;
  quase(producaoTurno(c, e, CTX).liquida.pedra, sem - 20);
});

Deno.test("muralha: sem pedra para a manutenção, cai 1 nível por turno e a pedra fica em zero", () => {
  // Pedra produzida por turno sem muralha: 10 minas × 5 × eficiência + 30 províncias livres ≈ 77; a manutenção
  // de 50 níveis × 100 províncias × 0,02 = 100 passa disso.
  const e = imperio("roma", { muralha: 50, recursos: { ouro: 20000, comida: 5000, pedra: 0, ferro: 1000 } });
  const depois = gastarTurnos(c, e, CTX, 3);
  assertEquals(depois.recursos.pedra, 0);
  assertEquals(depois.muralha, 47);
  // com pedra guardada, a manutenção sai dela e a muralha fica
  const rico = gastarTurnos(c, { ...e, recursos: { ...e.recursos, pedra: 5000 } }, CTX, 3);
  assertEquals(rico.muralha, 50);
  assert(rico.recursos.pedra < 5000);
});

Deno.test("muralha: cerco derruba níveis antes da batalha (Mongóis com penalidade no cerco)", () => {
  // cerco: ataque 2 × 4 contra muralha = 8 pontos por unidade; 40 pontos por nível
  assertEquals(niveisDerrubadosPeloCerco(c, "roma", { cerco: 10 }, 10), 2);
  assertEquals(niveisDerrubadosPeloCerco(c, "roma", { cerco: 4, infantaria: 500 }, 10), 0);
  assertEquals(niveisDerrubadosPeloCerco(c, "roma", { cerco: 100 }, 3), 3); // não passa da muralha
  assertEquals(niveisDerrubadosPeloCerco(c, "mongois", { cerco: 10 }, 10), 1); // 80 × 0,8 = 64 pontos

  const a = imperio("roma", { tropas: { infantaria: 200, cerco: 25 } });
  const r = atacar(a, imperio("egito", { muralha: 10 }), { infantaria: 200, cerco: 25 });
  assertEquals(r.relatorio.muralha.antes, 10);
  assertEquals(r.relatorio.muralha.derrubadaCerco, 5);
  assertEquals(r.defensor.muralha, 5 - r.relatorio.muralha.perdidaDerrota);
});

Deno.test("muralha: o defensor derrotado perde 1 nível; vencendo, não perde", () => {
  const forte = imperio("roma", { tropas: { infantaria: 3000, arqueiros: 2000 }, populacao: 20000 });
  const v = atacar(forte, imperio("egito", { muralha: 6 }), { infantaria: 3000, arqueiros: 2000 });
  assert(v.relatorio.atacanteVenceu);
  assertEquals(v.relatorio.muralha, { antes: 6, derrubadaCerco: 0, perdidaDerrota: 1, depois: 5 });
  assertEquals(v.defensor.muralha, 5);

  const fraco = imperio("roma", { tropas: { infantaria: 10 } });
  const d = atacar(fraco, imperio("egito", { muralha: 6 }), { infantaria: 10 });
  assert(!d.relatorio.atacanteVenceu);
  assertEquals(d.defensor.muralha, 6);
});

Deno.test("saque leva a mesma fração de ouro, comida, pedra e ferro", () => {
  const forte = imperio("roma", { tropas: { infantaria: 3000, arqueiros: 2000 }, populacao: 20000 });
  const alvo = imperio("egito", { recursos: { ouro: 1000, comida: 2000, pedra: 4000, ferro: 800 } });
  const r = atacar(forte, alvo, { infantaria: 3000, arqueiros: 2000 });
  assert(r.relatorio.atacanteVenceu);
  const g = r.relatorio.ganhos;
  assert(g.pedra > 0 && g.ferro > 0);
  quase(g.pedra / 4000, g.ouro / 1000);
  quase(g.ferro / 800, g.comida / 2000);
  quase(r.defensor.recursos.pedra, 4000 - g.pedra);
});
