-- Alianças: grupos de impérios de um round, com líder, conselheiros e membros, convites e pedidos de
-- entrada, inimigos declarados e um mural de recados. Tudo passa pela função do servidor (o app não lê
-- estas tabelas direto: RLS ligado e nenhuma política). Toda ação fica em alianca_eventos (só inclusão).
create table aliancas (
  id         bigint generated always as identity primary key,
  round_id   bigint      not null references rounds (id),
  nome       text        not null check (length(trim(nome)) between 3 and 24),
  sigla      text        not null check (sigla ~ '^[A-Z0-9]{2,4}$'),
  descricao  text        not null default '' check (length(descricao) <= 280),
  criada_em  timestamptz not null default now(),
  -- dissolvida: some das listas, mas fica para o histórico
  dissolvida_em timestamptz
);

create unique index aliancas_nome_unico on aliancas (round_id, lower(nome)) where dissolvida_em is null;
create unique index aliancas_sigla_unica on aliancas (round_id, sigla) where dissolvida_em is null;

-- um império está em no máximo uma aliança
create table alianca_membros (
  imperio_id  bigint      primary key references imperios (id),
  alianca_id  bigint      not null references aliancas (id),
  cargo       text        not null check (cargo in ('lider', 'conselheiro', 'membro')),
  entrou_em   timestamptz not null default now()
);

create index alianca_membros_por_alianca on alianca_membros (alianca_id);
-- cada aliança tem um líder só
create unique index alianca_um_lider on alianca_membros (alianca_id) where cargo = 'lider';

-- convite (a aliança chama o império) ou pedido (o império pede para entrar)
create table alianca_convites (
  id            bigint generated always as identity primary key,
  alianca_id    bigint      not null references aliancas (id),
  imperio_id    bigint      not null references imperios (id),
  tipo          text        not null check (tipo in ('convite', 'pedido')),
  estado        text        not null default 'aberto'
                  check (estado in ('aberto', 'aceito', 'recusado', 'cancelado', 'vencido')),
  criado_por    bigint      not null references imperios (id),
  criado_em     timestamptz not null default now(),
  respondido_em timestamptz
);

create unique index alianca_convite_aberto on alianca_convites (alianca_id, imperio_id) where estado = 'aberto';

create table alianca_inimigos (
  alianca_id  bigint      not null references aliancas (id),
  inimiga_id  bigint      not null references aliancas (id),
  criado_em   timestamptz not null default now(),
  primary key (alianca_id, inimiga_id),
  check (alianca_id <> inimiga_id)
);

create table alianca_mural (
  id          bigint generated always as identity primary key,
  alianca_id  bigint      not null references aliancas (id),
  imperio_id  bigint      not null references imperios (id),
  texto       text        not null check (length(trim(texto)) between 1 and 280),
  criado_em   timestamptz not null default now()
);

create index alianca_mural_recentes on alianca_mural (alianca_id, criado_em desc);

-- histórico de tudo o que se fez nas alianças (aceito ou recusado), como a tabela acoes
create table alianca_eventos (
  id          bigint generated always as identity primary key,
  round_id    bigint      not null references rounds (id),
  alianca_id  bigint      references aliancas (id),
  imperio_id  bigint      not null references imperios (id),
  jogador_id  uuid        not null,
  tipo        text        not null,
  pedido      jsonb       not null,
  aceita      boolean     not null,
  resultado   jsonb       not null,
  -- o outro império da ação (convidado, expulso, promovido), para as notícias
  alvo_id     bigint      references imperios (id),
  criado_em   timestamptz not null default now()
);

create index alianca_eventos_por_round on alianca_eventos (round_id, criado_em desc);

create trigger alianca_eventos_so_inclusao
  before update or delete on alianca_eventos
  for each row execute function public.recusar_alteracao();

-- quem sai (ou é expulso) espera antes de entrar em outra aliança
alter table imperios add column saiu_alianca_em timestamptz;

alter table aliancas         enable row level security;
alter table alianca_membros  enable row level security;
alter table alianca_convites enable row level security;
alter table alianca_inimigos enable row level security;
alter table alianca_mural    enable row level security;
alter table alianca_eventos  enable row level security;
