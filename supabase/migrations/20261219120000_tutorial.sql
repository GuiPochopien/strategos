-- Tutorial em passos: as recompensas recebidas (uma linha por passo) e os estratagemas ganhos.
-- Os passos e as recompensas vêm do config do round; se um passo foi cumprido, o servidor
-- confere no histórico (`acoes`, `batalhas`, `espionagens`) na hora de entregar a recompensa.

create table imperio_tutorial (
  imperio_id   bigint      not null references imperios (id),
  passo        text        not null,
  -- a ação que entregou a recompensa (receber o passo ou pular o tutorial)
  acao_id      bigint      not null references acoes (id),
  -- pulado: recebido de uma vez ao pular o tutorial, sem ter cumprido o passo
  pulado       boolean     not null,
  recebido_em  timestamptz not null,
  primary key (imperio_id, passo)
);

create trigger imperio_tutorial_so_inclusao
  before update or delete on imperio_tutorial
  for each row execute function recusar_alteracao();

alter table imperio_tutorial enable row level security;

create policy "jogador lê o próprio tutorial" on imperio_tutorial
  for select to authenticated using (
    exists (select 1 from imperios i where i.id = imperio_id and i.jogador_id = (select auth.uid()))
  );

-- Estratagemas ganhos (o tutorial dá um); o uso chega com as regras de estratagemas.
alter table imperios add column estratagemas integer not null default 0 check (estratagemas >= 0);
