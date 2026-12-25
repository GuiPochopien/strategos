-- Predefinições de ataque e de defesa (decisão 31): a lista vira `predefinicoes`, cada uma com `papel`
-- ("ataque" ou "defesa"); as que já existiam eram de ataque. `defesa_ativa` é a posição da predefinição de
-- defesa em uso (null = todas as tropas defendem, sem formação). A coluna formacao_defesa deixa de ser usada.
alter table imperios rename column predefinicoes_ataque to predefinicoes;
update imperios
   set predefinicoes = (
     select coalesce(jsonb_agg(case when x = 'null'::jsonb then x else x || '{"papel": "ataque"}' end), '[]')
       from jsonb_array_elements(predefinicoes) x
   );
alter table imperios add column defesa_ativa smallint;
comment on column imperios.formacao_defesa is 'sem uso desde as predefinições de defesa (ver defesa_ativa)';
