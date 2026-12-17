-- Fase 2: treinar, muralha, exercício militar e desgaste diário.
--
-- O desgaste roda nas viradas de dia do round (24 h desde o início) e é aplicado pelo
-- servidor no acesso, como os turnos: `desgaste_dia` é o próximo dia ainda não aplicado.
-- Os dias do round contam a partir de 0.
alter table imperios
  -- trocada pelo dia do round (inteiro), que é o que as regras usam
  drop column ultima_acao_militar,
  add column desgaste_dia          integer not null default 0 check (desgaste_dia >= 0),
  -- último dia com ação militar (exercício; depois, ataques)
  add column dia_acao_militar      integer check (dia_acao_militar >= 0),
  -- exercícios feitos no dia `exercicios_dia` (limite por dia no config)
  add column exercicios_dia        integer check (exercicios_dia >= 0),
  add column exercicios_quantidade integer not null default 0 check (exercicios_quantidade >= 0),
  add check ((exercicios_dia is null) = (exercicios_quantidade = 0));
