/**
 * Alianças (decisão 35): o que vale para nomes, siglas e textos, e o que cada cargo pode fazer. O resto (convites,
 * membros, inimigos, mural) é guardado e conferido no servidor; aqui ficam só as regras, sem banco.
 */
import type { CargoAlianca, Config, PermissaoAlianca } from "./config.ts";

/** "Legião do Norte": recusa com a mensagem, ou null se vale. Espaços nas pontas não contam. */
export function validarNomeAlianca(config: Config, nome: string): string | null {
  const n = nome.trim();
  const { min, max } = config.aliancas.nomeLetras;
  if (n.length < min || n.length > max) return `o nome da aliança deve ter de ${min} a ${max} letras`;
  return null;
}

/** A sigla como fica gravada: maiúsculas, sem espaços ("leg" → "LEG"). */
export function normalizarSigla(sigla: string): string {
  return sigla.trim().toUpperCase();
}

/** Sigla de letras sem acento e algarismos, no tamanho do config. Confere já normalizada. */
export function validarSigla(config: Config, sigla: string): string | null {
  const s = normalizarSigla(sigla);
  const { min, max } = config.aliancas.siglaLetras;
  if (!/^[A-Z0-9]+$/.test(s) || s.length < min || s.length > max) {
    const tamanho = min === max ? `${min}` : `de ${min} a ${max}`;
    return `a sigla deve ter ${tamanho} letras (A a Z) ou algarismos`;
  }
  return null;
}

/** Descrição da aliança ou recado do mural: até `texto_max` letras; o recado não pode ser vazio. */
export function validarTextoAlianca(config: Config, texto: string, podeVazio: boolean): string | null {
  const t = texto.trim();
  if (!podeVazio && t.length === 0) return "escreva alguma coisa";
  if (t.length > config.aliancas.textoMax) return `o texto pode ter até ${config.aliancas.textoMax} letras`;
  return null;
}

/** O cargo pode fazer isto (lista `aliancas.permissoes` do config). */
export function podeNaAlianca(config: Config, cargo: CargoAlianca, permissao: PermissaoAlianca): boolean {
  return config.aliancas.permissoes[permissao].includes(cargo);
}

/** Quem expulsa precisa da permissão e de um cargo acima: o líder expulsa qualquer um; o conselheiro, só membros. */
export function podeExpulsar(config: Config, quem: CargoAlianca, alvo: CargoAlianca): boolean {
  const nivel: Record<CargoAlianca, number> = { lider: 2, conselheiro: 1, membro: 0 };
  return podeNaAlianca(config, quem, "expulsar") && nivel[quem] > nivel[alvo];
}

/** Horas que ainda faltam para quem saiu (ou foi expulso) poder entrar em outra aliança; 0 se já pode. */
export function horasParaEntrar(config: Config, saiuEm: number | null, agora: number): number {
  if (saiuEm === null) return 0;
  const falta = saiuEm + config.aliancas.esperaHorasAoSair * 3_600_000 - agora;
  return falta > 0 ? falta / 3_600_000 : 0;
}
