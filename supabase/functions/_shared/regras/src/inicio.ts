/**
 * Criação de um império novo a partir do config: estado inicial, bônus de
 * civilização (ex.: moral de Esparta) e entrada tardia (mais turnos e ouro por
 * dia passado desde o início do round, bônus de produção, dia limite para entrar).
 */
import { civ, type Config } from "./config.ts";
import { diaDoRound, type EstadoImperio } from "./estado.ts";

export interface PedidoNovoImperio {
  civilizacao: string;
  terreno: string;
  /** Horas desde o início do round. */
  horasDesdeInicioRound: number;
  /** Duração do round em dias (a economia pelo relógio aceita entrada até uma fração dela). */
  diasDoRound?: number;
}

export type ResultadoNovoImperio =
  | { ok: true; estado: EstadoImperio; elo: number; protecaoHoras: number; diasPassados: number }
  | { ok: false; motivo: "civilizacao_desconhecida" | "terreno_desconhecido" | "entrada_encerrada"; mensagem: string };

export function criarImperio(config: Config, pedido: PedidoNovoImperio): ResultadoNovoImperio {
  if (!(pedido.civilizacao in config.civilizacoes)) {
    return {
      ok: false,
      motivo: "civilizacao_desconhecida",
      mensagem: `civilização desconhecida: ${pedido.civilizacao}`,
    };
  }
  if (!config.terrenos.includes(pedido.terreno)) {
    return { ok: false, motivo: "terreno_desconhecido", mensagem: `terreno desconhecido: ${pedido.terreno}` };
  }
  const dias = Math.max(0, diaDoRound(pedido.horasDesdeInicioRound));
  const tardia = config.entradaTardia;
  const limite = diaLimiteEntrada(config, pedido.diasDoRound);
  if (dias > limite) {
    return { ok: false, motivo: "entrada_encerrada", mensagem: `só é possível entrar até o dia ${limite}` };
  }
  // economia pelo relógio (decisão 39): quem entra tarde começa como no dia 0, sem bônus, turnos ou ouro extra
  const extra = config.economiaRelogio ? 0 : dias;

  const ini = config.inicio;
  const bonusMoral = civ(config, pedido.civilizacao).valores["moral"] ?? 0;
  const tropas: Record<string, number> = {};
  for (const [tipo, q] of Object.entries(ini.tropas)) if (q > 0) tropas[tipo] = q;

  const estado: EstadoImperio = {
    civilizacao: pedido.civilizacao,
    terreno: pedido.terreno,
    provincias: ini.provincias,
    provinciasMax: ini.provincias,
    recursos: { ...ini.recursos, ouro: ini.recursos.ouro + tardia.ouroPorDia * extra },
    populacao: ini.populacao,
    moral: Math.min(config.moral.maximo, ini.moral + bonusMoral),
    prestigio: ini.prestigio,
    construcoes: {},
    tropas,
    turnos: extra > 0
      ? Math.min(tardia.turnosMax, config.turnos.iniciais + tardia.turnosPorDia * extra)
      : config.turnos.iniciais,
    bonusTardio: extra > 0,
    muralha: 0,
    // Como no simulador: o desgaste de um dia só vale para quem já estava no round quando ele começou.
    desgasteDia: Math.max(0, Math.ceil(pedido.horasDesdeInicioRound / 24)),
    diaAcaoMilitar: null,
    exercicios: null,
  };
  return { ok: true, estado, elo: config.elo.inicial, protecaoHoras: ini.protecaoHoras, diasPassados: dias };
}

/** Último dia do round em que se pode entrar: no modo novo, uma fração da duração do round; no antigo, o do config. */
export function diaLimiteEntrada(config: Config, diasDoRound?: number): number {
  const ec = config.economiaRelogio;
  if (ec && diasDoRound !== undefined) return Math.floor(diasDoRound * ec.entradaAteFracaoDoRound);
  return config.entradaTardia.diaLimite;
}
