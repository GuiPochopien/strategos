/**
 * Gera as respostas do modo demonstração do app (app/assets/demo/) chamando a função
 * `jogo` de verdade contra um Postgres local (o mesmo dos testes do servidor).
 *
 * Uso (de supabase/testes, para usar o import map de lá):
 *   cd supabase/testes && deno run -A --config deno.json ../../ferramentas/gerar_demo.ts
 */
import { criarBancoDeTeste } from "../supabase/testes/banco.ts";
import { criarHandler } from "../supabase/functions/_shared/http.ts";
import { criarImperiosDeTreino } from "./criar_treino.ts";

const RAIZ = new URL("../", import.meta.url);
const destino = new URL("app/assets/demo/", RAIZ);
// tutorial obrigatório desligado: o império da demonstração mostra todas as telas já jogando livre
// (o app desliga a trava quando o estado traz obrigatorio: false)
const CONFIG = {
  ...JSON.parse(Deno.readTextFileSync(new URL("game_config.json", RAIZ))),
  tutorial_obrigatorio: false,
};
const H = 3_600_000;
const T0 = new Date(Date.UTC(2026, 11, 1, 12));

let agora = new Date(T0.getTime() + 30 * H);
const sql = await criarBancoDeTeste(2);
const handler = criarHandler({
  sql,
  agora: () => agora,
  autenticar: (t) => Promise.resolve(t),
});

async function chamar(rota: string, usuario: string, corpo?: unknown) {
  const r = await handler(
    new Request(`http://local/jogo/${rota}`, {
      method: "POST",
      headers: { Authorization: `Bearer ${usuario}` },
      body: JSON.stringify(corpo ?? {}),
    }),
  );
  return await r.json();
}

/** Ação que precisa dar certo para o roteiro seguir. */
async function exigir(usuario: string, pedido: Record<string, unknown>) {
  const r = await chamar("acao", usuario, pedido);
  if (!r.ok) throw new Error(`${JSON.stringify(pedido)}: ${r.mensagem}`);
  return r;
}

function salvar(nome: string, valor: unknown) {
  Deno.writeTextFileSync(
    new URL(`${nome}.json`, destino),
    JSON.stringify(valor, null, 1) + "\n",
  );
}

