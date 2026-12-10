-- =====================================================================
--  MYBODY — esquema para Supabase (PostgreSQL)
--  Cole isto inteiro no SQL Editor do Supabase e execute uma vez.
--
--  LEIA ANTES DE EXECUTAR
--
--  A chave que vai dentro do app ("anon public") é PÚBLICA de propósito:
--  qualquer pessoa que abrir o site consegue lê-la. O que impede alguém
--  de ler o prontuário dos seus pacientes com ela NÃO é a chave — é a
--  Row Level Security (RLS) definida aqui embaixo.
--
--  Por isso: se você criar uma tabela nova depois, ela nasce SEM RLS e
--  fica aberta ao mundo. Toda tabela nova precisa de "enable row level
--  security" e das suas políticas. Não é detalhe; é a diferença entre o
--  prontuário estar protegido e estar publicado.
--
--  No fim do arquivo há uma consulta de conferência. Rode-a e confirme
--  que TODAS as tabelas aparecem com rls_ativa = true.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. PACIENTES
--    A chave primária é (dono, id): o app já usa ids curtos como 'pt1',
--    e sem o dono na chave o 'pt1' de um médico colidiria com o de
--    outro. Assim os ids antigos continuam valendo.
-- ---------------------------------------------------------------------
create table if not exists public.pacientes (
  dono        uuid        not null references auth.users(id) on delete cascade,
  id          text        not null,
  nome        text,
  sexo        text,
  nascimento  date,
  skin        smallint,
  criado_em   timestamptz not null default now(),
  atualizado  timestamptz not null default now(),
  -- carimbo do APARELHO (ms), nao do servidor. E por ele que o app decide
  -- se a nuvem esta na frente do celular ou atras. O 'atualizado' acima e
  -- do servidor e o gatilho reescreve a cada gravacao, entao nao serve
  -- para essa comparacao.
  atualizado_ms bigint,
  primary key (dono, id)
);

alter table public.pacientes enable row level security;

drop policy if exists "paciente: dono lê" on public.pacientes;
create policy "paciente: dono lê"      on public.pacientes
  for select using (auth.uid() = dono);
drop policy if exists "paciente: dono cria" on public.pacientes;
create policy "paciente: dono cria"    on public.pacientes
  for insert with check (auth.uid() = dono);
drop policy if exists "paciente: dono altera" on public.pacientes;
create policy "paciente: dono altera"  on public.pacientes
  for update using (auth.uid() = dono) with check (auth.uid() = dono);
drop policy if exists "paciente: dono apaga" on public.pacientes;
create policy "paciente: dono apaga"   on public.pacientes
  for delete using (auth.uid() = dono);


-- ---------------------------------------------------------------------
-- 2. DADOS  (chave → valor)
--    Espelha exatamente o que o app já guarda hoje em SYNC_KEYS:
--    mybody_profile, mybody_clinical_v1, mybody_achados_v1, etc.
--
--    POR QUE UMA LINHA POR CHAVE, e não um documento só: no Firestore
--    tudo isso virava UM documento, limitado a 1 MiB. Foi esse limite
--    que me obrigou a reduzir foto de ferida para 640 px e pôr teto de
--    700 KB por paciente. Aqui cada chave é uma linha; o limite some.
-- ---------------------------------------------------------------------
create table if not exists public.dados (
  dono        uuid        not null,
  paciente_id text        not null,
  chave       text        not null,
  valor       jsonb       not null,
  atualizado  timestamptz not null default now(),
  primary key (dono, paciente_id, chave),
  foreign key (dono, paciente_id) references public.pacientes(dono, id) on delete cascade
);

alter table public.dados enable row level security;

drop policy if exists "dados: dono lê" on public.dados;
create policy "dados: dono lê"     on public.dados
  for select using (auth.uid() = dono);
drop policy if exists "dados: dono grava" on public.dados;
create policy "dados: dono grava"  on public.dados
  for insert with check (auth.uid() = dono);
drop policy if exists "dados: dono altera" on public.dados;
create policy "dados: dono altera" on public.dados
  for update using (auth.uid() = dono) with check (auth.uid() = dono);
drop policy if exists "dados: dono apaga" on public.dados;
create policy "dados: dono apaga"  on public.dados
  for delete using (auth.uid() = dono);


