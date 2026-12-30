-- =====================================================================
--  BuscAqui — configuração do banco de dados (Supabase)
--  Como usar: Supabase > SQL Editor > New query > cole TUDO > Run
--  Pode rodar mais de uma vez sem problema (não apaga dados).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. TABELAS
-- ---------------------------------------------------------------------

-- Perfil de cada pessoa cadastrada (candidato, empresa ou profissional)
create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  role        text not null default 'candidato'
              check (role in ('candidato','empresa','profissional')),
  full_name   text not null default '',
  phone       text,
  email       text,
  avatar_url  text,
  city        text,
  created_at  timestamptz not null default now()
);

-- Currículo do candidato
create table if not exists public.resumes (
  user_id       uuid primary key references public.profiles(id) on delete cascade,
  headline      text,
  city          text,
  about         text,
  experiences   jsonb  not null default '[]'::jsonb,
  education     jsonb  not null default '[]'::jsonb,
  skills        text[] not null default '{}',
  certificates  jsonb  not null default '[]'::jsonb,
  pdf_path      text,
  updated_at    timestamptz not null default now()
);

-- Empresas (owner_id vazio = empresa de exemplo)
create table if not exists public.companies (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid unique references public.profiles(id) on delete cascade,
  name        text not null,
  cnpj        text,
  address     text,
  city        text,
  segment     text,
  logo_url    text,
  about       text,
  phone       text,
  email       text,
  instagram   text,
  linkedin    text,
  website     text,
  created_at  timestamptz not null default now()
);

-- Vagas de emprego
create table if not exists public.jobs (
  id            uuid primary key default gen_random_uuid(),
  company_id    uuid not null references public.companies(id) on delete cascade,
  title         text not null,
  description   text,
  category      text,
  modality      text check (modality in ('Presencial','Híbrido','Remoto')),
  salary_min    numeric,
  salary_max    numeric,
  benefits      text,
  requirements  text,
  location      text,
  status        text not null default 'aberta' check (status in ('aberta','encerrada')),
  views         integer not null default 0,
  created_at    timestamptz not null default now()
);

-- Candidaturas
create table if not exists public.applications (
  id              uuid primary key default gen_random_uuid(),
  job_id          uuid not null references public.jobs(id) on delete cascade,
  candidate_id    uuid not null references public.profiles(id) on delete cascade,
  status          text not null default 'enviada'
                  check (status in ('enviada','em_analise','entrevista','aprovada','recusada')),
  interview_at    timestamptz,
  interview_note  text,
  created_at      timestamptz not null default now(),
  unique (job_id, candidate_id)
);

-- Vagas favoritas
create table if not exists public.favorites (
  user_id     uuid not null references public.profiles(id) on delete cascade,
  job_id      uuid not null references public.jobs(id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (user_id, job_id)
);

-- Profissionais autônomos (user_id vazio = profissional de exemplo)
create table if not exists public.professionals (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid unique references public.profiles(id) on delete cascade,
  name        text not null,
  phone       text,
  city        text,
  about       text,
  services    jsonb not null default '[]'::jsonb,   -- [{ "categoria": "...", "descricao": "..." }]
  price       text,
  avatar_url  text,
  created_at  timestamptz not null default now()
);

-- Empresas também podem divulgar serviços (ex.: oficina mecânica). Nesse caso
-- o registro fica ligado à empresa e usa o nome, a logo e o endereço dela.
alter table public.professionals add column if not exists company_id uuid unique
  references public.companies(id) on delete cascade;
alter table public.professionals add column if not exists address text;

-- Pedidos de serviço publicados por qualquer usuário
create table if not exists public.service_requests (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid references public.profiles(id) on delete cascade,
  title        text not null,
  category     text,
  description  text,
  city         text,
  phone        text,
  status       text not null default 'aberto' check (status in ('aberto','fechado')),
  created_at   timestamptz not null default now()
);

create index if not exists jobs_company_idx        on public.jobs(company_id);
create index if not exists jobs_status_idx         on public.jobs(status);
create index if not exists applications_job_idx    on public.applications(job_id);
create index if not exists applications_cand_idx   on public.applications(candidate_id);

-- ---------------------------------------------------------------------
-- 2. CRIAR PERFIL AUTOMATICAMENTE NO CADASTRO
-- ---------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_role text := new.raw_user_meta_data->>'role';
begin
  if v_role is null or v_role not in ('candidato','empresa','profissional') then
    v_role := 'candidato';
  end if;

  insert into public.profiles (id, role, full_name, phone, email)
  values (
    new.id,
    v_role,
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    new.raw_user_meta_data->>'phone',
    new.email
  )
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------
-- 3. FUNÇÕES DE APOIO PARA AS REGRAS DE SEGURANÇA
-- ---------------------------------------------------------------------
create or replace function public.is_company_owner(cid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from companies c where c.id = cid and c.owner_id = auth.uid());
$$;

create or replace function public.owns_job(jid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from jobs j join companies c on c.id = j.company_id
    where j.id = jid and c.owner_id = auth.uid()
  );
$$;

create or replace function public.has_applied(jid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from applications a where a.job_id = jid and a.candidate_id = auth.uid());
$$;

-- A empresa logada pode ver este candidato? (só se ele se candidatou a uma vaga dela)
create or replace function public.candidate_applied_to_me(candidate text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1
    from applications a
    join jobs j      on j.id = a.job_id
    join companies c on c.id = j.company_id
    where a.candidate_id::text = candidate and c.owner_id = auth.uid()
  );
$$;

-- Conta uma visualização da vaga (usado no painel da empresa)
create or replace function public.increment_job_view(jid uuid)
returns void language sql security definer set search_path = public as $$
  update jobs set views = views + 1 where id = jid and status = 'aberta';
$$;

grant execute on function public.increment_job_view(uuid) to anon, authenticated;

-- ---------------------------------------------------------------------
-- 4. REGRAS DE SEGURANÇA (RLS)
-- ---------------------------------------------------------------------
alter table public.profiles          enable row level security;
alter table public.resumes           enable row level security;
alter table public.companies         enable row level security;
alter table public.jobs              enable row level security;
alter table public.applications      enable row level security;
alter table public.favorites         enable row level security;
alter table public.professionals     enable row level security;
alter table public.service_requests  enable row level security;

-- PROFILES
drop policy if exists "profiles_select" on public.profiles;
create policy "profiles_select" on public.profiles for select
  using (id = auth.uid() or public.candidate_applied_to_me(id::text));
drop policy if exists "profiles_update" on public.profiles;
create policy "profiles_update" on public.profiles for update
  using (id = auth.uid()) with check (id = auth.uid());

-- RESUMES
drop policy if exists "resumes_select" on public.resumes;
create policy "resumes_select" on public.resumes for select
  using (user_id = auth.uid() or public.candidate_applied_to_me(user_id::text));
drop policy if exists "resumes_insert" on public.resumes;
create policy "resumes_insert" on public.resumes for insert
  with check (user_id = auth.uid());
drop policy if exists "resumes_update" on public.resumes;
create policy "resumes_update" on public.resumes for update
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- COMPANIES (todos podem ver; só o dono edita)
drop policy if exists "companies_select" on public.companies;
create policy "companies_select" on public.companies for select using (true);
drop policy if exists "companies_insert" on public.companies;
create policy "companies_insert" on public.companies for insert
  with check (owner_id = auth.uid());
drop policy if exists "companies_update" on public.companies;
create policy "companies_update" on public.companies for update
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());
drop policy if exists "companies_delete" on public.companies;
create policy "companies_delete" on public.companies for delete
  using (owner_id = auth.uid());

-- JOBS (vagas abertas são públicas; a empresa vê e gerencia as suas)
drop policy if exists "jobs_select" on public.jobs;
create policy "jobs_select" on public.jobs for select
  using (status = 'aberta' or public.is_company_owner(company_id) or public.has_applied(id));
drop policy if exists "jobs_insert" on public.jobs;
create policy "jobs_insert" on public.jobs for insert
  with check (public.is_company_owner(company_id));
drop policy if exists "jobs_update" on public.jobs;
create policy "jobs_update" on public.jobs for update
  using (public.is_company_owner(company_id)) with check (public.is_company_owner(company_id));
drop policy if exists "jobs_delete" on public.jobs;
create policy "jobs_delete" on public.jobs for delete
  using (public.is_company_owner(company_id));

-- APPLICATIONS (candidato vê as suas; empresa vê as das suas vagas)
drop policy if exists "applications_select" on public.applications;
create policy "applications_select" on public.applications for select
  using (candidate_id = auth.uid() or public.owns_job(job_id));
drop policy if exists "applications_insert" on public.applications;
create policy "applications_insert" on public.applications for insert
  with check (candidate_id = auth.uid() and status = 'enviada');
drop policy if exists "applications_update" on public.applications;
create policy "applications_update" on public.applications for update
  using (public.owns_job(job_id)) with check (public.owns_job(job_id));
drop policy if exists "applications_delete" on public.applications;
create policy "applications_delete" on public.applications for delete
  using (candidate_id = auth.uid());

-- FAVORITES (cada um só mexe nos seus)
drop policy if exists "favorites_all" on public.favorites;
create policy "favorites_all" on public.favorites for all
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- PROFESSIONALS (todos podem ver; só o dono edita)
drop policy if exists "professionals_select" on public.professionals;
create policy "professionals_select" on public.professionals for select using (true);
drop policy if exists "professionals_insert" on public.professionals;
create policy "professionals_insert" on public.professionals for insert
  with check (user_id = auth.uid() and (company_id is null or public.is_company_owner(company_id)));
drop policy if exists "professionals_update" on public.professionals;
create policy "professionals_update" on public.professionals for update
  using (user_id = auth.uid()) with check (user_id = auth.uid() and (company_id is null or public.is_company_owner(company_id)));
drop policy if exists "professionals_delete" on public.professionals;
create policy "professionals_delete" on public.professionals for delete
  using (user_id = auth.uid());

