/**
 * Desgaste diário: prestígio cai uma fração por dia, a muralha perde um nível a cada
 * N dias e a moral cai em quem passa tempo sem ação militar.
 *
 * Roda nas viradas de dia do round (24 h desde o início), como no simulador. O servidor
 * não tem tarefa agendada: a cada acesso aplica os dias que acabaram desde a última vez,
 * do mesmo jeito que soma os turnos pelo relógio.
 */
import type { Config } from "./config.ts";
import { clonar, type EstadoImperio } from "./estado.ts";

/** Aplica o desgaste de todos os dias que acabaram antes de `diaAtual`. */
export function aplicarDesgaste(config: Config, estado: EstadoImperio, diaAtual: number): EstadoImperio {
  if (estado.desgasteDia >= diaAtual) return estado;
  const d = config.desgaste;
  const e = clonar(estado);
  for (let dia = estado.desgasteDia; dia < diaAtual; dia++) {
    e.prestigio *= 1 + d.prestigioPorDia;
    if ((dia + 1) % d.muralhaACadaDias === 0) e.muralha = Math.max(0, e.muralha - 1);
    // Como no simulador: perde moral quem não teve ação militar nem neste dia nem no anterior.
    if ((e.diaAcaoMilitar ?? -1) < dia - 1) {
      e.moral = Math.max(config.moral.minimo, e.moral + d.moralPorDiaSemAcaoMilitar);
    }
    // decisão 41: depois do desgaste, quem está abaixo do limite recupera um pouco, sem passar dele
    const r = config.combateNovo?.moralRecupera;
    if (r && e.moral < r.ate) e.moral = Math.min(r.ate, e.moral + r.porDia);
  }
  e.desgasteDia = diaAtual;
  return e;
}
