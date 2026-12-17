/**
 * Gera as respostas do modo demonstração do app (app/assets/demo/) chamando a função
 * `jogo` de verdade contra um Postgres local (o mesmo dos testes do servidor).
 *
 * Uso (de supabase/testes, para usar o import map de lá):
 *   cd supabase/testes && deno run -A --config deno.json ../../ferramentas/gerar_demo.ts
 */
import { criarBancoDeTeste } from "../supabase/testes/banco.ts";
import { criarHandler } from "../supabase/functions/_shared/http.ts";

const RAIZ = new URL("../", import.meta.url);
const destino = new URL("app/assets/demo/", RAIZ);
const CONFIG = JSON.parse(Deno.readTextFileSync(new URL("game_config.json", RAIZ)));
const H = 3_600_000;
const T0 = new Date(Date.UTC(2026, 11, 1, 12));

let agora = new Date(T0.getTime() + 30 * H);
const sql = await criarBancoDeTeste(2);
const handler = criarHandler({ sql, agora: () => agora, autenticar: (t) => Promise.resolve(t) });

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

function salvar(nome: string, valor: unknown) {
  Deno.writeTextFileSync(new URL(`${nome}.json`, destino), JSON.stringify(valor, null, 1) + "\n");
}

try {
  const [cfg] = await sql`insert into config_regras (versao, conteudo) values ('v0.3', ${
    sql.json(CONFIG)
  }) returning id`;
  await sql`
    insert into rounds (nome, config_id, inicio, fim, estado)
    values ('Alfa 1', ${cfg.id}, ${T0}, ${new Date(T0.getTime() + 14 * 24 * H)}, 'ativo')`;
  const [u] = await sql`insert into auth.users (email) values ('demo@teste') returning id`;

  salvar("round_sem_imperio", await chamar("round", u.id));
  await chamar("entrar", u.id, { nomeExibicao: "Demo", nomeImperio: "Cartago Nova", civilizacao: "cartago" });

  agora = new Date(agora.getTime() + 2 * H);
  const roteiro = [
    { acao: "construir", tipo: "mercado", n: 6 },
    { acao: "construir", tipo: "fazenda", n: 3 },
    { acao: "construir", tipo: "mina", n: 2 },
    { acao: "explorar", n: 4 },
    { acao: "treinar", tipo: "infantaria", n: 40 },
    { acao: "treinar", tipo: "arqueiros", n: 10 },
    { acao: "reforcar_muralha", n: 2 },
  ];
  for (const p of roteiro) {
    const r = await chamar("acao", u.id, p);
    if (!r.ok) throw new Error(`${JSON.stringify(p)}: ${r.mensagem}`);
  }

  agora = new Date(T0.getTime() + 3 * 24 * H + 9 * H); // dia 3: há desgaste para mostrar
  const governar = await chamar("acao", u.id, { acao: "governar", n: 30 }); // turnos abaixo do máximo
  if (!governar.ok) throw new Error(governar.mensagem);
  agora = new Date(agora.getTime() + 7 * 60_000);
  salvar("round", await chamar("round", u.id));
  salvar("estado", await chamar("estado", u.id));

  // Uma prévia de exemplo por ação; o app de demonstração só tem estas.
  const previas = [
    { acao: "governar", n: 5 },
    { acao: "construir", tipo: "mercado", n: 5 },
    { acao: "explorar", n: 1 },
    { acao: "treinar", tipo: "infantaria", n: 10 },
    { acao: "reforcar_muralha", n: 1 },
    { acao: "exercicio", n: 1 },
  ];
  salvar(
    "previas",
    {
      previas: await Promise.all(previas.map(async (p) => ({ pedido: p, resposta: await chamar("previa", u.id, p) }))),
    },
  );
  console.log("gravado em app/assets/demo/");
} finally {
  await sql.end();
}
