-- Economia pelo relógio, energia e engano (decisões 39 a 42).
-- economia_em: até onde a produção pelo relógio já foi calculada (null nos rounds antigos, que não a usam).
-- economia_fracoes: sobras de unidade das perdas aos poucos (tropas que desertam, obras que fecham).
-- fraco_ate: fim do "parecer fraco" atual ou do último.
-- No modo novo, a coluna turnos guarda a energia (o nome ficou para não mexer nos rounds antigos).
alter table imperios
  add column economia_em timestamptz,
  add column economia_fracoes jsonb not null default '{}',
  add column fraco_ate timestamptz;