-- ---------------------------------------------------------------------
-- 3. MEDIDAS  (é aqui que "ter um banco de dados" passa a valer)
--    Cada avaliação de um sistema vira uma LINHA, não um item dentro de
--    um JSON. Com isso dá para perguntar em SQL coisas que hoje exigem
--    carregar tudo na memória e varrer em JavaScript:
--
--      "toda creatinina deste paciente, em ordem de data"
--      "quantos pacientes tiveram queda de TFG acima de 5 por ano"
--
--    entradas = o que foi digitado (o 'v' do app)
--    saidas   = o que foi calculado (o 'out' do app)
--    serie    = o valor principal, repetido fora do JSON só para a
--               consulta ficar rápida e indexável
-- ---------------------------------------------------------------------
create table if not exists public.medidas (
  id          bigint      generated always as identity primary key,
  dono        uuid        not null,
  paciente_id text        not null,
  sistema     text        not null,          -- renal, cardio, hepato, resp, snc
  medido_em   timestamptz not null,
  entradas    jsonb       not null default '{}'::jsonb,
  saidas      jsonb       not null default '{}'::jsonb,
  serie       numeric,
  foreign key (dono, paciente_id) references public.pacientes(dono, id) on delete cascade
);

create index if not exists medidas_busca
  on public.medidas (dono, paciente_id, sistema, medido_em desc);

-- chave natural: o app reenvia a mesma avaliacao a cada sincronia, e sem
-- isto cada envio criaria uma linha nova. Com o indice unico o envio vira
-- upsert e a mesma medicao continua sendo uma linha so.
create unique index if not exists medidas_unica
  on public.medidas (dono, paciente_id, sistema, medido_em);

-- índice GIN: permite filtrar por dentro do JSON sem varrer a tabela,
-- p. ex. entradas->>'creat'
create index if not exists medidas_entradas
  on public.medidas using gin (entradas);

alter table public.medidas enable row level security;

drop policy if exists "medidas: dono lê" on public.medidas;
create policy "medidas: dono lê"     on public.medidas
  for select using (auth.uid() = dono);
drop policy if exists "medidas: dono grava" on public.medidas;
create policy "medidas: dono grava"  on public.medidas
  for insert with check (auth.uid() = dono);
drop policy if exists "medidas: dono altera" on public.medidas;
create policy "medidas: dono altera" on public.medidas
  for update using (auth.uid() = dono) with check (auth.uid() = dono);
drop policy if exists "medidas: dono apaga" on public.medidas;
create policy "medidas: dono apaga"  on public.medidas
  for delete using (auth.uid() = dono);


-- ---------------------------------------------------------------------
-- 4. ACHADOS LOCALIZADOS  (feridas e dor marcadas no corpo)
--    A âncora continua sendo o (u,v) da pele — é o que faz a marca cair
--    no mesmo ponto anatômico em qualquer idade e qualquer porte.
-- ---------------------------------------------------------------------
create table if not exists public.achados (
  id          text        not null,
  dono        uuid        not null,
  paciente_id text        not null,
  tipo        text        not null,          -- 'ferida' | 'dor'
  titulo      text,
  regiao      text,
  etiologia   text,
  uv_u        double precision,
  uv_v        double precision,
  inicio      date,
  fechado     date,
  primary key (dono, paciente_id, id),
  foreign key (dono, paciente_id) references public.pacientes(dono, id) on delete cascade
);

alter table public.achados enable row level security;

drop policy if exists "achados: dono lê" on public.achados;
create policy "achados: dono lê"     on public.achados
  for select using (auth.uid() = dono);
drop policy if exists "achados: dono grava" on public.achados;
create policy "achados: dono grava"  on public.achados
  for insert with check (auth.uid() = dono);
drop policy if exists "achados: dono altera" on public.achados;
create policy "achados: dono altera" on public.achados
  for update using (auth.uid() = dono) with check (auth.uid() = dono);
drop policy if exists "achados: dono apaga" on public.achados;
create policy "achados: dono apaga"  on public.achados
  for delete using (auth.uid() = dono);


create table if not exists public.achado_registros (
  id          bigint      generated always as identity primary key,
  dono        uuid        not null,
  paciente_id text        not null,
  achado_id   text        not null,
  registrado_em timestamptz not null,
  campos      jsonb       not null default '{}'::jsonb,
  foto_path   text,                          -- caminho no bucket, não a imagem
  foreign key (dono, paciente_id, achado_id)
    references public.achados(dono, paciente_id, id) on delete cascade
);

