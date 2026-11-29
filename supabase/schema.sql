-- Fuchibol · esquema inicial para Supabase (Fase B)
-- Borrador para revisar antes de aplicar. No ejecutado todavía.

create extension if not exists pgcrypto;

-- ---------- tipos ----------
create type member_role   as enum ('admin', 'habitual');
create type team_side     as enum ('N', 'B');
create type field_role    as enum ('ARQ', 'DEF', 'MED', 'DEL');
create type match_status  as enum ('abierta', 'cerrada', 'finalizado', 'cancelada');
create type conv_status   as enum ('pendiente', 'confirmada', 'rechazada', 'espera', 'cancelada');
create type pay_status    as enum ('pendiente', 'verificado', 'rechazado');

-- ---------- comunidad ----------
create table players (
  id           uuid primary key default gen_random_uuid(),
  nombre       text not null,
  apodo        text,
  email        text unique,                 -- login por enlace mágico o Google
  celular      text unique check (celular ~ '^\+[1-9][0-9]{7,14}$'),  -- E.164
  rol          field_role not null default 'MED',
  pie          text,
  dorsal       text,
  equipo       team_side not null default 'N',
  foto_path    text,                        -- Storage, bucket 'fotos'
  created_at   timestamptz not null default now()
);

create table members (
  player_id    uuid primary key references players(id) on delete cascade,
  user_id      uuid unique references auth.users(id) on delete set null,  -- se une al primer login
  role         member_role not null default 'habitual',
  activo       boolean not null default true
);

create table canchas (
  id         uuid primary key default gen_random_uuid(),
  nombre     text not null,
  direccion  text,
  formato    text not null check (formato in ('5 vs 5', '7 vs 7')),
  valor      integer not null check (valor > 0),
  llave      text,                -- Bre-B
  nequi      text,
  titular    text,
  notas      text,
  check (llave is not null or nequi is not null)
);

-- ---------- partidos ----------
create table matches (
  id          uuid primary key default gen_random_uuid(),
  cancha_id   uuid not null references canchas(id),
  fecha       date not null,
  hora        time not null,
  cupo        smallint not null,
  estado      match_status not null default 'abierta',
  cuota       integer,                     -- se fija al cerrar
  torneo_id   uuid,
  creado_por  uuid references players(id),
  created_at  timestamptz not null default now()
);

create table convocations (
  match_id     uuid references matches(id) on delete cascade,
  player_id    uuid references players(id) on delete cascade,
  status       conv_status not null default 'pendiente',
  team         team_side,
  espera_orden integer,                    -- orden en lista de espera
  updated_by   uuid references players(id),
  updated_at   timestamptz not null default now(),
  primary key (match_id, player_id)
);

create table convocation_log (
  id         bigint generated always as identity primary key,
  match_id   uuid not null references matches(id) on delete cascade,
  player_id  uuid not null references players(id),
  de         conv_status,
  a          conv_status not null,
  via        text not null check (via in ('app', 'admin', 'sistema')),
  por        uuid references players(id),
  at         timestamptz not null default now()
);

create table guests (
  id              uuid primary key default gen_random_uuid(),
  match_id        uuid not null references matches(id) on delete cascade,
  nombre          text not null,
  responsable_id  uuid not null references players(id),
  autorizado_por  uuid references players(id),
  status          conv_status not null default 'pendiente',
  team            team_side
);

create table guest_links (
  token_hash  bytea primary key,           -- sha256 del token; el token nunca se guarda
  guest_id    uuid not null references guests(id) on delete cascade,
  match_id    uuid not null references matches(id) on delete cascade,
  expires_at  timestamptz not null,
  revoked_at  timestamptz
);

create table board (
  match_id   uuid references matches(id) on delete cascade,
  player_id  uuid references players(id) on delete cascade,
  team       team_side not null,
  x          numeric(5,2),                 -- null = en el cambio
  y          numeric(5,2),
  primary key (match_id, player_id)
);

create table goals (
  id         bigint generated always as identity primary key,
  match_id   uuid not null references matches(id) on delete cascade,
  team       team_side not null,
  player_id  uuid references players(id),  -- null = autogol u otro
  at         timestamptz not null default now()
);

-- ---------- pagos ----------
create table payments (
  id             uuid primary key default gen_random_uuid(),
  match_id       uuid not null references matches(id) on delete cascade,
  pagador_id     uuid not null references players(id),
  cubre          uuid[] not null,           -- jugadores e invitados cubiertos
  monto          integer not null,
  proof_path     text not null,             -- Storage privado 'comprobantes'
  status         pay_status not null default 'pendiente',
  verificado_por uuid references players(id),
  created_at     timestamptz not null default now()
);

-- ---------- tercer tiempo (temporal) ----------
create table votes (
  match_id   uuid references matches(id) on delete cascade,
  votante_id uuid references players(id) on delete cascade,
  jugador_id uuid references players(id) on delete cascade,
  kind       text not null check (kind in ('good', 'bad')),
  tag        text not null,
  primary key (match_id, votante_id, jugador_id)   -- una etiqueta por jugador
);

