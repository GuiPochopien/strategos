/**
 * Turnos pelo relógio: o servidor guarda quantos turnos o império tinha e quando
 * foram calculados. A cada acesso, soma os turnos que o tempo rendeu desde então.
 *
 * Turnos são inteiros. A sobra de tempo (menos de um turno) não se perde: o relógio
 * só avança pelos intervalos já convertidos em turno. Ao bater no máximo, a sobra
 * é descartada, porque turnos acima do máximo não acumulam.
 *
 * Quem entra tarde pode começar acima do máximo (ver entrada_tardia): nesse caso
 * não ganha novos turnos até gastar abaixo do máximo, mas também não perde os que tem.
 */
import type { Config } from "./config.ts";

export interface RelogioTurnos {
  turnos: number;
  /** Instante (milissegundos desde a época Unix) até onde o tempo já virou turno. */
  calculadosEm: number;
}

const MS_POR_HORA = 3_600_000;

export function msPorTurno(config: Config): number {
  return MS_POR_HORA / config.turnos.porHora;
}

export function acumularTurnos(config: Config, relogio: RelogioTurnos, agora: number): RelogioTurnos {
  const { turnos, calculadosEm } = relogio;
  if (!Number.isInteger(turnos) || turnos < 0) throw new Error(`turnos inválidos: ${turnos}`);
  if (agora <= calculadosEm) return { turnos, calculadosEm };

  const maximo = config.turnos.maximoAcumulado;
  if (turnos >= maximo) return { turnos, calculadosEm: agora };

  const intervalo = msPorTurno(config);
  const ganhos = Math.floor((agora - calculadosEm) / intervalo);
  if (turnos + ganhos >= maximo) return { turnos: maximo, calculadosEm: agora };
  return { turnos: turnos + ganhos, calculadosEm: calculadosEm + ganhos * intervalo };
}

/** Milissegundos até o próximo turno, ou null se o império está no máximo. */
export function msAteProximoTurno(config: Config, relogio: RelogioTurnos, agora: number): number | null {
  const atual = acumularTurnos(config, relogio, agora);
  if (atual.turnos >= config.turnos.maximoAcumulado) return null;
  return atual.calculadosEm + msPorTurno(config) - Math.max(agora, atual.calculadosEm);
}

/**
 * Turnos que o relógio teria rendido desde `relogio` e se perderam por o império estar no
 * máximo (para o relatório de ausência: "você perdeu N turnos").
 */
export function turnosPerdidos(config: Config, relogio: RelogioTurnos, agora: number): number {
  if (agora <= relogio.calculadosEm) return 0;
  const rendidos = Math.floor((agora - relogio.calculadosEm) / msPorTurno(config));
  const ganhos = acumularTurnos(config, relogio, agora).turnos - relogio.turnos;
  return Math.max(0, rendidos - ganhos);
}
