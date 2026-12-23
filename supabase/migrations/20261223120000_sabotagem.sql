-- Sabotagem: espiões cortam a produção de outro império por algumas horas.

-- Fim da sabotagem atual ou da última (null se nunca foi sabotado). Uma nova só renova.
alter table imperios add column sabotada_ate timestamptz;

-- sabotagens: cada tentativa, com o relatório que o sabotador recebeu
create table sabotagens (
  id            bigint generated always as identity primary key,
  round_id      bigint      not null references rounds (id),
  acao_id       bigint      not null unique references acoes (id),
  sabotador_id  bigint      not null references imperios (id),
  alvo_id       bigint      not null references imperios (id),
  sucesso       boolean     not null,
  relatorio     jsonb       not null,
  semente       bigint      not null,
  criado_em     timestamptz not null default now(),
  check (sabotador_id <> alvo_id)
);

create index sabotagens_por_alvo on sabotagens (alvo_id, criado_em desc);
create index sabotagens_por_sabotador on sabotagens (sabotador_id, criado_em desc);

create trigger sabotagens_so_inclusao
  before update or delete on sabotagens
  for each row execute function recusar_alteracao();

alter table sabotagens enable row level security;

-- O sabotador lê as próprias tentativas. O alvo fica sabendo pelo servidor (as falhas com o nome).
create policy "jogador lê as próprias sabotagens" on sabotagens
  for select to authenticated using (
    exists (select 1 from imperios i where i.id = sabotador_id and i.jogador_id = (select auth.uid()))
  );
