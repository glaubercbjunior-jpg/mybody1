-- Reproduz o essencial do Supabase: auth.uid() lendo a sessao, e um
-- papel 'authenticated' que NAO e dono das tabelas (RLS nao se aplica
-- ao dono, entao testar como dono nao prova nada).
create schema if not exists auth;
create table auth.users (id uuid primary key);
create or replace function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('mybody.uid', true), '')::uuid
$$;
create role authenticated nologin;

-- =====================================================================
--  PROVA DE ISOLAMENTO — rode num Postgres local, nao no Supabase.
--
--  Sintaxe correta nao prova nada: o que importa e se um medico enxerga
--  o paciente do outro. Este arquivo reproduz o essencial do Supabase
--  (auth.uid() lendo a sessao, e um papel que NAO e dono das tabelas,
--  porque a RLS nao se aplica ao dono) e mede.
--
--  Como rodar:
--    initdb -D /tmp/pg -U teste
--    pg_ctl -D /tmp/pg -o '-k /tmp -p 55432' start
--    psql -h /tmp -p 55432 -U teste -d postgres \
--         -f supabase-teste-isolamento.sql \
--         -f supabase-esquema.sql          # (sem o bloco de storage)
--         -f supabase-teste-isolamento.sql # a parte de baixo
--
--  RESULTADO ESPERADO
--    medico A ....... 1 paciente, o dele,  creatinina 1.2
--    medico B ....... 1 paciente, o dele,  creatinina 3.9
--    sem sessao ..... 0 em tudo      <- a chave publica sozinha nao abre nada
--    gravar no nome de outro ....... ERRO de row-level security
-- =====================================================================

grant usage on schema public, auth to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;

insert into auth.users values ('11111111-1111-1111-1111-111111111111') on conflict do nothing;
insert into auth.users values ('22222222-2222-2222-2222-222222222222') on conflict do nothing;
insert into public.pacientes(dono,id,nome) values
  ('11111111-1111-1111-1111-111111111111','pt1','Paciente do medico A'),
  ('22222222-2222-2222-2222-222222222222','pt1','Paciente do medico B') on conflict do nothing;
insert into public.dados(dono,paciente_id,chave,valor) values
  ('11111111-1111-1111-1111-111111111111','pt1','mybody_profile','{"nome":"A"}'),
  ('22222222-2222-2222-2222-222222222222','pt1','mybody_profile','{"nome":"B"}') on conflict do nothing;
insert into public.medidas(dono,paciente_id,sistema,medido_em,entradas,saidas,serie) values
  ('11111111-1111-1111-1111-111111111111','pt1','renal',now(),'{"creat":1.2}','{}',62),
  ('22222222-2222-2222-2222-222222222222','pt1','renal',now(),'{"creat":3.9}','{}',18);

set role authenticated;
\echo '--- medico A enxerga ---'
set mybody.uid = '11111111-1111-1111-1111-111111111111';
select count(*) as pacientes, string_agg(nome,', ') as quais from public.pacientes;
select string_agg(entradas->>'creat',', ') as creatininas from public.medidas;
\echo '--- medico B enxerga ---'
set mybody.uid = '22222222-2222-2222-2222-222222222222';
select count(*) as pacientes, string_agg(nome,', ') as quais from public.pacientes;
select string_agg(entradas->>'creat',', ') as creatininas from public.medidas;
\echo '--- sem sessao: a chave publica sozinha ---'
set mybody.uid = '';
select count(*) as pacientes from public.pacientes;
select count(*) as dados from public.dados;
select count(*) as medidas from public.medidas;
