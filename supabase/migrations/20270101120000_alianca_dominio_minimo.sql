-- Decisão 50: o líder pode pedir um Domínio mínimo para quem pede entrada na aliança (0 = aberta a todos).
alter table aliancas add column dominio_minimo integer not null default 0 check (dominio_minimo >= 0);
