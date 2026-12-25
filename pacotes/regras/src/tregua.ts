/**
 * Trégua: por algumas horas o império não pode ser atacado (nem atacar). Custa ouro
 * pelo tamanho do império e comida pelos soldados; não gasta turnos. Há um limite por
 * dia do round e uma espera depois do fim de cada trégua.
 */
import { soldados } from "./acoes.ts";
import { arredondar, type Config, type Recursos } from "./config.ts";
import { zeroRecursos } from "./economia.ts";
import { clonar, type EstadoImperio } from "./estado.ts";

export interface SituacaoTregua {
  /** Ainda sob a proteção de início (a trégua não faz sentido nem é permitida). */
  protegido: boolean;
  emTregua: boolean;
  /** Horas desde o fim da última trégua, ou null se nunca teve. */
  horasDesdeFimUltima: number | null;
  /** Tréguas começadas no dia atual do round. */
  treguasHoje: number;
}

export type MotivoRecusaTregua =
  | "protegido"
  | "em_tregua"
  | "recarga"
  | "limite_diario"
  | "ouro_insuficiente"
  | "comida_insuficiente";

export type ResultadoTregua =
  | { ok: true; estado: EstadoImperio; custo: Recursos; duracaoHoras: number }
  | { ok: false; motivo: MotivoRecusaTregua; mensagem: string };

export function custoTregua(config: Config, e: EstadoImperio): Recursos {
  const t = config.tregua;
  const custo = zeroRecursos();
  custo.ouro = arredondar(config, t.custoOuroBase + t.custoOuroPorProvincia * e.provincias);
  custo.comida = arredondar(config, t.custoComidaPorSoldado * soldados(e));
  return custo;
}

export function iniciarTregua(config: Config, e: EstadoImperio, s: SituacaoTregua): ResultadoTregua {
  const t = config.tregua;
  const recusa = (motivo: MotivoRecusaTregua, mensagem: string): ResultadoTregua => ({ ok: false, motivo, mensagem });
  if (s.protegido) return recusa("protegido", "durante a proteção de início não há trégua");
  if (s.emTregua) return recusa("em_tregua", "já está em trégua");
  if (s.treguasHoje >= t.usosPorDia) {
    return recusa("limite_diario", `a trégua pode ser usada ${t.usosPorDia} vez(es) por dia`);
  }
  if (s.horasDesdeFimUltima !== null && s.horasDesdeFimUltima < t.recargaHoras) {
    const faltam = Math.ceil(t.recargaHoras - s.horasDesdeFimUltima);
    return recusa("recarga", `nova trégua só ${t.recargaHoras} h depois do fim da anterior (faltam ${faltam} h)`);
  }
  const custo = custoTregua(config, e);
  if (e.recursos.ouro < custo.ouro) {
    return recusa("ouro_insuficiente", `falta ouro: a trégua custa ${Math.ceil(custo.ouro)}`);
  }
  if (e.recursos.comida < custo.comida) {
    return recusa("comida_insuficiente", `falta comida: a trégua custa ${Math.ceil(custo.comida)}`);
  }
  const novo = clonar(e);
  novo.recursos.ouro -= custo.ouro;
  novo.recursos.comida -= custo.comida;
  return { ok: true, estado: novo, custo, duracaoHoras: t.duracaoHoras };
}