try {
  const [cfg] =
    await sql`insert into config_regras (versao, conteudo) values ('v0.3', ${
      sql.json(CONFIG)
    }) returning id`;
  const [round] = await sql`
    insert into rounds (nome, config_id, inicio, fim, estado)
    values ('Alfa 1', ${cfg.id}, ${T0}, ${new Date(
    T0.getTime() + 14 * 24 * H,
  )}, 'ativo')
    returning id::text`;
  await criarImperiosDeTreino(sql, round.id);
  const [u] =
    await sql`insert into auth.users (email) values ('demo@teste') returning id`;
  const [rival] =
    await sql`insert into auth.users (email) values ('rival@teste') returning id`;

  salvar("round_sem_imperio", await chamar("round", u.id));
  await chamar("entrar", u.id, {
    nomeExibicao: "Demo",
    nomeImperio: "Império do Leste",
    civilizacao: "cartago",
  });
  await chamar("entrar", rival.id, {
    nomeExibicao: "Rival",
    nomeImperio: "Liga do Norte",
    civilizacao: "roma",
  });

  agora = new Date(agora.getTime() + 2 * H);
  const roteiro = [
    // obras pedem ferro: as minas primeiro, e o tempo produz entre um passo e outro
    { acao: "construir", tipo: "mina", n: 2 },
    { acao: "construir", tipo: "fazenda", n: 2 },
    { acao: "construir", tipo: "mercado", n: 3 },
    { acao: "explorar", n: 4 },
    // o limite do exército vem da população (economia pelo relógio): poucas tropas no começo
    // (o passo do tutorial de treinar entrega 50 infantarias sozinho, que já enchem o limite)
    { acao: "treinar", tipo: "arqueiros", n: 10 },
    { acao: "reforcar_muralha", n: 2 },
    // predefinição de defesa: a primeira salva passa a defender sozinha
    {
      acao: "predefinicao",
      posicao: 0,
      nome: "Escudos",
      papel: "defesa",
      tropas: { infantaria: 20, arqueiros: 10 },
      formacao: null,
    },
  ];
  for (const p of roteiro) {
    await exigir(u.id, p);
    agora = new Date(agora.getTime() + H);
  }
  await exigir(rival.id, { acao: "treinar", tipo: "infantaria", n: 35 });
  await exigir(rival.id, { acao: "treinar", tipo: "espioes", n: 20 });

  agora = new Date(T0.getTime() + 4 * 24 * H + 9 * H); // dia 4: há desgaste e a proteção de início acabou
  // Tutorial: recebe as recompensas dos primeiros passos; os outros ficam para o app mostrar.
  // (a recompensa de um passo cumprido já vem sozinha com a ação; aqui só se recebe o que faltar)
  for (
    const passo of [
      "construir_mina",
      "construir_fazenda_e_mercado",
      "explorar",
    ]
  ) {
    const r = await chamar("acao", u.id, { acao: "tutorial", passo });
    if (!r.ok && r.motivo !== "ja_recebido") {
      throw new Error(`tutorial ${passo}: ${r.mensagem}`);
    }
  }
  // dispensar abre espaço no exército para a cavalaria (o limite vem da população)
  await exigir(u.id, { acao: "dispensar", tipo: "infantaria", n: 30 });
  await exigir(u.id, { acao: "treinar", tipo: "cavalaria", n: 15 });
  await exigir(u.id, { acao: "treinar", tipo: "espioes", n: 15 });
  await exigir(u.id, {
    acao: "predefinicao",
    posicao: 0,
    nome: "Cavalaria",
    papel: "ataque",
    tropas: { cavalaria: 10 },
    formacao: null,
  });

  // Combate (a proteção inicial já acabou): espionar e saquear um império de treino,
  // e sofrer um saque do rival, para haver relatórios de ataque e de defesa.
  const alvos = (await chamar("alvos", u.id)).alvos as {
    id: string;
    nome: string;
  }[];
  const alvo = (nome: string) => alvos.find((a) => a.nome === nome)!.id;
  // A espionagem é sorteada: tenta até dar certo, para o demo mostrar um relatório.
  for (let i = 0; i < 5; i++) {
    const r = await exigir(u.id, { acao: "espionar", alvo: alvo("Treino 20") });
    if (r.relatorio.sucesso) break;
  }
  agora = new Date(agora.getTime() + 60 * 60_000); // energia e ouro para o ataque (o tempo produz sozinho)
  await exigir(u.id, {
    acao: "atacar",
    alvo: alvo("Treino 12"),
    tipo: "saque",
    tropas: { infantaria: 20, arqueiros: 5, cavalaria: 15 },
    formacao: null,
  });
  // Sabotagem sorteada: tenta até dar certo, para o relatório mostrar uma de cada.
  for (let i = 0; i < 5; i++) {
    const r = await exigir(u.id, { acao: "sabotar", alvo: alvo("Treino 20") });
    if (r.relatorio.sucesso) break;
  }
  agora = new Date(agora.getTime() + 6 * H); // energia e ouro para o resto (a sabotagem sorteada gasta muita energia)
  // um estratagema comprado com prestígio (o do tutorial só vem no último passo, e o tutorial segue em ordem).
  // Só neste banco local: o prestígio que falta, sem explorar demais (o império ficaria grande para os alvos de treino)
  await sql`update imperios set prestigio = prestigio + 60 where jogador_id = ${u.id}`;
  await exigir(u.id, { acao: "comprar_estratagema", n: 1 });
  // Daqui em diante o demo fica "fora": o relatório de ausência mostra o que o rival fez.
  agora = new Date(agora.getTime() + 40 * 60_000);
  const [imperioDemo] =
    await sql`select id::text from imperios where jogador_id = ${u.id}`;
  await exigir(rival.id, {
    acao: "atacar",
    alvo: imperioDemo.id,
    tipo: "saque",
    tropas: { infantaria: 35 },
    formacao: null,
  });

  // Notícias: o rival tenta espionar o demo (até falhar, para o demo ser avisado),
  // saqueia um império de treino (notícia de outros) e pede trégua.
  agora = new Date(agora.getTime() + 30 * 60_000);
  for (let i = 0; i < 5; i++) {
    const r = await exigir(rival.id, {
      acao: "espionar",
      alvo: imperioDemo.id,
    });
    if (!r.relatorio.sucesso) break;
  }
  agora = new Date(agora.getTime() + 50 * 60_000);
  // (um ataque por alvo por dia: o rival vai a outro império de treino)
  await exigir(rival.id, {
    acao: "atacar",
    alvo: alvo("Treino 30"),
    tipo: "saque",
    tropas: { infantaria: 25 },
  });
  agora = new Date(agora.getTime() + 4 * H); // energia do rival para a sabotagem
  // o rival sabota o demo (até dar certo): a produção aparece cortada e a ausência avisa
  for (let i = 0; i < 20; i++) {
    const r = await exigir(rival.id, { acao: "sabotar", alvo: imperioDemo.id });
    if (r.relatorio.sucesso) break;
  }
  await exigir(rival.id, { acao: "tregua" });

  // alianças (decisão 35): o demo lidera a Legião do Leste, com um conselheiro, um pedido de entrada,
  // a aliança do rival como inimiga e recados no mural
  const al = (usuario: string, corpo: Record<string, unknown>) =>
    exigir(usuario, { acao: "alianca", ...corpo });
  const novoJogador = async (email: string, nome: string, imperio: string, civ: string) => {
    const [j] = await sql`insert into auth.users (email) values (${email}) returning id`;
    const r = await chamar("entrar", j.id, { nomeExibicao: nome, nomeImperio: imperio, civilizacao: civ });
    return { usuario: j.id as string, imperio: r.imperioId as string };
  };
  const aliado = await novoJogador("aliado@teste", "Aliado", "Reino do Sul", "esparta");
  const novato = await novoJogador("novato@teste", "Novato", "Vila Nova", "egito");
  const legiao = await al(u.id, {
    op: "criar",
    nome: "Legião do Leste",
    sigla: "LEG",
    descricao: "Defesa mútua e saques combinados. Avise no mural antes de atacar.",
  });
  const convite = await al(u.id, { op: "convidar", imperio: aliado.imperio });
  await al(aliado.usuario, { op: "responder", convite: convite.convite, aceitar: true });
  await al(u.id, { op: "cargo", imperio: aliado.imperio, cargo: "conselheiro" });
  await al(novato.usuario, { op: "pedir", alianca: legiao.alianca.id });
  const horda = await al(rival.id, { op: "criar", nome: "Horda do Norte", sigla: "HRD" });
  await al(u.id, { op: "inimigo", alianca: horda.alianca.id, inimigo: true });
  agora = new Date(agora.getTime() + 5 * 60_000);
  await al(aliado.usuario, { op: "mural", texto: "A Liga do Norte pediu trégua. Quando acabar, saqueamos juntos?" });
  agora = new Date(agora.getTime() + 5 * 60_000);
  await al(u.id, { op: "mural", texto: "Combinado. Eu espiono antes e divido o relatório." });
  agora = new Date(agora.getTime() + 9 * H); // horas fora: turnos perdidos no relatório de ausência
  salvar("ausencia", await chamar("ausencia", u.id));
  // de volta ao jogo: o parecer fraco aparece na aba Atacar
  await exigir(u.id, { acao: "parecer_fraco" });
  // um saque a um império de treino deixa um exército em marcha para a aba Exército mostrar
  const emCasa = (await chamar("estado", u.id)).estado.tropas as Record<
    string,
    number
  >;
  const { espioes: _espioes, ...soldados } = emCasa;
  soldados.infantaria -= 10; // dez ficam em casa (a prévia do ataque do demo usa 10)
  // o mais fraco dos impérios de treino, para o saque voltar com recursos
  await exigir(u.id, {
    acao: "atacar",
    alvo: alvo("Treino 12"),
    tipo: "saque",
    tropas: soldados,
    formacao: null,
  });
  // O demo mostra o tutorial pela metade (o cartão, a prévia de receber e a de pular), mas a recompensa automática
  // já entregou os passos que o roteiro cumpriu. Só neste banco local: tira as entregas depois do 4º passo.
  await sql`alter table imperio_tutorial disable trigger imperio_tutorial_so_inclusao`;
  await sql`
    delete from imperio_tutorial where imperio_id = ${imperioDemo.id}
    and passo not in ('construir_mina', 'construir_fazenda_e_mercado', 'explorar')`;
  await sql`alter table imperio_tutorial enable trigger imperio_tutorial_so_inclusao`;
  salvar("alianca", await chamar("alianca", u.id));
  salvar("round", await chamar("round", u.id));
  salvar("estado", await chamar("estado", u.id));
  salvar("alvos", await chamar("alvos", u.id));
  salvar("relatorios", await chamar("relatorios", u.id));
  salvar("ranking", await chamar("ranking", u.id));
  salvar("noticias", await chamar("noticias", u.id));
  const historicos: Record<string, unknown> = {};
  for (const a of alvos) {
    historicos[a.id] = await chamar("noticias", u.id, { imperio: a.id });
  }
  salvar("noticias_imperios", { porImperio: historicos });

  // Uma prévia de exemplo por ação; o app de demonstração só tem estas.
  const previas = [
    { acao: "construir", tipo: "mercado", n: 5 },
    { acao: "construir", tipo: "mercado", n: 1 },
    { acao: "demolir", tipo: "mercado", n: 1 },
    { acao: "dispensar", tipo: "infantaria", n: 1 },
    { acao: "parecer_fraco" },
    { acao: "explorar", n: 1 },
    { acao: "treinar", tipo: "infantaria", n: 10 },
    { acao: "treinar", tropas: { infantaria: 1 } },
    { acao: "treinar", tropas: { infantaria: 10 } },
    { acao: "treinar", tropas: { infantaria: 10, arqueiros: 10 } },
    { acao: "treinar", tropas: { cavalaria: 1 } },
    { acao: "reforcar_muralha", n: 1 },
    { acao: "exercicio", n: 1 },
    ...[5, 10, 15, 20, 25, 30, 35, 40].map((n) => ({ acao: "imposto", n })),
    {
      acao: "atacar",
      alvo: alvo("Treino 45"), // um alvo que ninguém atacou hoje (um ataque por alvo por dia)
      tipo: "invasao",
      tropas: { infantaria: 10 },
      formacao: null,
    },
    { acao: "espionar", alvo: alvo("Treino 30") },
    { acao: "sabotar", alvo: alvo("Treino 30") },
    { acao: "tregua" },
    { acao: "tutorial", passo: "treinar_tropas" },
    { acao: "pular_tutorial" },
    { acao: "comprar_estratagema", n: 1 },
    { acao: "estratagema", tipo: "marcha_forcada" },
    { acao: "estratagema", tipo: "fortificar" },
    { acao: "estratagema", tipo: "espioes_duplos" },
    { acao: "estratagema", tipo: "celeiros_cheios" },
  ];
  salvar(
    "previas",
    {
      previas: await Promise.all(
        previas.map(async (p) => ({
          pedido: p,
          resposta: await chamar("previa", u.id, p),
        })),
      ),
    },
  );
  // fim do round: o resultado com o estado no fim (o app do modo demonstração abre pelo menu "Último resultado")
  const [{ fim }] = await sql`select fim from rounds where estado = 'ativo'`;
  agora = new Date((fim as Date).getTime() + H);
  salvar("encerramento", await chamar("encerramento", u.id));
  console.log("gravado em app/assets/demo/");
} finally {
  await sql.end();
}
