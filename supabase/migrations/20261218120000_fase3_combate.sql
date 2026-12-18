-- Fase 3: combate, espionagem, trégua e impérios de treino.

-- Impérios de treino: ficam no round para quem joga sozinho poder espionar e atacar
-- (passos "espionar_imperio_treino" e "atacar_imperio_treino" do tutorial). Não têm
-- dono e o servidor não age por eles.
alter table imperios
  alter column jogador_id drop not null,
  add column treino boolean not null default false,
  add check (treino = (jogador_id is null));

-- O relatório completo e os estados do defensor antes e depois, para a batalha poder ser
-- recalculada com a semente (os do atacante ficam na ação). A tabela é só de inclusão;
-- não há batalhas gravadas antes desta migração.
alter table batalhas
  add column relatorio       jsonb not null default '{}'::jsonb,
  add column defensor_antes  jsonb not null default '{}'::jsonb,
  add column defensor_depois jsonb not null default '{}'::jsonb;
alter table batalhas
  alter column relatorio drop default,
  alter column defensor_antes drop default,
  alter column defensor_depois drop default;

-- Para as janelas de tempo do combate (ataques sofridos no dia, invasão recente).
create index batalhas_por_alvo_e_atacante on batalhas (defensor_id, atacante_id, criado_em desc);

-- ---------------------------------------------------------------------------
-- espionagens: cada tentativa, com o relatório que o espião recebeu
-- ---------------------------------------------------------------------------

create table espionagens (
  id         bigint generated always as identity primary key,
  round_id   bigint      not null references rounds (id),
  acao_id    bigint      not null unique references acoes (id),
  espiao_id  bigint      not null references imperios (id),
  alvo_id    bigint      not null references imperios (id),
  sucesso    boolean     not null,
  relatorio  jsonb       not null,
  semente    bigint      not null,
  criado_em  timestamptz not null default now(),
  check (espiao_id <> alvo_id)
);

create index espionagens_por_espiao on espionagens (espiao_id, alvo_id, criado_em desc);
create index espionagens_por_alvo on espionagens (alvo_id, criado_em desc);

create trigger espionagens_so_inclusao
  before update or delete on espionagens
  for each row execute function recusar_alteracao();

alter table espionagens enable row level security;

-- O espião lê as próprias tentativas. O alvo fica sabendo das falhas pelo servidor
-- (que não repassa o relatório do espião).
create policy "jogador lê as próprias espionagens" on espionagens
  for select to authenticated using (
    exists (select 1 from imperios i where i.id = espiao_id and i.jogador_id = (select auth.uid()))
  );
