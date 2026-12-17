-- Modelo de dados inicial do Strategos.
--
-- Princípios:
-- * O app só LÊ, e só o que é do próprio jogador (RLS). Nenhuma escrita pelo app:
--   toda escrita passa pelas Edge Functions, que se conectam direto ao Postgres,
--   aplicam as regras do pacote `pacotes/regras` e gravam numa transação.
-- * Nenhum número de regra aqui: os valores iniciais de um império vêm do config
--   do round, aplicados pelo servidor. Os CHECKs abaixo só guardam a coerência
--   dos dados (ex.: turnos não negativos), não regras de jogo.
-- * Histórico (`acoes`, `batalhas`) e configs são só de inclusão: não se altera
--   nem se apaga. Desfazer um erro é uma nova ação que fica registrada.

-- ---------------------------------------------------------------------------
-- Tipos
-- ---------------------------------------------------------------------------

create type public.estado_round as enum ('preparando', 'ativo', 'encerrado');
create type public.papel_jogador as enum ('jogador', 'admin');

-- ---------------------------------------------------------------------------
-- Função auxiliar: impede UPDATE e DELETE em tabelas só de inclusão
-- ---------------------------------------------------------------------------

create function public.recusar_alteracao() returns trigger
language plpgsql as $$
begin
  raise exception 'a tabela % é só de inclusão: % não é permitido', tg_table_name, tg_op
    using errcode = 'restrict_violation';
end;
$$;

-- ---------------------------------------------------------------------------
-- config_regras: cada versão do game_config.json usada por algum round
-- ---------------------------------------------------------------------------

create table public.config_regras (
  id         bigint generated always as identity primary key,
  versao     text        not null,
  conteudo   jsonb       not null check (jsonb_typeof(conteudo) = 'object'),
  -- impressão digital do conteúdo, para saber se dois rounds usam as mesmas regras.
  -- Calculada pelo banco ao inserir (o valor enviado é ignorado).
  hash       text        not null unique,
  criado_em  timestamptz not null default now()
);

create function public.config_regras_calcular_hash() returns trigger
language plpgsql as $$
begin
  new.hash := encode(sha256(convert_to(new.conteudo::text, 'UTF8')), 'hex');
  return new;
end;
$$;

create trigger config_regras_hash
  before insert on public.config_regras
  for each row execute function public.config_regras_calcular_hash();

comment on table public.config_regras is
  'Versões do game_config.json. Imutáveis: mudar regra = nova linha e novo round.';

create trigger config_regras_imutavel
  before update or delete on public.config_regras
  for each row execute function public.recusar_alteracao();

-- ---------------------------------------------------------------------------
-- rounds
-- ---------------------------------------------------------------------------

create table public.rounds (
  id         bigint generated always as identity primary key,
  nome       text                not null check (length(trim(nome)) > 0),
  config_id  bigint              not null references public.config_regras (id),
  inicio     timestamptz         not null,
  fim        timestamptz         not null,
  estado     public.estado_round not null default 'preparando',
  criado_em  timestamptz         not null default now(),
  check (fim > inicio)
);

-- no máximo um round ativo por vez
create unique index rounds_um_ativo on public.rounds (estado) where estado = 'ativo';

-- ---------------------------------------------------------------------------
-- jogadores: perfil de cada conta do Supabase Auth
-- ---------------------------------------------------------------------------

create table public.jogadores (
  id             uuid                 primary key references auth.users (id) on delete cascade,
  nome_exibicao  text                 not null check (length(trim(nome_exibicao)) between 3 and 24),
  papel          public.papel_jogador not null default 'jogador',
  criado_em      timestamptz          not null default now()
);

create unique index jogadores_nome_unico on public.jogadores (lower(nome_exibicao));

-- ---------------------------------------------------------------------------
-- imperios: um por jogador por round
-- ---------------------------------------------------------------------------

