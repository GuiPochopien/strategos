-- Marchas: depois do ataque, os sobreviventes voltam em marcha e trazem o saque.
-- Enquanto não chegam, as tropas não defendem nem atacam. A chegada é aplicada pelo relógio,
-- sem tarefa agendada: quem trava o império para uma ação soma as marchas que já chegaram
-- (entregue = true), e a leitura soma sem gravar.
create table marchas (
  id          bigint generated always as identity primary key,
  round_id    bigint      not null references rounds (id),
  imperio_id  bigint      not null references imperios (id),
  batalha_id  bigint      not null unique references batalhas (id),
  tropas      jsonb       not null,
  saque       jsonb       not null,
  volta_em    timestamptz not null,
  entregue    boolean     not null default false,
  criado_em   timestamptz not null default now()
);

create index marchas_a_caminho on marchas (imperio_id, volta_em) where not entregue;

alter table marchas enable row level security;

create policy "jogador lê as próprias marchas" on marchas
  for select to authenticated using (
    exists (select 1 from imperios i where i.id = imperio_id and i.jogador_id = (select auth.uid()))
  );
