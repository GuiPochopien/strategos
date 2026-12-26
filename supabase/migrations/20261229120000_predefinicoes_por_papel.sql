-- Predefinições separadas por papel (decisão 31, revista): `predefinicoes` deixa de ser uma lista única e vira
-- {"ataque": [...], "defesa": [...]}, cada uma com as posições do config (combate.predefinicoes). A formação da
-- civilização não ocupa posição: `defesa_ativa` = -1 é "todas as tropas com a formação da civilização";
-- null continua "todas as tropas, sem formação"; 0, 1… é a posição na lista de defesa.
with antigas as (
  select i.id,
         coalesce(jsonb_agg(x order by n) filter (where x->>'papel' = 'ataque'), '[]') as ataque,
         coalesce(jsonb_agg(x order by n) filter (where x->>'papel' = 'defesa'), '[]') as defesa,
         -- posição da defesa ativa dentro da nova lista de defesa
         (select count(*) from jsonb_array_elements(i.predefinicoes) with ordinality y(v, m)
           where y.v->>'papel' = 'defesa' and m <= i.defesa_ativa + 1) as posicao_ativa,
         i.defesa_ativa is not null
           and i.predefinicoes->(i.defesa_ativa::int)->>'papel' = 'defesa' as ativa_valida
    from imperios i
    left join lateral jsonb_array_elements(i.predefinicoes) with ordinality e(x, n) on true
   where jsonb_typeof(i.predefinicoes) = 'array'
   group by i.id
)
update imperios i
   set predefinicoes = jsonb_build_object('ataque', a.ataque, 'defesa', a.defesa),
       defesa_ativa = case when a.ativa_valida then a.posicao_ativa - 1 end
  from antigas a
 where a.id = i.id;

alter table imperios alter column predefinicoes set default '{"ataque": [], "defesa": []}';
