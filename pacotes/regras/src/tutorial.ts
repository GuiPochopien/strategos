/**
 * Tutorial em passos: quando um passo conta como cumprido e o que a recompensa dá.
 *
 * Os passos, a ordem e as recompensas vêm do config (`tutorial`). O servidor resume o histórico
 * de ações do império (`ResumoTutorial`) e as regras dizem quais passos ele já cumpriu.
 * Quem pula o tutorial recebe de uma vez as recompensas que ainda não recebeu.
 */
import {
  type Config,
  type PassoTutorial,
  type RecompensaTutorial,
  RECURSOS,
  type RequisitoTutorial,
} from "./config.ts";
import { provinciasLivres } from "./economia.ts";
import type { EstadoImperio } from "./estado.ts";

/** O que o histórico do império mostra, só com ações aceitas. */
export interface ResumoTutorial {
  /** Tipos de construção já construídos. */
  construidas: string[];
  explorou: boolean;
  /** Maior lote de governar (em turnos). */
  maiorLoteGovernar: number;
  treinou: boolean;
  salvouFormacaoDefesa: boolean;
  espionouTreino: boolean;
  /** Maior número de tipos de tropa enviados juntos num ataque. */
  maiorComposicao: number;
  atacouTreino: boolean;
}

export const RESUMO_VAZIO: ResumoTutorial = {
  construidas: [],
  explorou: false,
  maiorLoteGovernar: 0,
  treinou: false,
  salvouFormacaoDefesa: false,
  espionouTreino: false,
  maiorComposicao: 0,
  atacouTreino: false,
};

export function passoCumprido(requisito: RequisitoTutorial, resumo: ResumoTutorial): boolean {
  switch (requisito.tipo) {
    case "construir":
      return requisito.construcoes.every((c) => resumo.construidas.includes(c));
    case "explorar":
      return resumo.explorou;
    case "governar_lote":
      return resumo.maiorLoteGovernar >= requisito.n;
    case "treinar":
      return resumo.treinou;
    case "formacao_defesa":
      return resumo.salvouFormacaoDefesa;
    case "espionar_treino":
      return resumo.espionouTreino;
    case "composicao":
      // montar uma composição: mandar mais de um tipo de tropa no mesmo ataque
      return resumo.maiorComposicao > 1;
    case "atacar_treino":
      return resumo.atacouTreino;
  }
}

export function passoDoTutorial(config: Config, passo: string): PassoTutorial | undefined {
  return config.tutorial.find((p) => p.passo === passo);
}

/**
 * O passo em que o jogador está: o primeiro, na ordem do config, cuja recompensa ainda não foi recebida.
 * O tutorial segue essa ordem (decisão do dono): um passo só é recebido depois de todos os anteriores.
 */
export function passoAtual(config: Config, recebidos: ReadonlySet<string>): PassoTutorial | undefined {
  return config.tutorial.find((p) => !recebidos.has(p.passo));
}

/**
 * Tutorial obrigatório: a ação pedida vale agora? Com o passo atual por cumprir, só a ação dele (no ataque de
 * "montar composição", também treinar, para ter o segundo tipo de tropa; nos passos de espionar e atacar, também
 * espionar). Com o passo cumprido, só receber a recompensa (e explorar, se faltar província livre para ela). Receber e pular valem sempre (governar,
 * só no passo dele: decisão do dono). Sem passo atual, tudo vale.
 */
export function acaoPermitidaNoTutorial(
  atual: PassoTutorial | undefined,
  cumprido: boolean,
  acao: string,
  tipo?: string,
): boolean {
  if (!atual || acao === "tutorial" || acao === "pular_tutorial") return true;
  // cumprido: só receber; explorar também, para a construção da recompensa ter província livre
  if (cumprido) return acao === "explorar";
  const r = atual.requisito;
  switch (r.tipo) {
    case "construir":
      return acao === "construir" && tipo !== undefined && r.construcoes.includes(tipo);
    case "governar_lote":
      return acao === "governar";
    case "explorar":
      return acao === "explorar";
    case "treinar":
      return acao === "treinar";
    case "formacao_defesa":
      // salvar uma predefinição de defesa (que passa a defender) ou escolher a que defende
      return acao === "formacao_defesa" || acao === "predefinicao";
    case "espionar_treino":
      return acao === "espionar";
    // dispensar: com o limite do exército pela população (economia pelo relógio), as 50 infantarias da recompensa
    // enchem o exército, e só dispensando algumas cabe o segundo tipo de tropa da composição
    case "composicao":
      return ["atacar", "espionar", "treinar", "predefinicao", "dispensar"].includes(acao);
    case "atacar_treino":
      return ["atacar", "espionar", "predefinicao", "dispensar"].includes(acao);
  }
}

export function somarRecompensas(recompensas: RecompensaTutorial[]): RecompensaTutorial {
  const total: RecompensaTutorial = { recursos: {}, turnos: 0, tropas: {}, construcoes: {}, estratagemas: 0 };
  const somar = (alvo: Record<string, number>, mais: Record<string, number | undefined>) => {
    for (const [k, v] of Object.entries(mais)) alvo[k] = (alvo[k] ?? 0) + (v ?? 0);
  };
  for (const r of recompensas) {
    somar(total.recursos, r.recursos);
    somar(total.tropas, r.tropas);
    somar(total.construcoes, r.construcoes);
    total.turnos += r.turnos;
    total.estratagemas += r.estratagemas;
  }
  return total;
}

export type ResultadoRecompensa =
  | { ok: true; estado: EstadoImperio; estratagemas: number }
  | { ok: false; motivo: "sem_provincia_livre"; mensagem: string };

/**
 * Aplica a recompensa ao estado. Os turnos param no máximo acumulado; uma construção de
 * presente ocupa uma província livre como qualquer outra (sem província livre, recusa).
 * Estratagemas ficam fora do estado das regras: o servidor guarda a contagem à parte.
 */
export function aplicarRecompensa(
  config: Config,
  estado: EstadoImperio,
  recompensa: RecompensaTutorial,
): ResultadoRecompensa {
  const novas = Object.values(recompensa.construcoes).reduce((a, b) => a + b, 0);
  if (novas > provinciasLivres(estado)) {
    return {
      ok: false,
      motivo: "sem_provincia_livre",
      mensagem: `a recompensa traz ${novas} construção(ões) e não há províncias livres: explore primeiro`,
    };
  }
  const recursos = { ...estado.recursos };
  for (const r of RECURSOS) recursos[r] += recompensa.recursos[r] ?? 0;
  const tropas = { ...estado.tropas };
  for (const [t, q] of Object.entries(recompensa.tropas)) tropas[t] = (tropas[t] ?? 0) + q;
  const construcoes = { ...estado.construcoes };
  for (const [c, q] of Object.entries(recompensa.construcoes)) construcoes[c] = (construcoes[c] ?? 0) + q;
  const max = config.turnos.maximoAcumulado;
  const turnos = Math.max(estado.turnos, Math.min(max, estado.turnos + recompensa.turnos));
  return {
    ok: true,
    estado: { ...estado, recursos, tropas, construcoes, turnos },
    estratagemas: recompensa.estratagemas,
  };
}