create index if not exists achado_registros_busca
  on public.achado_registros (dono, paciente_id, achado_id, registrado_em desc);

-- mesma razao do indice unico das medidas: o reenvio nao pode duplicar
-- o curativo de uma mesma data.
create unique index if not exists achado_registros_unico
  on public.achado_registros (dono, paciente_id, achado_id, registrado_em);

alter table public.achado_registros enable row level security;

drop policy if exists "registros: dono lê" on public.achado_registros;
create policy "registros: dono lê"     on public.achado_registros
  for select using (auth.uid() = dono);
drop policy if exists "registros: dono grava" on public.achado_registros;
create policy "registros: dono grava"  on public.achado_registros
  for insert with check (auth.uid() = dono);
drop policy if exists "registros: dono altera" on public.achado_registros;
create policy "registros: dono altera" on public.achado_registros
  for update using (auth.uid() = dono) with check (auth.uid() = dono);
drop policy if exists "registros: dono apaga" on public.achado_registros;
create policy "registros: dono apaga"  on public.achado_registros
  for delete using (auth.uid() = dono);


-- ---------------------------------------------------------------------
-- 5. ARQUIVOS  (foto de ferida, PDF de exame)
--
--    No Firebase isto não era possível de graça: o Cloud Storage passou
--    a exigir o plano pago, e desde 3 de fevereiro de 2026 projetos fora
--    dele perdem acesso ao bucket. Foi por isso que a foto acabou
--    espremida dentro do Firestore, reduzida a 640 px.
--
--    Aqui o arquivo vai para o Storage, com 1 GB no plano gratuito, e a
--    tabela guarda só o caminho.
--
--    A convenção de caminho é  <uid>/<paciente>/<arquivo>  e as
--    políticas abaixo conferem a PRIMEIRA PASTA contra o uid de quem
--    pede. Sem isso o bucket ficaria aberto entre usuários.
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('clinico', 'clinico', false)
on conflict (id) do nothing;

drop policy if exists "arquivo: dono lê" on storage.objects;
create policy "arquivo: dono lê" on storage.objects
  for select using (
    bucket_id = 'clinico' and (storage.foldername(name))[1] = auth.uid()::text
  );
drop policy if exists "arquivo: dono envia" on storage.objects;
create policy "arquivo: dono envia" on storage.objects
  for insert with check (
    bucket_id = 'clinico' and (storage.foldername(name))[1] = auth.uid()::text
  );
drop policy if exists "arquivo: dono altera" on storage.objects;
create policy "arquivo: dono altera" on storage.objects
  for update using (
    bucket_id = 'clinico' and (storage.foldername(name))[1] = auth.uid()::text
  );
drop policy if exists "arquivo: dono apaga" on storage.objects;
create policy "arquivo: dono apaga" on storage.objects
  for delete using (
    bucket_id = 'clinico' and (storage.foldername(name))[1] = auth.uid()::text
  );


-- ---------------------------------------------------------------------
-- 6. CARIMBO DE ALTERAÇÃO
--    O app decide o que é mais novo comparando datas. Deixar isso para o
--    banco evita o problema que já apareceu uma vez: dado local mais
--    novo sendo apagado por uma cópia antiga da nuvem.
-- ---------------------------------------------------------------------
create or replace function public.toca_atualizado()
returns trigger language plpgsql as $$
begin
  new.atualizado = now();
  return new;
end $$;

drop trigger if exists t_pacientes_atualizado on public.pacientes;
create trigger t_pacientes_atualizado before update on public.pacientes
  for each row execute function public.toca_atualizado();

drop trigger if exists t_dados_atualizado on public.dados;
create trigger t_dados_atualizado before update on public.dados
  for each row execute function public.toca_atualizado();


-- =====================================================================
--  CONFERÊNCIA — rode isto depois e confirme que todas dizem true.
--  Se alguma vier false, aquela tabela está aberta: pare e corrija.
-- =====================================================================
select
  schemaname || '.' || tablename as tabela,
  rowsecurity                    as rls_ativa,
  (select count(*) from pg_policies p
    where p.schemaname = t.schemaname and p.tablename = t.tablename) as politicas
from pg_tables t
where schemaname = 'public'
  and tablename in ('pacientes','dados','medidas','achados','achado_registros')
order by tablename;