-- SERVICE REQUESTS (usuários logados veem; só o autor edita)
drop policy if exists "requests_select" on public.service_requests;
create policy "requests_select" on public.service_requests for select
  using (auth.uid() is not null);
drop policy if exists "requests_insert" on public.service_requests;
create policy "requests_insert" on public.service_requests for insert
  with check (user_id = auth.uid());
drop policy if exists "requests_update" on public.service_requests;
create policy "requests_update" on public.service_requests for update
  using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "requests_delete" on public.service_requests;
create policy "requests_delete" on public.service_requests for delete
  using (user_id = auth.uid());

-- ---------------------------------------------------------------------
-- 5. PASTAS DE ARQUIVOS (Storage)
--    avatars e logos: públicas | curriculos: privada
--    Cada usuário só envia arquivos para a pasta com o próprio ID.
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', true),
       ('logos', 'logos', true),
       ('curriculos', 'curriculos', false)
on conflict (id) do nothing;

drop policy if exists "buscaqui_public_read" on storage.objects;
create policy "buscaqui_public_read" on storage.objects for select
  using (bucket_id in ('avatars','logos'));

drop policy if exists "buscaqui_resume_read" on storage.objects;
create policy "buscaqui_resume_read" on storage.objects for select
  using (
    bucket_id = 'curriculos'
    and (
      (storage.foldername(name))[1] = auth.uid()::text
      or public.candidate_applied_to_me((storage.foldername(name))[1])
    )
  );

