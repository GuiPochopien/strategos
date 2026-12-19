/** Valores gerados pelo simulador (ferramentas/gerar_referencia.py). */
import type { Recursos } from "../src/config.ts";
import type { Contexto, EstadoImperio } from "../src/estado.ts";
import type { Elo, PedidoAtaque, SituacaoAtaque } from "../src/combate.ts";
import { lerJson, quase } from "./ajuda.ts";

export interface Referencia {
  explorar: { provinciasMax: number; custo: number }[];
  eficiencia: { provincias: number; eficiencia: number }[];
  capacidade: { civilizacao: string; provincias: number; casas: number; capacidade: number }[];
  producao: { estado: EstadoImperio; contexto: Contexto; esperado: Recursos; bonusTardioDepois: boolean }[];
  governar: { estado: EstadoImperio; contexto: Contexto; n: number; esperado: EstadoImperio }[];
  riqueza: {
    estado: EstadoImperio;
    riquezaSimulador: number;
    pedraMinas: number;
    forcaBruta: number;
    dominioSimulador: number;
  }[];
  sequencias: {
    estado: EstadoImperio;
    contexto: Contexto;
    passos: { acao: string; tipo: string | null; n: number; esperado: EstadoImperio }[];
  }[];
  militar: {
    estado: EstadoImperio;
    medianaProvincias: number;
    passos: {
      dia: number;
      horas: number;
      acao: string;
      tipo: string | null;
      n: number | null;
      esperado: EstadoImperio;
    }[];
  }[];
  batalhas: CasoBatalha[];
  espionagem: CasoEspionagem[];
  tregua: { estado: EstadoImperio; ouro: number; comida: number }[];
}

export interface CasoBatalha {
  atacante: EstadoImperio;
  defensor: EstadoImperio;
  contexto: Contexto;
  pedido: PedidoAtaque;
  situacao: SituacaoAtaque;
  esperado: {
    atacante: EstadoImperio;
    defensor: EstadoImperio;
    razao: number;
    venceu: boolean;
    elo: { atacante: Elo; defensor: Elo };
  };
}

export interface CasoEspionagem {
  espiao: EstadoImperio;
  alvo: EstadoImperio;
  formacaoDefesa: string | null;
  sorteio: number[];
  contexto: Contexto;
  esperado: {
    espiao: EstadoImperio;
    chance: number;
    sucesso: boolean;
    forcaDefesa: number | null;
    composicao: Record<string, number> | null;
    formacaoVista: string | null;
  };
}

export const REF = lerJson("pacotes/regras/testes/referencia/economia.json") as Referencia;

/** Confere todos os campos numéricos e os demais campos de um estado. */
export function conferirEstado(real: EstadoImperio, esperado: EstadoImperio, rotulo: string): void {
  for (const k of ["provincias", "provinciasMax", "populacao", "moral", "prestigio", "turnos", "muralha"] as const) {
    quase(real[k], esperado[k], `${rotulo} ${k}`);
  }
  for (const [k, v] of Object.entries(esperado.recursos)) {
    quase(real.recursos[k as keyof Recursos], v, `${rotulo} ${k}`);
  }
  for (const [k, v] of Object.entries(esperado.construcoes)) quase(real.construcoes[k] ?? 0, v, `${rotulo} ${k}`);
  for (const [k, v] of Object.entries(esperado.tropas)) quase(real.tropas[k] ?? 0, v, `${rotulo} ${k}`);
  if (real.bonusTardio !== esperado.bonusTardio) throw new Error(`${rotulo} bonusTardio`);
  if (real.desgasteDia !== esperado.desgasteDia) throw new Error(`${rotulo} desgasteDia`);
  if (real.diaAcaoMilitar !== esperado.diaAcaoMilitar) throw new Error(`${rotulo} diaAcaoMilitar`);
  if (JSON.stringify(real.exercicios) !== JSON.stringify(esperado.exercicios)) throw new Error(`${rotulo} exercicios`);
  if (real.civilizacao !== esperado.civilizacao || real.terreno !== esperado.terreno) {
    throw new Error(`${rotulo} civ/terreno`);
  }
}
