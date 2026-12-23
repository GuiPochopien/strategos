-- Estratagemas em efeito no império (a quantidade guardada já está em imperios.estratagemas).
-- Marcha forçada e espiões duplos ficam guardados até serem consumidos (próximo ataque;
-- próxima espionagem ou sabotagem sofrida); fortificar e celeiros cheios duram até a hora gravada.
alter table imperios
  add column marcha_forcada boolean not null default false,
  add column espioes_duplos boolean not null default false,
  add column fortificado_ate timestamptz,
  add column celeiros_ate timestamptz;