create table public.imperios (
  id                    bigint generated always as identity primary key,
  round_id              bigint      not null references public.rounds (id),
  jogador_id            uuid        not null references public.jogadores (id),
  nome                  text        not null check (length(trim(nome)) between 3 and 30),
  -- civilização e terreno são validados pelo servidor contra o config do round
  civilizacao           text        not null,
  terreno               text        not null,

  provincias            integer     not null check (provincias >= 0),
  -- maior tamanho já alcançado (o custo de explorar usa este valor)
  provincias_max        integer     not null,

  -- recursos e população são fracionários por dentro e exibidos arredondados para baixo.
  -- O ouro pode ficar negativo (manutenção do exército); a comida volta a zero na fome.
  ouro                  double precision not null,
  comida                double precision not null check (comida >= 0),
  pedra                 double precision not null check (pedra >= 0),
  ferro                 double precision not null check (ferro >= 0),
  populacao             double precision not null check (populacao >= 0),
  moral                 double precision not null,
  prestigio             double precision not null,
  muralha               integer     not null default 0 check (muralha >= 0),
  elo                   double precision not null,
  n_batalhas            integer     not null default 0 check (n_batalhas >= 0),

  -- turnos pelo relógio: `turnos` vale no instante `turnos_calculados_em`;
  -- o servidor soma o que o tempo rendeu desde então a cada acesso.
  turnos                integer     not null check (turnos >= 0),
  turnos_calculados_em  timestamptz not null,

  entrada_em            timestamptz not null default now(),
  protegido_ate         timestamptz not null,
  bonus_tardio          boolean     not null default false,
  tregua_ate            timestamptz,
  tregua_ultima         timestamptz,
  formacao_defesa       text,
  ultima_acao_militar   timestamptz,

  criado_em             timestamptz not null default now(),
  atualizado_em         timestamptz not null default now(),

  check (provincias_max >= provincias),
  unique (round_id, jogador_id)
);

create unique index imperios_nome_unico_no_round on public.imperios (round_id, lower(nome));

-- ---------------------------------------------------------------------------
-- construções e tropas: uma linha por tipo (os tipos vêm do config)
-- ---------------------------------------------------------------------------

create table public.imperio_construcoes (
  imperio_id  bigint  not null references public.imperios (id) on delete cascade,
  tipo        text    not null,
  quantidade  integer not null check (quantidade >= 0),
  primary key (imperio_id, tipo)
);

create table public.imperio_tropas (
  imperio_id  bigint  not null references public.imperios (id) on delete cascade,
  -- inclui espiões
  tipo        text    not null,
  quantidade  integer not null check (quantidade >= 0),
  primary key (imperio_id, tipo)
);

-- ---------------------------------------------------------------------------
-- acoes: histórico de tudo o que cada império pediu
-- ---------------------------------------------------------------------------

create table public.acoes (
  id             bigint generated always as identity primary key,
  round_id       bigint      not null references public.rounds (id),
  imperio_id     bigint      not null references public.imperios (id),
  -- quem fez o pedido (o dono do império, ou um admin)
  jogador_id     uuid        not null references public.jogadores (id),
  config_id      bigint      not null references public.config_regras (id),
  tipo           text        not null,
  -- o pedido como chegou do app (ex.: {"acao":"construir","tipo":"mercado","n":5})
  pedido         jsonb       not null,
  -- pedidos recusados também ficam registrados, para investigar trapaças
  aceita         boolean     not null,
  -- custo, produção e turnos gastos; ou motivo da recusa
  resultado      jsonb       not null,
  turnos_gastos  integer     not null default 0 check (turnos_gastos >= 0),
  estado_antes   jsonb       not null,
  estado_depois  jsonb,
  criado_em      timestamptz not null default now(),
  check (aceita = (estado_depois is not null))
);

create index acoes_por_imperio on public.acoes (imperio_id, criado_em desc);
create index acoes_por_round on public.acoes (round_id, criado_em desc);