drop policy if exists "buscaqui_upload_own" on storage.objects;
create policy "buscaqui_upload_own" on storage.objects for insert
  with check (
    bucket_id in ('avatars','logos','curriculos')
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "buscaqui_update_own" on storage.objects;
create policy "buscaqui_update_own" on storage.objects for update
  using (
    bucket_id in ('avatars','logos','curriculos')
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "buscaqui_delete_own" on storage.objects;
create policy "buscaqui_delete_own" on storage.objects for delete
  using (
    bucket_id in ('avatars','logos','curriculos')
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- ---------------------------------------------------------------------
-- 6. DADOS DE EXEMPLO (empresas, vagas e profissionais fictícios)
--    Para apagar: rode o arquivo supabase/remover-exemplos.sql. Ele grava 'exemplos_removidos' em app_settings
--    e, a partir daí, rodar este setup.sql de novo NÃO recria os exemplos (importante depois do lançamento).
-- ---------------------------------------------------------------------
do $exemplos$
declare v_removidos boolean := false;
begin
  if to_regclass('public.app_settings') is not null then
    execute $q$select exists (select 1 from public.app_settings where key = 'exemplos_removidos')$q$ into v_removidos;
  end if;
  if v_removidos then return; end if;

insert into public.companies (id, name, segment, city, address, about, phone, email, instagram) values
  ('00000000-0000-4000-a000-000000000001', 'Padaria Pão Dourado', 'Alimentação', 'Belo Horizonte - MG',
   'Rua das Flores, 120 - Centro', 'Padaria de bairro com 20 anos de tradição, pães artesanais e café da manhã.',
   '(31) 3333-0001', 'contato@paodourado.exemplo', '@paodourado'),
  ('00000000-0000-4000-a000-000000000002', 'Construtora Alicerce Forte', 'Construção Civil', 'Contagem - MG',
   'Av. Industrial, 900', 'Obras residenciais e comerciais com foco em segurança e qualidade.',
   '(31) 3333-0002', 'rh@alicerceforte.exemplo', '@alicerceforte'),
  ('00000000-0000-4000-a000-000000000003', 'Mercado Bom Preço', 'Comércio/Vendas', 'Belo Horizonte - MG',
   'Rua Itapecerica, 455 - Lagoinha', 'Supermercado de vizinhança com entrega em domicílio.',
   '(31) 3333-0003', 'vagas@bompreco.exemplo', '@mercadobompreco'),
  ('00000000-0000-4000-a000-000000000004', 'TechNorte Soluções', 'Tecnologia', 'Remoto',
   'Atendimento 100% online', 'Suporte de TI e sistemas para pequenas empresas.',
   '(31) 3333-0004', 'talentos@technorte.exemplo', '@technorte')
on conflict (id) do nothing;

insert into public.jobs (id, company_id, title, category, modality, salary_min, salary_max, location, description, requirements, benefits) values
  ('00000000-0000-4000-b000-000000000001', '00000000-0000-4000-a000-000000000001',
   'Atendente de Balcão', 'Atendimento', 'Presencial', 1600, 1900, 'Belo Horizonte - MG',
   'Atender clientes no balcão, organizar vitrines e operar o caixa quando necessário.',
   'Ensino médio completo. Gostar de lidar com pessoas.', 'Vale-transporte, alimentação no local, folga quinzenal aos domingos.'),
  ('00000000-0000-4000-b000-000000000002', '00000000-0000-4000-a000-000000000001',
   'Auxiliar de Padeiro', 'Alimentação', 'Presencial', 1700, 2100, 'Belo Horizonte - MG',
   'Apoiar o padeiro na produção de pães, bolos e salgados. Turno da madrugada.',
   'Experiência é um diferencial, mas ensinamos.', 'Adicional noturno, vale-transporte, cesta básica.'),
  ('00000000-0000-4000-b000-000000000003', '00000000-0000-4000-a000-000000000002',
   'Pedreiro', 'Construção Civil', 'Presencial', 2800, 3500, 'Contagem - MG',
   'Execução de alvenaria, reboco e assentamento de pisos em obras residenciais.',
   'Experiência comprovada de 2 anos.', 'Vale-transporte, café da manhã, plano odontológico.'),
  ('00000000-0000-4000-b000-000000000004', '00000000-0000-4000-a000-000000000002',
   'Auxiliar Administrativo de Obras', 'Administrativo', 'Híbrido', 2200, 2600, 'Contagem - MG',
   'Controle de materiais, notas fiscais e apoio ao engenheiro responsável.',
   'Excel básico. Ensino médio completo.', 'Vale-refeição, vale-transporte.'),
  ('00000000-0000-4000-b000-000000000005', '00000000-0000-4000-a000-000000000003',
   'Operador(a) de Caixa', 'Comércio/Vendas', 'Presencial', 1650, 1850, 'Belo Horizonte - MG',
   'Registro de compras, recebimento de pagamentos e atendimento cordial.',
   'Ensino médio completo. Disponibilidade aos finais de semana.', 'Vale-alimentação, vale-transporte, desconto nas compras.'),
  ('00000000-0000-4000-b000-000000000006', '00000000-0000-4000-a000-000000000003',
   'Entregador com Moto', 'Logística/Transporte', 'Presencial', 2000, 2600, 'Belo Horizonte - MG',
   'Entregas de compras para clientes da região.', 'CNH categoria A e moto própria.', 'Ajuda de custo com combustível.'),
  ('00000000-0000-4000-b000-000000000007', '00000000-0000-4000-a000-000000000004',
   'Técnico(a) de Suporte de TI', 'Tecnologia', 'Remoto', 2500, 3200, 'Remoto',
   'Atendimento a clientes por chat e telefone, instalação de sistemas e solução de problemas.',
   'Conhecimento em Windows e redes básicas.', 'Auxílio internet, plano de saúde, horário flexível.'),
  ('00000000-0000-4000-b000-000000000008', '00000000-0000-4000-a000-000000000004',
   'Assistente de Atendimento ao Cliente', 'Atendimento', 'Remoto', 1800, 2200, 'Remoto',
   'Responder clientes por WhatsApp e e-mail, registrar chamados e acompanhar soluções.',
   'Boa escrita em português.', 'Auxílio internet, day off no aniversário.')
on conflict (id) do nothing;

insert into public.professionals (id, name, phone, city, about, price, services) values
  ('00000000-0000-4000-c000-000000000001', 'João Eletricista', '(31) 99999-0001', 'Belo Horizonte - MG',
   'Eletricista há 15 anos. Instalações residenciais, troca de disjuntores e chuveiros.', 'A partir de R$ 80,00',
   '[{"categoria":"Eletricista","descricao":"Instalações e reparos residenciais"}]'),
  ('00000000-0000-4000-c000-000000000002', 'Maria Diarista', '(31) 99999-0002', 'Contagem - MG',
   'Limpeza residencial e pós-obra com capricho e pontualidade.', 'R$ 180,00 a diária',
   '[{"categoria":"Diarista / Limpeza","descricao":"Limpeza residencial"},{"categoria":"Diarista / Limpeza","descricao":"Limpeza pós-obra"}]'),
  ('00000000-0000-4000-c000-000000000003', 'Carlos Pinturas', '(31) 99999-0003', 'Belo Horizonte - MG',
   'Pintura interna e externa, textura e grafiato. Orçamento sem compromisso.', null,
   '[{"categoria":"Pintor","descricao":"Pintura residencial e comercial"},{"categoria":"Pedreiro","descricao":"Pequenos reparos"}]'),
  ('00000000-0000-4000-c000-000000000004', 'Ana Montagens', '(31) 99999-0004', 'Betim - MG',
   'Montagem e desmontagem de móveis, instalação de prateleiras e cortinas.', 'A partir de R$ 60,00',
   '[{"categoria":"Montador de móveis","descricao":"Montagem de móveis em geral"}]')
on conflict (id) do nothing;
end
$exemplos$;

-- ---------------------------------------------------------------------
-- 7. ADMINISTRADOR, PLANOS E PAGAMENTOS (Pix manual)
-- ---------------------------------------------------------------------
-- Quem é admin: só quem tiver is_admin = true. Isso NÃO pode ser feito pelo
-- site; é marcado uma única vez aqui no SQL Editor (veja o fim deste bloco).
alter table public.profiles add column if not exists is_admin boolean not null default false;
alter table public.profiles add column if not exists blocked  boolean not null default false;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select is_admin from profiles where id = auth.uid()), false);
$$;
grant execute on function public.is_admin() to anon, authenticated;

-- Pelo site, só o admin muda is_admin e blocked (o SQL Editor continua podendo)
create or replace function public.protect_profile_flags()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.is_admin := old.is_admin;
    new.blocked  := old.blocked;
  end if;
  return new;
end;
$$;
drop trigger if exists protect_profile_flags on public.profiles;
create trigger protect_profile_flags before update on public.profiles
  for each row execute function public.protect_profile_flags();

-- Assinaturas de planos
create table if not exists public.subscriptions (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references public.profiles(id) on delete cascade,
  plan          text not null check (plan in ('basico','profissional','autonomo_destaque')),
  price         numeric not null default 0,
  status        text not null default 'pendente'
                check (status in ('pendente','ativa','recusada','cancelada')),
  starts_at     timestamptz,
  ends_at       timestamptz,
  note          text,
  created_at    timestamptz not null default now(),
  confirmed_at  timestamptz
);
create index if not exists subscriptions_user_idx on public.subscriptions(user_id);

create or replace function public.plan_price(p text)
returns numeric language sql immutable as $$
  select case p when 'basico' then 29.90 when 'profissional' then 49.90
                when 'autonomo_destaque' then 14.90 end;
$$;

-- Usuário comum só pede plano (fica "pendente") ou cancela um pedido pendente.
-- Preço sempre vem da tabela acima, nunca do site.
create or replace function public.subscriptions_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_role text;
begin
  if tg_op = 'INSERT' then
    new.price := public.plan_price(new.plan);
  end if;
  if auth.uid() is null or public.is_admin() then
    return new;
  end if;
  if tg_op = 'INSERT' then
    select role into v_role from profiles where id = new.user_id;
    if (v_role = 'empresa' and new.plan not in ('basico','profissional'))
       or (v_role = 'profissional' and new.plan <> 'autonomo_destaque')
       or v_role not in ('empresa','profissional') then
      raise exception 'Este plano não está disponível para o seu perfil.';
    end if;
    new.status := 'pendente'; new.starts_at := null; new.ends_at := null;
    new.confirmed_at := null; new.note := null;
    return new;
  end if;
  -- UPDATE feito pelo próprio usuário: só cancelar pedido pendente
  if old.status = 'pendente' and new.status = 'cancelada' then
    new := old; new.status := 'cancelada';
    return new;
  end if;
  raise exception 'Somente o administrador pode alterar assinaturas.';
end;
$$;
drop trigger if exists subscriptions_guard on public.subscriptions;
create trigger subscriptions_guard before insert or update on public.subscriptions
  for each row execute function public.subscriptions_guard();

-- Plano ativo de um usuário (null = nenhum)
create or replace function public.active_plan(uid uuid)
returns text language sql stable security definer set search_path = public as $$
  select plan from subscriptions
  where user_id = uid and status = 'ativa' and now() >= starts_at and now() < ends_at
  order by case plan when 'profissional' then 1 when 'basico' then 2 else 3 end
  limit 1;
$$;
grant execute on function public.active_plan(uuid) to anon, authenticated;

-- Quem está em destaque agora (usado para ordenar a lista de serviços)
create or replace function public.featured_users()
returns table (user_id uuid, plan text) language sql stable security definer set search_path = public as $$
  select distinct on (s.user_id) s.user_id, s.plan from subscriptions s
  where s.status = 'ativa' and now() >= s.starts_at and now() < s.ends_at
  order by s.user_id, case s.plan when 'profissional' then 1 when 'basico' then 2 else 3 end;
$$;
grant execute on function public.featured_users() to anon, authenticated;

-- Admin confirma o Pix: o plano vale 30 dias (somados ao que ainda restar)
create or replace function public.confirm_subscription(sid uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_user uuid; v_start timestamptz;
begin
  if not public.is_admin() then raise exception 'Apenas o administrador.'; end if;
  select user_id into v_user from subscriptions where id = sid and status = 'pendente';
  if v_user is null then raise exception 'Pedido não encontrado ou já analisado.'; end if;
  select greatest(now(), coalesce(max(ends_at), now())) into v_start
    from subscriptions where user_id = v_user and status = 'ativa';
  update subscriptions set status = 'ativa', starts_at = v_start,
    ends_at = v_start + interval '30 days', confirmed_at = now()
  where id = sid;
end;
$$;
grant execute on function public.confirm_subscription(uuid) to authenticated;

-- Admin dá um plano direto (cortesia, acerto manual etc.)
create or replace function public.admin_grant_plan(uid uuid, p text, days int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Apenas o administrador.'; end if;
  insert into subscriptions (user_id, plan, status, starts_at, ends_at, confirmed_at, note)
  values (uid, p, 'ativa', now(), now() + make_interval(days => days), now(), 'Concedido pelo admin');
end;
$$;
grant execute on function public.admin_grant_plan(uuid, text, int) to authenticated;

-- Empresas: 30 dias grátis a partir do cadastro; depois precisa de plano.
-- Básico: até 5 vagas por mês. Profissional (e o teste): sem limite.
create or replace function public.company_can_publish(cid uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare v_owner uuid; v_created timestamptz; v_plan text; v_count int;
begin
  select owner_id, created_at into v_owner, v_created from companies where id = cid;
  if v_owner is null then return 'ok'; end if;              -- empresas de exemplo
  if v_created > now() - interval '30 days' then return 'ok'; end if;
  v_plan := public.active_plan(v_owner);
  if v_plan = 'profissional' then return 'ok'; end if;
  if v_plan = 'basico' then
    select count(*) into v_count from jobs
    where company_id = cid
      and created_at >= (date_trunc('month', now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo');
    if v_count < 5 then return 'ok'; end if;
    return 'limite';
  end if;
  return 'sem_plano';
end;
$$;
grant execute on function public.company_can_publish(uuid) to authenticated;

create or replace function public.jobs_check_plan()
returns trigger language plpgsql security definer set search_path = public as $$
declare v text;
begin
  if auth.uid() is null or public.is_admin() then return new; end if;
  v := public.company_can_publish(new.company_id);
  if v = 'limite' then
    raise exception 'LIMITE_VAGAS: o plano Básico permite até 5 vagas por mês.';
  elsif v = 'sem_plano' then
    raise exception 'PLANO_NECESSARIO: o teste grátis de 30 dias terminou. Escolha um plano para publicar vagas.';
  end if;
  return new;
end;
$$;
drop trigger if exists jobs_check_plan on public.jobs;
create trigger jobs_check_plan before insert on public.jobs
  for each row execute function public.jobs_check_plan();

-- Divulgar serviços da empresa também exige teste grátis ou plano ativo
create or replace function public.professionals_check_plan()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.company_id is null or auth.uid() is null or public.is_admin() then return new; end if;
  if public.company_can_publish(new.company_id) = 'sem_plano' then
    raise exception 'PLANO_NECESSARIO: o teste grátis de 30 dias terminou. Escolha um plano para divulgar os serviços.';
  end if;
  return new;
end;
$$;
drop trigger if exists professionals_check_plan on public.professionals;
create trigger professionals_check_plan before insert on public.professionals
  for each row execute function public.professionals_check_plan();

-- Configurações do site (chave Pix e nome de quem recebe)
create table if not exists public.app_settings (
  key   text primary key,
  value text not null default ''
);
insert into public.app_settings (key, value) values ('pix_chave', ''), ('pix_nome', '')
on conflict (key) do nothing;

alter table public.subscriptions enable row level security;
alter table public.app_settings  enable row level security;

drop policy if exists "subs_select" on public.subscriptions;
create policy "subs_select" on public.subscriptions for select
  using (user_id = auth.uid() or public.is_admin());
drop policy if exists "subs_insert" on public.subscriptions;
create policy "subs_insert" on public.subscriptions for insert
  with check (user_id = auth.uid() or public.is_admin());
drop policy if exists "subs_update" on public.subscriptions;
create policy "subs_update" on public.subscriptions for update
  using (user_id = auth.uid() or public.is_admin());
drop policy if exists "subs_delete" on public.subscriptions;
create policy "subs_delete" on public.subscriptions for delete
  using (public.is_admin());

drop policy if exists "settings_select" on public.app_settings;
create policy "settings_select" on public.app_settings for select
  using (auth.uid() is not null);
drop policy if exists "settings_admin" on public.app_settings;
create policy "settings_admin" on public.app_settings for all
  using (public.is_admin()) with check (public.is_admin());

-- O admin vê e modera tudo
drop policy if exists "profiles_admin_select" on public.profiles;
create policy "profiles_admin_select" on public.profiles for select using (public.is_admin());
drop policy if exists "profiles_admin_update" on public.profiles;
create policy "profiles_admin_update" on public.profiles for update
  using (public.is_admin()) with check (public.is_admin());
drop policy if exists "companies_admin_update" on public.companies;
create policy "companies_admin_update" on public.companies for update
  using (public.is_admin()) with check (public.is_admin());
drop policy if exists "jobs_admin_select" on public.jobs;
create policy "jobs_admin_select" on public.jobs for select using (public.is_admin());
drop policy if exists "jobs_admin_delete" on public.jobs;
create policy "jobs_admin_delete" on public.jobs for delete using (public.is_admin());
drop policy if exists "professionals_admin_delete" on public.professionals;
create policy "professionals_admin_delete" on public.professionals for delete using (public.is_admin());
drop policy if exists "requests_admin_delete" on public.service_requests;
create policy "requests_admin_delete" on public.service_requests for delete using (public.is_admin());

-- ---------- Documentos: CNPJ (empresas) e CPF (autônomos) ----------
create or replace function public.only_digits(t text)
returns text language sql immutable as $$ select regexp_replace(coalesce(t, ''), '\D', '', 'g') $$;

create or replace function public.valid_cpf(t text)
returns boolean language plpgsql immutable as $$
declare d text := public.only_digits(t); s int; r int; i int;
begin
  if length(d) <> 11 or d ~ '^(\d)\1{10}$' then return false; end if;
  for k in 9..10 loop
    s := 0;
    for i in 1..k loop s := s + substr(d, i, 1)::int * (k + 2 - i); end loop;
    r := (s * 10) % 11; if r = 10 then r := 0; end if;
    if r <> substr(d, k + 1, 1)::int then return false; end if;
  end loop;
  return true;
end;
$$;

create or replace function public.valid_cnpj(t text)
returns boolean language plpgsql immutable as $$
declare d text := public.only_digits(t); w int[]; s int; r int; i int;
begin
  if length(d) <> 14 or d ~ '^(\d)\1{13}$' then return false; end if;
  w := array[5,4,3,2,9,8,7,6,5,4,3,2];
  s := 0; for i in 1..12 loop s := s + substr(d, i, 1)::int * w[i]; end loop;
  r := s % 11; r := case when r < 2 then 0 else 11 - r end;
  if r <> substr(d, 13, 1)::int then return false; end if;
  w := array[6,5,4,3,2,9,8,7,6,5,4,3,2];
  s := 0; for i in 1..13 loop s := s + substr(d, i, 1)::int * w[i]; end loop;
  r := s % 11; r := case when r < 2 then 0 else 11 - r end;
  return r = substr(d, 14, 1)::int;
end;
$$;

alter table public.profiles  add column if not exists cpf text;
alter table public.companies add column if not exists cnpj_check jsonb;   -- resultado da verificação (só o admin grava)

-- Limpeza antes das regras de "um cadastro por documento": CNPJ inválido (ex.: 11.111.111/1111-11)
-- ou repetido vira vazio. Nada é apagado; a empresa só precisa informar um CNPJ válido de novo.
update public.companies set cnpj = null
where coalesce(cnpj, '') <> '' and not public.valid_cnpj(cnpj);
update public.companies c set cnpj = null
where coalesce(c.cnpj, '') <> '' and exists (
  select 1 from public.companies o
  where o.id <> c.id and public.only_digits(o.cnpj) = public.only_digits(c.cnpj)
    and (o.created_at, o.id) < (c.created_at, c.id));
update public.profiles set cpf = null
where coalesce(cpf, '') <> '' and not public.valid_cpf(cpf);

create unique index if not exists profiles_cpf_uniq on public.profiles (public.only_digits(cpf))
  where cpf is not null and cpf <> '';
create unique index if not exists companies_cnpj_uniq on public.companies (public.only_digits(cnpj))
  where cnpj is not null and cnpj <> '';

-- CPF: precisa ser válido e, depois de salvo, só o admin troca
create or replace function public.protect_profile_flags()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.is_admin := old.is_admin;
    new.blocked  := old.blocked;
    if coalesce(old.cpf, '') <> '' then new.cpf := old.cpf; end if;
  end if;
  if coalesce(new.cpf, '') <> '' and coalesce(new.cpf, '') is distinct from coalesce(old.cpf, '') then
    if not public.valid_cpf(new.cpf) then raise exception 'CPF_INVALIDO: confira o CPF digitado.'; end if;
  end if;
  return new;
end;
$$;

-- Teste grátis: uma vez por CNPJ, para sempre (mesmo se a empresa for apagada)
create table if not exists public.trial_registry (
  cnpj        text primary key,
  started_at  timestamptz not null default now()
);
alter table public.trial_registry enable row level security;
drop policy if exists "trial_admin" on public.trial_registry;
create policy "trial_admin" on public.trial_registry for select using (public.is_admin());

-- CNPJ: obrigatório, válido, único e travado depois de salvo (só o admin troca)
create or replace function public.companies_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if tg_op = 'UPDATE' then
      if coalesce(old.cnpj, '') <> '' then new.cnpj := old.cnpj; end if;
      new.cnpj_check := old.cnpj_check;
    else
      new.cnpj_check := null;
    end if;
    if not public.valid_cnpj(new.cnpj) then
      raise exception 'CNPJ_INVALIDO: informe um CNPJ válido.';
    end if;
  end if;
  if coalesce(new.cnpj, '') <> '' then
    insert into trial_registry (cnpj, started_at)
    values (public.only_digits(new.cnpj), coalesce(new.created_at, now()))
    on conflict (cnpj) do nothing;
  end if;
  return new;
end;
$$;
drop trigger if exists companies_guard on public.companies;
create trigger companies_guard before insert or update on public.companies
  for each row execute function public.companies_guard();

-- Empresas que já tinham CNPJ válido entram no registro do teste grátis (pela data do cadastro)
insert into public.trial_registry (cnpj, started_at)
select public.only_digits(cnpj), min(created_at) from public.companies
where coalesce(cnpj, '') <> '' and public.valid_cnpj(cnpj)
group by public.only_digits(cnpj)
on conflict (cnpj) do nothing;

-- Quando termina o teste grátis da empresa
create or replace function public.company_trial_ends(cid uuid)
returns timestamptz language sql stable security definer set search_path = public as $$
  select coalesce(
    (select t.started_at from trial_registry t join companies c on t.cnpj = public.only_digits(c.cnpj) where c.id = cid),
    (select created_at from companies where id = cid)
  ) + interval '30 days';
$$;
grant execute on function public.company_trial_ends(uuid) to authenticated;

-- Agora conta o teste pelo CNPJ (e não pela data do cadastro)
create or replace function public.company_can_publish(cid uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare v_owner uuid; v_plan text; v_count int;
begin
  select owner_id into v_owner from companies where id = cid;
  if v_owner is null then return 'ok'; end if;              -- empresas de exemplo
  if now() < public.company_trial_ends(cid) then return 'ok'; end if;
  v_plan := public.active_plan(v_owner);
  if v_plan = 'profissional' then return 'ok'; end if;
  if v_plan = 'basico' then
    select count(*) into v_count from jobs
    where company_id = cid
      and created_at >= (date_trunc('month', now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo');
    if v_count < 5 then return 'ok'; end if;
    return 'limite';
  end if;
  return 'sem_plano';
end;
$$;

-- Empresa "em dia": teste grátis ou plano ativo
create or replace function public.company_active(cid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.company_can_publish(cid) <> 'sem_plano';
$$;
grant execute on function public.company_active(uuid) to anon, authenticated;

-- Autônomo precisa de CPF para divulgar o perfil
create or replace function public.professionals_check_plan()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.is_admin() then return new; end if;
  if new.company_id is null then
    if coalesce((select cpf from profiles where id = new.user_id), '') = '' then
      raise exception 'CPF_NECESSARIO: informe seu CPF para divulgar seus serviços.';
    end if;
    return new;
  end if;
  if tg_op = 'INSERT' and public.company_can_publish(new.company_id) = 'sem_plano' then
    raise exception 'PLANO_NECESSARIO: o teste grátis de 30 dias terminou. Escolha um plano para divulgar os serviços.';
  end if;
  -- Teste grátis e Básico: até 3 serviços. Profissional: sem limite.
  if jsonb_array_length(coalesce(new.services, '[]'::jsonb)) > 3
     and public.active_plan(new.user_id) is distinct from 'profissional'
     and (tg_op = 'INSERT' or new.services is distinct from old.services) then
    raise exception 'LIMITE_SERVICOS: seu plano permite até 3 serviços. No plano Profissional, são ilimitados.';
  end if;
  return new;
end;
$$;
drop trigger if exists professionals_check_plan on public.professionals;
create trigger professionals_check_plan before insert or update on public.professionals
  for each row execute function public.professionals_check_plan();

-- Plano vencido: vagas e divulgação ficam PAUSADAS (escondidas), nada é apagado.
-- Voltam sozinhas quando o pagamento é confirmado.
drop policy if exists "jobs_select" on public.jobs;
create policy "jobs_select" on public.jobs for select
  using ((status = 'aberta' and public.company_active(company_id))
         or public.is_company_owner(company_id) or public.has_applied(id));
drop policy if exists "professionals_select" on public.professionals;
create policy "professionals_select" on public.professionals for select
  using (company_id is null or public.company_active(company_id) or user_id = auth.uid());

-- ---------- Sugestões e feedbacks dos usuários ----------
-- O usuário só ENVIA (não vê o histórico). Só o admin lê, anota e marca como lida/resolvida.
create table if not exists public.feedbacks (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid references public.profiles(id) on delete set null,
  role        text,
  kind        text not null default 'sugestao' check (kind in ('sugestao','problema','elogio','outro')),
  message     text not null check (char_length(message) between 5 and 1000),
  status      text not null default 'nova' check (status in ('nova','lida','resolvida')),
  admin_note  text,
  created_at  timestamptz not null default now()
);
create index if not exists feedbacks_created_idx on public.feedbacks(created_at desc);

create or replace function public.feedbacks_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.is_admin() then return new; end if;
  -- quem envia é sempre o próprio usuário; status e anotação são do admin
  new.user_id := auth.uid();
  new.role := (select role from profiles where id = auth.uid());
  new.status := 'nova'; new.admin_note := null; new.created_at := now();
  if (select count(*) from feedbacks where user_id = auth.uid() and created_at > now() - interval '1 day') >= 5 then
    raise exception 'LIMITE_SUGESTOES: você já enviou 5 mensagens hoje. Tente de novo amanhã.';
  end if;
  return new;
end;
$$;
drop trigger if exists feedbacks_guard on public.feedbacks;
create trigger feedbacks_guard before insert on public.feedbacks
  for each row execute function public.feedbacks_guard();

alter table public.feedbacks enable row level security;
drop policy if exists "feedbacks_insert" on public.feedbacks;
create policy "feedbacks_insert" on public.feedbacks for insert
  with check (auth.uid() is not null);
drop policy if exists "feedbacks_admin" on public.feedbacks;
create policy "feedbacks_admin" on public.feedbacks for all
  using (public.is_admin()) with check (public.is_admin());

-- ---------- CPF guardado à parte (LGPD) ----------
-- A empresa que recebe uma candidatura pode ler o perfil do candidato. Para o CPF não ir junto,
-- ele fica numa tabela própria que só o dono e o admin leem. A coluna profiles.cpf fica sempre vazia.
create table if not exists public.user_docs (
  user_id     uuid primary key references public.profiles(id) on delete cascade,
  cpf         text not null,
  created_at  timestamptz not null default now()
);
create unique index if not exists user_docs_cpf_uniq on public.user_docs (public.only_digits(cpf));

-- Muda os CPFs que ainda estão no perfil para a tabela nova (uma vez; nas próximas execuções não há nada)
insert into public.user_docs (user_id, cpf)
select id, cpf from public.profiles
where coalesce(cpf, '') <> '' and public.valid_cpf(cpf)
on conflict do nothing;
update public.profiles set cpf = null where cpf is not null;

create or replace function public.user_docs_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not public.valid_cpf(new.cpf) then raise exception 'CPF_INVALIDO: confira o CPF digitado.'; end if;
  if auth.uid() is not null and not public.is_admin() then
    if tg_op = 'UPDATE' then raise exception 'Para corrigir o CPF, fale com o suporte do BuscAqui.'; end if;
    if new.user_id is distinct from auth.uid() then raise exception 'Você só pode informar o seu próprio CPF.'; end if;
    new.created_at := now();
  end if;
  return new;
end;
$$;
drop trigger if exists user_docs_guard on public.user_docs;
create trigger user_docs_guard before insert or update on public.user_docs
  for each row execute function public.user_docs_guard();

alter table public.user_docs enable row level security;
drop policy if exists "user_docs_select" on public.user_docs;
create policy "user_docs_select" on public.user_docs for select
  using (user_id = auth.uid() or public.is_admin());
drop policy if exists "user_docs_insert" on public.user_docs;
create policy "user_docs_insert" on public.user_docs for insert
  with check (user_id = auth.uid() or public.is_admin());
drop policy if exists "user_docs_admin" on public.user_docs;
create policy "user_docs_admin" on public.user_docs for update
  using (public.is_admin()) with check (public.is_admin());
drop policy if exists "user_docs_admin_delete" on public.user_docs;
create policy "user_docs_admin_delete" on public.user_docs for delete using (public.is_admin());

-- ---------- Aceite dos termos de uso e da política de privacidade (LGPD) ----------
-- O cadastro envia terms_version (data da versão dos textos); a data do aceite fica no perfil.
alter table public.profiles add column if not exists terms_accepted_at timestamptz;
alter table public.profiles add column if not exists terms_version text;

-- Cria o perfil no cadastro (versão final desta função)
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_role  text := new.raw_user_meta_data->>'role';
  v_terms text := left(nullif(new.raw_user_meta_data->>'terms_version', ''), 20);
begin
  if v_role is null or v_role not in ('candidato','empresa','profissional') then
    v_role := 'candidato';
  end if;
  insert into public.profiles (id, role, full_name, phone, email, terms_version, terms_accepted_at)
  values (
    new.id, v_role,
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    new.raw_user_meta_data->>'phone',
    new.email,
    v_terms,
    case when v_terms is not null then now() end
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

-- profiles.cpf não é mais usado: fica sempre vazio; aceite dos termos travado (versão final desta função)
create or replace function public.protect_profile_flags()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.is_admin := old.is_admin;
    new.blocked  := old.blocked;
    new.terms_accepted_at := old.terms_accepted_at;  -- o aceite não pode ser mudado pelo usuário
    new.terms_version     := old.terms_version;
  end if;
  new.cpf := null;
  return new;
end;
$$;

-- Autônomo precisa de CPF (agora em user_docs) para divulgar (versão final desta função)
create or replace function public.professionals_check_plan()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.is_admin() then return new; end if;
  if new.company_id is null then
    if not exists (select 1 from user_docs where user_id = new.user_id) then
      raise exception 'CPF_NECESSARIO: informe seu CPF para divulgar seus serviços.';
    end if;
    return new;
  end if;
  if tg_op = 'INSERT' and public.company_can_publish(new.company_id) = 'sem_plano' then
    raise exception 'PLANO_NECESSARIO: o teste grátis de 30 dias terminou. Escolha um plano para divulgar os serviços.';
  end if;
  if jsonb_array_length(coalesce(new.services, '[]'::jsonb)) > 3
     and public.active_plan(new.user_id) is distinct from 'profissional'
     and (tg_op = 'INSERT' or new.services is distinct from old.services) then
    raise exception 'LIMITE_SERVICOS: seu plano permite até 3 serviços. No plano Profissional, são ilimitados.';
  end if;
  return new;
end;
$$;

-- ---------- Excluir minha conta (LGPD) ----------
-- Apaga a conta de quem está logado. Tudo ligado ao perfil sai junto (on delete cascade): currículo, CPF,
-- candidaturas, favoritos, perfil profissional, empresa, vagas, pedidos de serviço e de plano.
-- Ficam: trial_registry (CNPJ que já usou o teste) e feedbacks (sem o nome, user_id vira nulo).
-- Os arquivos (foto, logo, PDF) o site apaga antes, pela API do Storage.
create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Entre na sua conta para excluí-la.'; end if;
  if public.is_admin() then raise exception 'A conta de administrador não pode ser excluída pelo site.'; end if;
  delete from auth.users where id = v_uid;
end;
$$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

-- ---------- Promoção de lançamento e prazo de cada vaga ----------
-- app_settings 'promo_ate' = último dia da promoção (AAAA-MM-DD, horário de Brasília; vazio = sem promoção).
-- Durante a promoção, qualquer empresa publica vagas grátis; cada uma fica 30 dias no ar (jobs.paid_until).
-- jobs.paid_until: a vaga aparece até essa data mesmo sem plano/teste (promoção agora; vaga avulsa depois).
alter table public.jobs add column if not exists paid_until timestamptz;

create or replace function public.promo_ends()
returns timestamptz language sql stable security definer set search_path = public as $$
  select case when value ~ '^\d{4}-\d{2}-\d{2}$'
    then ((value::date + 1)::timestamp at time zone 'America/Sao_Paulo') end
  from app_settings where key = 'promo_ate';
$$;
grant execute on function public.promo_ends() to anon, authenticated;

create or replace function public.promo_active()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(now() < public.promo_ends(), false);
$$;
grant execute on function public.promo_active() to anon, authenticated;

-- Publicar vaga (versão final desta função): na promoção, sempre pode e a vaga ganha 30 dias no ar
create or replace function public.jobs_check_plan()
returns trigger language plpgsql security definer set search_path = public as $$
declare v text;
begin
  if auth.uid() is null or public.is_admin() then return new; end if;
  new.paid_until := null;
  if public.promo_active() then
    new.paid_until := now() + interval '30 days';
    return new;
  end if;
  v := public.company_can_publish(new.company_id);
  if v = 'limite' then
    raise exception 'LIMITE_VAGAS: o plano Básico permite até 5 vagas por mês.';
  elsif v = 'sem_plano' then
    raise exception 'PLANO_NECESSARIO: o teste grátis de 30 dias terminou. Escolha um plano para publicar vagas.';
  end if;
  return new;
end;
$$;

-- O prazo da vaga só muda pelo banco (promoção/pagamento) ou pelo admin
create or replace function public.jobs_protect()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.paid_until := old.paid_until;
  end if;
  return new;
end;
$$;
drop trigger if exists jobs_protect on public.jobs;
create trigger jobs_protect before update on public.jobs
  for each row execute function public.jobs_protect();

-- Pode publicar? (versão final desta função) — no Básico, vagas grátis/avulsas não contam no limite do mês
create or replace function public.company_can_publish(cid uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare v_owner uuid; v_plan text; v_count int;
begin
  select owner_id into v_owner from companies where id = cid;
  if v_owner is null then return 'ok'; end if;              -- empresas de exemplo
  if now() < public.company_trial_ends(cid) then return 'ok'; end if;
  v_plan := public.active_plan(v_owner);
  if v_plan = 'profissional' then return 'ok'; end if;
  if v_plan = 'basico' then
    select count(*) into v_count from jobs
    where company_id = cid and paid_until is null
      and created_at >= (date_trunc('month', now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo');
    if v_count < 5 then return 'ok'; end if;
    return 'limite';
  end if;
  return 'sem_plano';
end;
$$;

-- CNPJ e teste grátis (versão final desta função): quem cadastra a empresa durante a promoção
-- começa o teste de 30 dias só quando a promoção termina
create or replace function public.companies_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if tg_op = 'UPDATE' then
      if coalesce(old.cnpj, '') <> '' then new.cnpj := old.cnpj; end if;
      new.cnpj_check := old.cnpj_check;
    else
      new.cnpj_check := null;
    end if;
    if not public.valid_cnpj(new.cnpj) then
      raise exception 'CNPJ_INVALIDO: informe um CNPJ válido.';
    end if;
  end if;
  if coalesce(new.cnpj, '') <> '' then
    insert into trial_registry (cnpj, started_at)
    values (public.only_digits(new.cnpj),
            case when public.promo_active() then public.promo_ends() else coalesce(new.created_at, now()) end)
    on conflict (cnpj) do nothing;
  end if;
  return new;
end;
$$;

-- Quem vê a vaga (versão final): aberta e (empresa em dia OU dentro do prazo pago/grátis da própria vaga)
drop policy if exists "jobs_select" on public.jobs;
create policy "jobs_select" on public.jobs for select
  using ((status = 'aberta' and (public.company_active(company_id) or paid_until > now()))
         or public.is_company_owner(company_id) or public.has_applied(id));

-- ---------- Vaga avulsa e renovação (R$ 9,90 por 30 dias no ar) ----------
-- O pedido é uma linha em subscriptions com plan = 'vaga_avulsa' e job_id = a vaga (mesmo Pix, código e
-- Admin › Pagamentos dos planos). A vaga nova espera o Pix com status 'aguardando' (ninguém vê). Ao confirmar,
-- a vaga entra no ar por 30 dias (ou soma mais 30, na renovação). Vaga avulsa NÃO é plano: não libera nada além dela.
alter table public.subscriptions add column if not exists job_id uuid references public.jobs(id) on delete set null;
alter table public.subscriptions drop constraint if exists subscriptions_plan_check;
alter table public.subscriptions add constraint subscriptions_plan_check
  check (plan in ('basico','profissional','autonomo_destaque','vaga_avulsa','pacote3'));  -- igual à versão final (pacote, mais abaixo)
create unique index if not exists subscriptions_job_pend_uniq on public.subscriptions (job_id)
  where status = 'pendente' and job_id is not null;
alter table public.jobs drop constraint if exists jobs_status_check;
alter table public.jobs add constraint jobs_status_check check (status in ('aberta','encerrada','aguardando'));

create or replace function public.plan_price(p text)
returns numeric language sql immutable as $$
  select case p when 'basico' then 29.90 when 'profissional' then 49.90
                when 'autonomo_destaque' then 14.90 when 'vaga_avulsa' then 9.90 end;
$$;

-- Pedidos (versão final desta função)
create or replace function public.subscriptions_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_role text;
begin
  if tg_op = 'INSERT' then
    new.price := public.plan_price(new.plan);
  end if;
  if auth.uid() is null or public.is_admin() then
    return new;
  end if;
  if tg_op = 'INSERT' then
    select role into v_role from profiles where id = new.user_id;
    if (v_role = 'empresa' and new.plan not in ('basico','profissional','vaga_avulsa'))
       or (v_role = 'profissional' and new.plan <> 'autonomo_destaque')
       or v_role is null or v_role not in ('empresa','profissional') then
      raise exception 'Este plano não está disponível para o seu perfil.';
    end if;
    if new.plan = 'vaga_avulsa' then
      if not exists (select 1 from jobs j join companies c on c.id = j.company_id
                     where j.id = new.job_id and c.owner_id = new.user_id) then
        raise exception 'Escolha uma vaga da sua empresa.';
      end if;
    else
      new.job_id := null;
    end if;
    new.status := 'pendente'; new.starts_at := null; new.ends_at := null;
    new.confirmed_at := null; new.note := null;
    return new;
  end if;
  if old.status = 'pendente' and new.status = 'cancelada' then
    new := old; new.status := 'cancelada';
    return new;
  end if;
  raise exception 'Somente o administrador pode alterar assinaturas.';
end;
$$;

-- Plano ativo e destaques (versão final): vaga avulsa não conta como plano
create or replace function public.active_plan(uid uuid)
returns text language sql stable security definer set search_path = public as $$
  select plan from subscriptions
  where user_id = uid and status = 'ativa' and plan <> 'vaga_avulsa' and now() >= starts_at and now() < ends_at
  order by case plan when 'profissional' then 1 when 'basico' then 2 else 3 end
  limit 1;
$$;
create or replace function public.featured_users()
returns table (user_id uuid, plan text) language sql stable security definer set search_path = public as $$
  select distinct on (s.user_id) s.user_id, s.plan from subscriptions s
  where s.status = 'ativa' and s.plan <> 'vaga_avulsa' and now() >= s.starts_at and now() < s.ends_at
  order by s.user_id, case s.plan when 'profissional' then 1 when 'basico' then 2 else 3 end;
$$;

-- Admin confirma o Pix (versão final): plano = 30 dias somados; vaga avulsa = vaga no ar por mais 30 dias
create or replace function public.confirm_subscription(sid uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_user uuid; v_plan text; v_job uuid; v_start timestamptz; v_fim timestamptz;
begin
  if not public.is_admin() then raise exception 'Apenas o administrador.'; end if;
  select user_id, plan, job_id into v_user, v_plan, v_job from subscriptions where id = sid and status = 'pendente';
  if v_user is null then raise exception 'Pedido não encontrado ou já analisado.'; end if;
  if v_plan = 'vaga_avulsa' then
    if v_job is null then raise exception 'A vaga deste pedido foi excluída. Recuse o pedido e combine com a empresa.'; end if;
    select greatest(coalesce(paid_until, now()), now()) + interval '30 days' into v_fim from jobs where id = v_job;
    update jobs set paid_until = v_fim,
      status = case when status in ('aguardando','encerrada') then 'aberta' else status end
    where id = v_job;
    update subscriptions set status = 'ativa', starts_at = now(), ends_at = v_fim, confirmed_at = now() where id = sid;
    return;
  end if;
  select greatest(now(), coalesce(max(ends_at), now())) into v_start
    from subscriptions where user_id = v_user and status = 'ativa' and plan <> 'vaga_avulsa';
  update subscriptions set status = 'ativa', starts_at = v_start,
    ends_at = v_start + interval '30 days', confirmed_at = now()
  where id = sid;
end;
$$;

-- Pode publicar? (versão final) — no Básico, não contam vagas grátis/avulsas nem as que esperam pagamento
create or replace function public.company_can_publish(cid uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare v_owner uuid; v_plan text; v_count int;
begin
  select owner_id into v_owner from companies where id = cid;
  if v_owner is null then return 'ok'; end if;              -- empresas de exemplo
  if now() < public.company_trial_ends(cid) then return 'ok'; end if;
  v_plan := public.active_plan(v_owner);
  if v_plan = 'profissional' then return 'ok'; end if;
  if v_plan = 'basico' then
    select count(*) into v_count from jobs
    where company_id = cid and paid_until is null and status <> 'aguardando'
      and created_at >= (date_trunc('month', now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo');
    if v_count < 5 then return 'ok'; end if;
    return 'limite';
  end if;
  return 'sem_plano';
end;
$$;

-- Publicar vaga (versão final): 'aguardando' = espera o Pix da vaga avulsa (sempre pode, ninguém vê)
create or replace function public.jobs_check_plan()
returns trigger language plpgsql security definer set search_path = public as $$
declare v text;
begin
  if auth.uid() is null or public.is_admin() then return new; end if;
  new.paid_until := null;
  if new.status = 'aguardando' then return new; end if;
  if public.promo_active() then
    new.paid_until := now() + interval '30 days';
    return new;
  end if;
  v := public.company_can_publish(new.company_id);
  if v = 'limite' then
    raise exception 'LIMITE_VAGAS: o plano Básico permite até 5 vagas por mês.';
  elsif v = 'sem_plano' then
    raise exception 'PLANO_NECESSARIO: o teste grátis de 30 dias terminou. Escolha um plano para publicar vagas.';
  end if;
  return new;
end;
$$;

-- Editar vaga (versão final): prazo só pelo banco; vaga que espera o Pix só entra no ar
-- se a empresa puder publicar (teste/plano/promoção) — senão, quando o admin confirmar o pagamento
create or replace function public.jobs_protect()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.paid_until := old.paid_until;
    if old.status = 'aguardando' and new.status <> 'aguardando' then
      if public.promo_active() then
        new.paid_until := now() + interval '30 days';
      elsif public.company_can_publish(new.company_id) <> 'ok' then
        raise exception 'PAGAMENTO_PENDENTE: esta vaga entra no ar quando o pagamento for confirmado.';
      end if;
    end if;
  end if;
  return new;
end;
$$;

-- ---------- Pacote de 3 vagas (R$ 24,90, usar em até 90 dias) ----------
-- Pedido em subscriptions com plan = 'pacote3'. Ao confirmar: 3 "vagas" (credits_left) válidas por 90 dias.
-- Cada vaga usada (publicar uma vaga nova OU renovar uma vencida) = 30 dias no ar, pela função use_package_credit.
-- Pacote NÃO é plano: não libera nada além das vagas dele.
alter table public.subscriptions add column if not exists credits_left int not null default 0;
alter table public.subscriptions drop constraint if exists subscriptions_plan_check;
alter table public.subscriptions add constraint subscriptions_plan_check
  check (plan in ('basico','profissional','autonomo_destaque','vaga_avulsa','pacote3'));

create or replace function public.plan_price(p text)
returns numeric language sql immutable as $$
  select case p when 'basico' then 29.90 when 'profissional' then 49.90
                when 'autonomo_destaque' then 14.90 when 'vaga_avulsa' then 9.90
                when 'pacote3' then 24.90 end;
$$;

-- Pedidos (versão final desta função)
create or replace function public.subscriptions_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_role text;
begin
  if tg_op = 'INSERT' then
    new.price := public.plan_price(new.plan);
  end if;
  if auth.uid() is null or public.is_admin() then
    return new;
  end if;
  if tg_op = 'INSERT' then
    select role into v_role from profiles where id = new.user_id;
    if (v_role = 'empresa' and new.plan not in ('basico','profissional','vaga_avulsa','pacote3'))
       or (v_role = 'profissional' and new.plan <> 'autonomo_destaque')
       or v_role is null or v_role not in ('empresa','profissional') then
      raise exception 'Este plano não está disponível para o seu perfil.';
    end if;
    if new.plan = 'vaga_avulsa' then
      if not exists (select 1 from jobs j join companies c on c.id = j.company_id
                     where j.id = new.job_id and c.owner_id = new.user_id) then
        raise exception 'Escolha uma vaga da sua empresa.';
      end if;
    else
      new.job_id := null;
    end if;
    new.status := 'pendente'; new.starts_at := null; new.ends_at := null;
    new.confirmed_at := null; new.note := null; new.credits_left := 0;
    return new;
  end if;
  -- descontar 1 vaga do pacote: só pela função use_package_credit (marca abaixo, válida só nesta transação)
  if current_setting('buscaqui.uso_pacote', true) = 'sim'
     and new.credits_left = old.credits_left - 1
     and (to_jsonb(new) - 'credits_left') = (to_jsonb(old) - 'credits_left') then
    return new;
  end if;
  if old.status = 'pendente' and new.status = 'cancelada' then
    new := old; new.status := 'cancelada';
    return new;
  end if;
  raise exception 'Somente o administrador pode alterar assinaturas.';
end;
$$;

-- Plano ativo e destaques (versão final): só planos mensais contam
create or replace function public.active_plan(uid uuid)
returns text language sql stable security definer set search_path = public as $$
  select plan from subscriptions
  where user_id = uid and status = 'ativa' and plan in ('basico','profissional','autonomo_destaque')
    and now() >= starts_at and now() < ends_at
  order by case plan when 'profissional' then 1 when 'basico' then 2 else 3 end
  limit 1;
$$;
create or replace function public.featured_users()
returns table (user_id uuid, plan text) language sql stable security definer set search_path = public as $$
  select distinct on (s.user_id) s.user_id, s.plan from subscriptions s
  where s.status = 'ativa' and s.plan in ('basico','profissional','autonomo_destaque')
    and now() >= s.starts_at and now() < s.ends_at
  order by s.user_id, case s.plan when 'profissional' then 1 when 'basico' then 2 else 3 end;
$$;

-- Admin confirma o Pix (versão final): plano mensal = 30 dias somados; vaga avulsa = +30 dias na vaga;
-- pacote = 3 vagas para usar em 90 dias
create or replace function public.confirm_subscription(sid uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_user uuid; v_plan text; v_job uuid; v_start timestamptz; v_fim timestamptz;
begin
  if not public.is_admin() then raise exception 'Apenas o administrador.'; end if;
  select user_id, plan, job_id into v_user, v_plan, v_job from subscriptions where id = sid and status = 'pendente';
  if v_user is null then raise exception 'Pedido não encontrado ou já analisado.'; end if;
  if v_plan = 'vaga_avulsa' then
    if v_job is null then raise exception 'A vaga deste pedido foi excluída. Recuse o pedido e combine com a empresa.'; end if;
    select greatest(coalesce(paid_until, now()), now()) + interval '30 days' into v_fim from jobs where id = v_job;
    update jobs set paid_until = v_fim,
      status = case when status in ('aguardando','encerrada') then 'aberta' else status end
    where id = v_job;
    update subscriptions set status = 'ativa', starts_at = now(), ends_at = v_fim, confirmed_at = now() where id = sid;
    return;
  end if;
  if v_plan = 'pacote3' then
    update subscriptions set status = 'ativa', starts_at = now(), ends_at = now() + interval '90 days',
      confirmed_at = now(), credits_left = 3
    where id = sid;
    return;
  end if;
  select greatest(now(), coalesce(max(ends_at), now())) into v_start
    from subscriptions where user_id = v_user and status = 'ativa' and plan in ('basico','profissional','autonomo_destaque');
  update subscriptions set status = 'ativa', starts_at = v_start,
    ends_at = v_start + interval '30 days', confirmed_at = now()
  where id = sid;
end;
$$;

-- Editar vaga (versão final): SEM security definer de propósito. Assim, "current_user" é o usuário do site
-- ('authenticated') quando a empresa edita direto, e o dono das funções quando o próprio banco libera a vaga
-- (confirmar Pix, usar vaga do pacote). Só a edição direta é barrada.
create or replace function public.jobs_protect()
returns trigger language plpgsql set search_path = public as $$
begin
  if current_user in ('authenticated', 'anon') and not public.is_admin() then
    new.paid_until := old.paid_until;
    if old.status = 'aguardando' and new.status <> 'aguardando' then
      if public.promo_active() then
        new.paid_until := now() + interval '30 days';
      elsif public.company_can_publish(new.company_id) <> 'ok' then
        raise exception 'PAGAMENTO_PENDENTE: esta vaga entra no ar quando o pagamento for confirmado.';
      end if;
    end if;
  end if;
  return new;
end;
$$;

-- Usa 1 vaga do pacote numa vaga da própria empresa: publica (aguardando) ou renova (+30 dias no ar)
create or replace function public.use_package_credit(jid uuid)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare v_sub uuid; v_fim timestamptz;
begin
  if auth.uid() is null then raise exception 'Entre na sua conta.'; end if;
  if not exists (select 1 from jobs j join companies c on c.id = j.company_id
                 where j.id = jid and c.owner_id = auth.uid()) then
    raise exception 'Escolha uma vaga da sua empresa.';
  end if;
  select id into v_sub from subscriptions
  where user_id = auth.uid() and plan = 'pacote3' and status = 'ativa'
    and now() < ends_at and credits_left > 0
  order by ends_at limit 1
  for update;
  if v_sub is null then
    raise exception 'SEM_CREDITO: você não tem vagas do pacote para usar. Compre um pacote ou pague esta vaga avulsa.';
  end if;
  perform set_config('buscaqui.uso_pacote', 'sim', true);
  update subscriptions set credits_left = credits_left - 1 where id = v_sub;
  perform set_config('buscaqui.uso_pacote', '', true);
  select greatest(coalesce(paid_until, now()), now()) + interval '30 days' into v_fim from jobs where id = jid;
  update jobs set paid_until = v_fim,
    status = case when status in ('aguardando','encerrada') then 'aberta' else status end
  where id = jid;
  return v_fim;
end;
$$;
revoke all on function public.use_package_credit(uuid) from public, anon;
grant execute on function public.use_package_credit(uuid) to authenticated;

-- ---------- Avisos de candidaturas (no site e por e-mail) ----------
-- Empresa: contador de candidatos novos (zera ao abrir a lista de candidatos da vaga) e e-mail agrupado,
--   no máximo 1 a cada hora, SEM dados do candidato (só o nome da vaga e a quantidade).
-- Candidato: e-mail quando a empresa muda a candidatura (em análise, entrevista, aprovado, não selecionado),
--   também agrupado e no máximo 1 por hora.
-- Quem não quiser: Minha conta › "Receber e-mails de avisos" (profiles.email_avisos, ligado por padrão).
-- O envio é feito pela Edge Function "avisos" (supabase/functions/avisos), chamada a cada 10 minutos pelo
-- pg_cron só quando há aviso para mandar. Ela usa o Gmail do BuscAqui (senha de app no segredo GMAIL_SENHA_APP).
alter table public.profiles add column if not exists email_avisos boolean not null default true;
alter table public.profiles add column if not exists ultimo_aviso_em timestamptz;

-- Colunas de controle. Na primeira vez, marca tudo o que já existe como "já avisado" (não manda e-mail do passado).
do $$
begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'jobs' and column_name = 'candidates_seen_at') then
    alter table public.jobs add column candidates_seen_at timestamptz;
    update public.jobs set candidates_seen_at = now();
  end if;
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'companies' and column_name = 'avisado_ate') then
    alter table public.companies add column avisado_ate timestamptz;
    update public.companies set avisado_ate = now();
  end if;
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'applications' and column_name = 'aviso_status') then
    alter table public.applications add column aviso_status text;
    alter table public.applications add column aviso_interview_at timestamptz;
    update public.applications set aviso_status = status, aviso_interview_at = interview_at;
    alter table public.applications alter column aviso_status set default 'enviada';
  end if;
end $$;

-- O site não mexe nas colunas de controle da candidatura (só o próprio banco, ao enviar o e-mail).
-- SEM security definer de propósito (igual ao jobs_protect): barra só quem vem do site.
create or replace function public.applications_aviso_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if current_user in ('authenticated', 'anon') then
    if tg_op = 'INSERT' then
      new.aviso_status := 'enviada';
      new.aviso_interview_at := null;
    else
      new.aviso_status := old.aviso_status;
      new.aviso_interview_at := old.aviso_interview_at;
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists applications_aviso_guard on public.applications;
create trigger applications_aviso_guard before insert or update on public.applications
  for each row execute function public.applications_aviso_guard();

-- Perfil (versão final desta função): o usuário também não mexe na data do último aviso.
create or replace function public.protect_profile_flags()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.is_admin := old.is_admin;
    new.blocked  := old.blocked;
    new.terms_accepted_at := old.terms_accepted_at;  -- o aceite não pode ser mudado pelo usuário
    new.terms_version     := old.terms_version;
    new.ultimo_aviso_em   := old.ultimo_aviso_em;
  end if;
  new.cpf := null;
  return new;
end;
$$;

-- Site: candidatos novos por vaga da empresa logada (chegaram depois da última vez que ela abriu a lista)
create or replace function public.company_new_candidates()
returns table (job_id uuid, novos int) language sql stable security definer set search_path = public as $$
  select j.id, count(a.id)::int
  from jobs j
  join companies c on c.id = j.company_id
  left join applications a on a.job_id = j.id
    and a.created_at > coalesce(j.candidates_seen_at, '-infinity'::timestamptz)
  where c.owner_id = auth.uid()
  group by j.id;
$$;
revoke all on function public.company_new_candidates() from public, anon;
grant execute on function public.company_new_candidates() to authenticated;

-- Site: a empresa abriu a lista de candidatos da vaga (zera o contador). Devolve o horário anterior.
create or replace function public.mark_candidates_seen(jid uuid)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare v_antes timestamptz;
begin
  select j.candidates_seen_at into v_antes
  from jobs j join companies c on c.id = j.company_id
  where j.id = jid and c.owner_id = auth.uid();
  if not found then raise exception 'Escolha uma vaga da sua empresa.'; end if;
  update jobs set candidates_seen_at = now() where id = jid;
  return v_antes;
end;
$$;
revoke all on function public.mark_candidates_seen(uuid) from public, anon;
grant execute on function public.mark_candidates_seen(uuid) to authenticated;

-- Senha interna entre o agendador (pg_cron) e a Edge Function. Gerada aqui; ninguém do site consegue ler
-- (RLS ligado e sem nenhuma política). Não precisa ser copiada para lugar nenhum.
create table if not exists public.avisos_config (
  id        int primary key default 1 check (id = 1),
  token     text not null default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
  criado_em timestamptz not null default now()
);
alter table public.avisos_config enable row level security;
insert into public.avisos_config (id) values (1) on conflict (id) do nothing;
revoke all on public.avisos_config from anon, authenticated;

-- Lista dos e-mails a mandar agora (uso interno). Um item por pessoa, já agrupado.
create or replace function public.avisos_lista(p_limite int default 40)
returns jsonb language sql stable security definer set search_path = public as $$
  with pode as (  -- quem pode receber agora: quer avisos, não está bloqueado e não recebeu nada na última hora
    select p.id, p.full_name, coalesce(u.email, p.email) as email
    from profiles p left join auth.users u on u.id = p.id
    where p.email_avisos and not p.blocked
      and (p.ultimo_aviso_em is null or p.ultimo_aviso_em < now() - interval '1 hour')
      and coalesce(u.email, p.email) is not null
  ),
  novos as (     -- empresa: candidaturas que ela ainda não viu no site nem recebeu por e-mail
    select c.owner_id, c.name, j.title, count(*) as qtd, max(a.created_at) as ate
    from applications a
    join jobs j on j.id = a.job_id
    join companies c on c.id = j.company_id
    where c.owner_id in (select id from pode)
      and a.created_at > greatest(coalesce(c.avisado_ate, '-infinity'::timestamptz),
                                  coalesce(j.candidates_seen_at, '-infinity'::timestamptz))
    group by c.owner_id, c.name, j.id, j.title
  ),
  empresas as (
    select n.owner_id as user_id, n.name as nome, max(n.ate) as ate, sum(n.qtd)::int as total,
           jsonb_agg(jsonb_build_object('vaga', n.title, 'qtd', n.qtd) order by n.ate desc) as vagas
    from novos n group by n.owner_id, n.name
  ),
  candidatos as ( -- candidato: candidaturas que mudaram depois do último aviso
    select a.candidate_id as user_id,
           jsonb_agg(jsonb_build_object('id', a.id, 'status', a.status, 'interview_at', a.interview_at,
                                        'vaga', j.title, 'empresa', c.name) order by a.created_at desc) as itens
    from applications a
    join jobs j on j.id = a.job_id
    join companies c on c.id = j.company_id
    where a.candidate_id in (select id from pode)
      and a.status in ('em_analise', 'entrevista', 'aprovada', 'recusada')
      and (a.status is distinct from a.aviso_status
           or (a.status = 'entrevista' and a.interview_at is distinct from a.aviso_interview_at))
    group by a.candidate_id
  ),
  tudo as (
    select 'empresa' as tipo, e.user_id, p.email, e.nome, e.ate, e.total, e.vagas, null::jsonb as itens
    from empresas e join pode p on p.id = e.user_id
    union all
    select 'candidato', c.user_id, p.email, nullif(split_part(trim(p.full_name), ' ', 1), ''), null, null, null, c.itens
    from candidatos c join pode p on p.id = c.user_id
  )
  select coalesce(jsonb_agg(to_jsonb(t)), '[]'::jsonb) from (select * from tudo limit greatest(p_limite, 1)) t;
$$;
revoke all on function public.avisos_lista(int) from public, anon, authenticated;

create or replace function public.avisos_tem_pendentes()
returns boolean language sql stable security definer set search_path = public as $$
  select jsonb_array_length(public.avisos_lista(1)) > 0;
$$;
revoke all on function public.avisos_tem_pendentes() from public, anon, authenticated;

-- Chamadas pela Edge Function (com a chave pública). Sem a senha interna certa, não fazem nada.
create or replace function public.avisos_pendentes(p_token text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if p_token is null or p_token <> (select token from avisos_config where id = 1) then
    raise exception 'TOKEN_INVALIDO';
  end if;
  return public.avisos_lista(40);
end;
$$;

-- Marca como avisado o que acabou de ser enviado por e-mail (p_msg = um item de avisos_pendentes)
create or replace function public.avisos_enviado(p_token text, p_msg jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare v_user uuid := (p_msg->>'user_id')::uuid; v_item jsonb;
begin
  if p_token is null or p_token <> (select token from avisos_config where id = 1) then
    raise exception 'TOKEN_INVALIDO';
  end if;
  if p_msg->>'tipo' = 'empresa' then
    update companies set avisado_ate = greatest(coalesce(avisado_ate, '-infinity'::timestamptz),
                                                (p_msg->>'ate')::timestamptz)
    where owner_id = v_user;
  else
    for v_item in select * from jsonb_array_elements(coalesce(p_msg->'itens', '[]'::jsonb)) loop
      update applications
      set aviso_status = v_item->>'status', aviso_interview_at = (v_item->>'interview_at')::timestamptz
      where id = (v_item->>'id')::uuid and candidate_id = v_user;
    end loop;
  end if;
  update profiles set ultimo_aviso_em = now() where id = v_user;
end;
$$;
revoke all on function public.avisos_pendentes(text) from public;
revoke all on function public.avisos_enviado(text, jsonb) from public;
grant execute on function public.avisos_pendentes(text) to anon, authenticated;
grant execute on function public.avisos_enviado(text, jsonb) to anon, authenticated;

-- Agendador: a cada 10 minutos, SE houver aviso para mandar, chama a Edge Function "avisos".
-- (No banco de teste local não há pg_cron/pg_net: esta parte é pulada.)
do $do$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron')
     and exists (select 1 from pg_available_extensions where name = 'pg_net') then
    create extension if not exists pg_net;
    create extension if not exists pg_cron;
    perform cron.schedule('buscaqui-avisos', '*/10 * * * *', $cmd$
      select net.http_post(
        url := 'https://tjfzpobrqqoecktotlzy.supabase.co/functions/v1/avisos',
        headers := jsonb_build_object('Content-Type', 'application/json',
                                      'x-avisos-token', (select token from public.avisos_config where id = 1)),
        body := '{}'::jsonb,
        timeout_milliseconds := 30000)
      where public.avisos_tem_pendentes();
    $cmd$);
  else
    raise notice 'pg_cron/pg_net não disponíveis: avisos por e-mail não agendados (normal no teste local).';
  end if;
end $do$;

-- ---------- Contas de teste (30/12/2026) ----------
-- O admin marca uma conta como "de teste" em Admin › Usuários (só ele liga e desliga a marca).
-- Contas de teste e contas reais NÃO se enxergam: a empresa, as vagas, a divulgação de serviços e os pedidos
-- de serviço de uma conta de teste só aparecem para outras contas de teste (e para o admin), e uma conta de teste
-- só vê o que é de outras contas de teste. Assim o Rafael testa no site (ou no site de teste) com dados reais
-- de banco, sem que os usuários vejam nada e sem candidatar-se a vagas de verdade.
alter table public.profiles add column if not exists is_test boolean not null default false;

create or replace function public.is_test_user(uid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select p.is_test from profiles p where p.id = uid), false);
$$;
revoke all on function public.is_test_user(uuid) from public;
grant execute on function public.is_test_user(uuid) to anon, authenticated;

-- Quem está olhando pode ver o conteúdo deste dono? (o próprio dono e o admin sempre; os outros, só se forem
-- do mesmo lado: real com real, teste com teste. Dono vazio = exemplo do setup, conta como real.)
create or replace function public.can_see_owner(uid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select (uid is not null and uid = auth.uid()) or public.is_admin()
         or public.is_test_user(uid) = public.is_test_user(auth.uid());
$$;
revoke all on function public.can_see_owner(uuid) from public;
grant execute on function public.can_see_owner(uuid) to anon, authenticated;

create or replace function public.can_see_company(cid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.can_see_owner((select c.owner_id from companies c where c.id = cid));
$$;
revoke all on function public.can_see_company(uuid) from public;
grant execute on function public.can_see_company(uuid) to anon, authenticated;

create or replace function public.can_see_job(jid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select public.can_see_company(j.company_id) from jobs j where j.id = jid), false);
$$;
revoke all on function public.can_see_job(uuid) from public;
grant execute on function public.can_see_job(uuid) to anon, authenticated;

-- Empresa (página pública e nome nas vagas)
drop policy if exists "companies_select" on public.companies;
create policy "companies_select" on public.companies for select using (public.can_see_owner(owner_id));

-- Quem vê a vaga (versão FINAL): aberta e (empresa em dia OU dentro do prazo da própria vaga) e do mesmo lado
-- (real/teste); a empresa dona e quem se candidatou sempre veem.
drop policy if exists "jobs_select" on public.jobs;
create policy "jobs_select" on public.jobs for select
  using ((status = 'aberta' and (public.company_active(company_id) or paid_until > now())
          and public.can_see_company(company_id))
         or public.is_company_owner(company_id) or public.has_applied(id));

-- Candidatar-se: só a vagas do mesmo lado (conta de teste não se candidata a vaga de verdade)
drop policy if exists "applications_insert" on public.applications;
create policy "applications_insert" on public.applications for insert
  with check (candidate_id = auth.uid() and status = 'enviada' and public.can_see_job(job_id));

-- Encontrar profissional (versão FINAL)
drop policy if exists "professionals_select" on public.professionals;
create policy "professionals_select" on public.professionals for select
  using (user_id = auth.uid()
         or ((company_id is null or public.company_active(company_id)) and public.can_see_owner(user_id)));

-- Pedidos de serviço (versão FINAL)
drop policy if exists "requests_select" on public.service_requests;
create policy "requests_select" on public.service_requests for select
  using (auth.uid() is not null and public.can_see_owner(user_id));

-- Perfil (versão FINAL desta função): o usuário também não liga nem desliga a marca de conta de teste.
create or replace function public.protect_profile_flags()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.is_admin := old.is_admin;
    new.blocked  := old.blocked;
    new.terms_accepted_at := old.terms_accepted_at;  -- o aceite não pode ser mudado pelo usuário
    new.terms_version     := old.terms_version;
    new.ultimo_aviso_em   := old.ultimo_aviso_em;
    new.is_test           := old.is_test;
  end if;
  new.cpf := null;
  return new;
end;
$$;

-- PARA VIRAR ADMIN (rodar uma vez só, trocando o e-mail pelo da conta admin):
--   update public.profiles set is_admin = true where email = 'SEU_EMAIL_AQUI';

-- Pronto! Se apareceu "Success. No rows returned", deu tudo certo.