create table tournaments (
  id      uuid primary key default gen_random_uuid(),
  nombre  text not null,
  inicio  date not null,
  semanas smallint not null default 6
);

create table push_subscriptions (
  player_id  uuid references players(id) on delete cascade,
  endpoint   text primary key,
  keys       jsonb not null,
  created_at timestamptz not null default now()
);

-- ---------- funciones de ayuda ----------
create or replace function me() returns uuid language sql stable security definer set search_path = public as
$$ select player_id from members where user_id = auth.uid() and activo $$;

create or replace function is_admin() returns boolean language sql stable security definer set search_path = public as
$$ select exists(select 1 from members where user_id = auth.uid() and activo and role = 'admin') $$;

-- Responder un llamado: cupos y lista de espera en el servidor, con bloqueo del partido.
create or replace function responder(p_match uuid, p_player uuid, p_status conv_status)
returns conv_status language plpgsql security definer set search_path = public as $$
declare v_cupo int; v_conf int; v_prev conv_status; v_final conv_status := p_status;
begin
  if p_player <> me() and not is_admin() then raise exception 'no autorizado'; end if;
  select cupo into v_cupo from matches where id = p_match and estado = 'abierta' for update;
  if not found then raise exception 'partido cerrado'; end if;
  select status into v_prev from convocations where match_id = p_match and player_id = p_player;
  if not found then raise exception 'no está en el llamado'; end if;
  if p_status = 'confirmada' then
    select count(*) into v_conf from convocations where match_id = p_match and status = 'confirmada';
    if v_conf >= v_cupo then v_final := 'espera'; end if;
  end if;
  update convocations set status = v_final, updated_by = me(), updated_at = now(),
    espera_orden = case when v_final = 'espera' then extract(epoch from now())::int else null end
  where match_id = p_match and player_id = p_player;
  insert into convocation_log(match_id, player_id, de, a, via, por)
    values (p_match, p_player, v_prev, v_final, case when p_player = me() then 'app' else 'admin' end, me());
  -- si se liberó un cupo, sube el primero en espera
  if v_prev = 'confirmada' and v_final <> 'confirmada' then
    update convocations set status = 'confirmada', updated_at = now()
    where (match_id, player_id) = (
      select match_id, player_id from convocations
      where match_id = p_match and status = 'espera' order by espera_orden limit 1);
  end if;
  return v_final;
end $$;

-- ---------- RLS ----------
alter table players            enable row level security;
alter table members            enable row level security;
alter table canchas            enable row level security;
alter table matches            enable row level security;
alter table convocations       enable row level security;
alter table convocation_log    enable row level security;
alter table guests             enable row level security;
alter table guest_links        enable row level security;
alter table board              enable row level security;
alter table goals              enable row level security;
alter table payments           enable row level security;
alter table votes              enable row level security;
alter table tournaments        enable row level security;
alter table push_subscriptions enable row level security;

-- Lectura para miembros activos
create policy m_read on players      for select using (me() is not null);
create policy m_read on canchas      for select using (me() is not null);
create policy m_read on matches      for select using (me() is not null);
create policy m_read on convocations for select using (me() is not null);
create policy m_read on board        for select using (me() is not null);
create policy m_read on goals        for select using (me() is not null);
create policy m_read on tournaments  for select using (me() is not null);
create policy m_read on guests       for select using (me() is not null);
create policy m_read on members      for select using (me() is not null);

-- Escritura solo admin (las respuestas pasan por responder())
create policy a_all on players       for all using (is_admin()) with check (is_admin());
create policy a_all on members       for all using (is_admin()) with check (is_admin());
create policy a_all on canchas       for all using (is_admin()) with check (is_admin());
create policy a_all on matches       for all using (is_admin()) with check (is_admin());
create policy a_all on convocations  for all using (is_admin()) with check (is_admin());
create policy a_all on board         for all using (is_admin()) with check (is_admin());
create policy a_all on goals         for all using (is_admin()) with check (is_admin());
create policy a_all on guests        for all using (is_admin()) with check (is_admin());
create policy a_all on tournaments   for all using (is_admin()) with check (is_admin());
create policy a_read on convocation_log for select using (is_admin());

-- Cada uno edita su ficha
create policy own_update on players for update using (id = me()) with check (id = me());

-- Pagos: el pagador ve y crea los suyos; el admin ve y verifica todos
create policy p_own_read   on payments for select using (pagador_id = me() or is_admin());
create policy p_own_insert on payments for insert with check (pagador_id = me());
create policy p_admin      on payments for update using (is_admin());

-- Votos anónimos: cada uno escribe y lee solo los suyos; los totales salen de una vista
create policy v_own on votes for all using (votante_id = me()) with check (votante_id = me());
create or replace view vote_totals with (security_invoker = false) as
  select match_id, jugador_id, kind, tag, count(*) as n from votes group by 1, 2, 3, 4;

-- guest_links: sin políticas; solo la Edge Function (service role) los lee
create policy s_own on push_subscriptions for all using (player_id = me()) with check (player_id = me());

-- Storage: bucket privado 'comprobantes', lectura del dueño y admins mediante links firmados.