create trigger acoes_so_inclusao
  before update or delete on public.acoes
  for each row execute function public.recusar_alteracao();

-- ---------------------------------------------------------------------------
-- batalhas (fase 3): resultado de cada ataque, reproduzível pela semente
-- ---------------------------------------------------------------------------

create table public.batalhas (
  id               bigint generated always as identity primary key,
  round_id         bigint           not null references public.rounds (id),
  acao_id          bigint           not null unique references public.acoes (id),
  atacante_id      bigint           not null references public.imperios (id),
  defensor_id      bigint           not null references public.imperios (id),
  tipo             text             not null,
  formacao_ataque  text,
  formacao_defesa  text,
  -- razão de forças R = ataque / defesa
  razao            double precision not null check (razao >= 0),
  atacante_venceu  boolean          not null,
  perdas           jsonb            not null,
  ganhos           jsonb            not null,
  -- semente do sorteio: com ela e os estados registrados na ação, a batalha pode ser recalculada
  semente          bigint           not null,
  criado_em        timestamptz      not null default now(),
  check (atacante_id <> defensor_id)
);

create index batalhas_por_atacante on public.batalhas (atacante_id, criado_em desc);
create index batalhas_por_defensor on public.batalhas (defensor_id, criado_em desc);

create trigger batalhas_so_inclusao
  before update or delete on public.batalhas
  for each row execute function public.recusar_alteracao();

-- ---------------------------------------------------------------------------
-- Acesso pelo app (papéis anon e authenticated): só leitura, só do que é seu
-- ---------------------------------------------------------------------------

alter table public.config_regras       enable row level security;
alter table public.rounds              enable row level security;
alter table public.jogadores           enable row level security;
alter table public.imperios            enable row level security;
alter table public.imperio_construcoes enable row level security;
alter table public.imperio_tropas      enable row level security;
alter table public.acoes               enable row level security;
alter table public.batalhas            enable row level security;

-- Defesa em profundidade: além de não haver política de escrita, tira o privilégio.
revoke insert, update, delete, truncate on all tables in schema public from anon, authenticated;
revoke usage on all sequences in schema public from anon, authenticated;
revoke execute on function public.recusar_alteracao(), public.config_regras_calcular_hash() from public, anon, authenticated;

-- E vale também para tabelas criadas em migrações futuras.
alter default privileges in schema public revoke insert, update, delete, truncate on tables from anon, authenticated;
alter default privileges in schema public revoke usage on sequences from anon, authenticated;

-- Regras e rounds são públicos para quem está logado.
create policy "logado lê configs" on public.config_regras
  for select to authenticated using (true);

create policy "logado lê rounds" on public.rounds
  for select to authenticated using (true);

create policy "jogador lê o próprio perfil" on public.jogadores
  for select to authenticated using (id = (select auth.uid()));

create policy "jogador lê os próprios impérios" on public.imperios
  for select to authenticated using (jogador_id = (select auth.uid()));

create policy "jogador lê as próprias construções" on public.imperio_construcoes
  for select to authenticated using (
    exists (select 1 from public.imperios i where i.id = imperio_id and i.jogador_id = (select auth.uid()))
  );

create policy "jogador lê as próprias tropas" on public.imperio_tropas
  for select to authenticated using (
    exists (select 1 from public.imperios i where i.id = imperio_id and i.jogador_id = (select auth.uid()))
  );

create policy "jogador lê as próprias ações" on public.acoes
  for select to authenticated using (
    exists (select 1 from public.imperios i where i.id = imperio_id and i.jogador_id = (select auth.uid()))
  );

create policy "jogador lê as batalhas de que participou" on public.batalhas
  for select to authenticated using (
    exists (
      select 1 from public.imperios i
      where i.id in (atacante_id, defensor_id) and i.jogador_id = (select auth.uid())
    )
  );
