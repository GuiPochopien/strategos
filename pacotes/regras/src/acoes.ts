/**
 * Ações econômicas em lote: governar N, construir N, explorar N.
 *
 * A mesma função serve para a prévia (o app mostra o custo antes de confirmar) e
 * para a execução no servidor: ela é pura, recebe o estado e devolve o estado novo.
 *
 * O lote é tudo ou nada. Se um passo não puder ser feito (falta ouro, pedra,
 * turnos ou província livre), nada é aplicado e o resultado diz quantos passos
 * caberiam (`maximoPossivel`), para o app oferecer esse número.
 *
 * Cada passo paga o custo e depois gasta os turnos da ação, e cada turno gasto
 * rende produção (ver economia.ts). Por isso o custo de explorar sobe dentro do
 * próprio lote e os recursos disponíveis mudam de um passo para o outro.
 */
import { type Config, fatorCiv, RECURSOS, type Recursos } from "./config.ts";
import { custoExplorar, gastarTurnos, provinciasLivres, provinciasParaExplorar, zeroRecursos } from "./economia.ts";
import type { Contexto, EstadoImperio } from "./estado.ts";

export type Pedido =
  | { acao: "governar"; n: number }
  | { acao: "construir"; tipo: string; n: number }
  | { acao: "explorar"; n: number };

export type MotivoRecusa =
  | "pedido_invalido"
  | "turnos_insuficientes"
  | "ouro_insuficiente"
  | "pedra_insuficiente"
  | "sem_provincia_livre";

export interface ResultadoOk {
  ok: true;
  estado: EstadoImperio;
  /** Total pago pelas ações (sem contar a produção dos turnos gastos). */
  custo: Recursos;
  /** Variação líquida dos recursos causada pelos turnos gastos. */
  producao: Recursos;
  turnosGastos: number;
}

export interface ResultadoRecusado {
  ok: false;
  motivo: MotivoRecusa;
  mensagem: string;
  /** Quantos passos do lote caberiam (0 se nem o primeiro). */
  maximoPossivel: number;
}

export type Resultado = ResultadoOk | ResultadoRecusado;

/** Custo de um passo da ação no estado atual. */
function custoPasso(config: Config, e: EstadoImperio, pedido: Pedido): { custo: Recursos; turnos: number } {
  const custo = zeroRecursos();
  switch (pedido.acao) {
    case "governar":
      return { custo, turnos: config.acoesTurnos.governar };
    case "construir": {
      const c = config.construcoes.custo;
      custo.ouro = c.ouro * fatorCiv(config, e.civilizacao, "custo_construcoes");
      custo.pedra = c.pedra;
      return { custo, turnos: c.turnos };
    }
    case "explorar":
      custo.ouro = custoExplorar(config, provinciasParaExplorar(config, e));
      return { custo, turnos: config.explorar.turnos };
  }
}

function recusar(motivo: MotivoRecusa, mensagem: string, maximoPossivel: number): ResultadoRecusado {
  return { ok: false, motivo, mensagem, maximoPossivel };
}

function validarPedido(config: Config, pedido: Pedido): string | null {
  if (!Number.isInteger(pedido.n) || pedido.n < 1) return "a quantidade deve ser um inteiro maior que zero";
  if (pedido.acao === "construir" && !(pedido.tipo in config.construcoes.tipos)) {
    return `construção desconhecida: ${pedido.tipo}`;
  }
  if (!["governar", "construir", "explorar"].includes(pedido.acao)) return "ação desconhecida";
  return null;
}

export function executarLote(config: Config, estado: EstadoImperio, ctx: Contexto, pedido: Pedido): Resultado {
  const invalido = validarPedido(config, pedido);
  if (invalido) return recusar("pedido_invalido", invalido, 0);

  let e = estado;
  const custoTotal = zeroRecursos();
  let turnosGastos = 0;

  for (let feitos = 0; feitos < pedido.n; feitos++) {
    const { custo, turnos } = custoPasso(config, e, pedido);
    if (e.turnos < turnos) {
      return recusar("turnos_insuficientes", `faltam turnos: cada passo gasta ${turnos}, restam ${e.turnos}`, feitos);
    }
    if (e.recursos.ouro < custo.ouro) {
      return recusar("ouro_insuficiente", `falta ouro: o passo ${feitos + 1} custa ${Math.ceil(custo.ouro)}`, feitos);
    }
    if (e.recursos.pedra < custo.pedra) {
      return recusar(
        "pedra_insuficiente",
        `falta pedra: o passo ${feitos + 1} custa ${Math.ceil(custo.pedra)}`,
        feitos,
      );
    }
    if (pedido.acao === "construir" && provinciasLivres(e) < 1) {
      return recusar("sem_provincia_livre", "não há província livre para construir", feitos);
    }

    // paga o custo e aplica o efeito da ação...
    const novo = { ...e, recursos: { ...e.recursos }, construcoes: { ...e.construcoes } };
    for (const rec of RECURSOS) {
      novo.recursos[rec] -= custo[rec];
      custoTotal[rec] += custo[rec];
    }
    if (pedido.acao === "construir") {
      novo.construcoes[pedido.tipo] = (novo.construcoes[pedido.tipo] ?? 0) + 1;
      novo.prestigio += config.prestigio.construir;
    } else if (pedido.acao === "explorar") {
      novo.provinciasMax = Math.max(novo.provinciasMax, novo.provincias + 1);
      novo.provincias += 1;
      novo.prestigio += config.prestigio.explorar;
    }
    // ...e depois gasta os turnos, que rendem produção.
    e = gastarTurnos(config, novo, ctx, turnos);
    turnosGastos += turnos;
  }

  const producao = zeroRecursos();
  for (const rec of RECURSOS) producao[rec] = e.recursos[rec] - estado.recursos[rec] + custoTotal[rec];
  return { ok: true, estado: e, custo: custoTotal, producao, turnosGastos };
}
