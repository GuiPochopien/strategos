-- Predefinições de ataque: composições que o jogador monta e salva (tropas por tipo e formação),
-- para preencher o ataque com um toque. Lista de tamanho combate.predefinicoes_ataque (null = vazia).
alter table imperios add column predefinicoes_ataque jsonb not null default '[]';
