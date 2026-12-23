-- Taxa de imposto escolhida pelo jogador (fração: 0.25 = 25%). Null = a taxa padrão do config do round.
-- O ouro não fica mais negativo: sem ouro para o exército, as tropas desertam (regras: economia.ts).
alter table imperios
  add column taxa double precision check (taxa is null or (taxa > 0 and taxa < 1));
