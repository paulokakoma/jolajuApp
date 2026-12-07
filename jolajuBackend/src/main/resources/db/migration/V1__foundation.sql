-- Fundação: utilizadores, perfis, sessões e sequências legíveis.
-- Base de dados central PostgreSQL.

create table roles (
    id uuid primary key,
    code varchar(40) not null unique,
    name varchar(80) not null
);

create table users (
    id uuid primary key,
    username varchar(60) not null unique,
    email varchar(160) unique,
    password_hash varchar(100) not null,
    full_name varchar(160) not null,
    status varchar(20) not null,
    created_at timestamptz not null,
    updated_at timestamptz not null,
    version bigint not null default 0
);

create table user_roles (
    user_id uuid not null references users (id) on delete cascade,
    role_id uuid not null references roles (id) on delete cascade,
    primary key (user_id, role_id)
);

create table refresh_tokens (
    id uuid primary key,
    user_id uuid not null references users (id) on delete cascade,
    token_hash varchar(64) not null unique,
    expires_at timestamptz not null,
    revoked_at timestamptz,
    created_at timestamptz not null,
    device_id varchar(120),
    ip_address varchar(60)
);

create index idx_refresh_tokens_user on refresh_tokens (user_id);
create index idx_refresh_tokens_expires_at on refresh_tokens (expires_at);

create table code_sequences (
    name varchar(60) primary key,
    next_value bigint not null
);

insert into roles (id, code, name) values
    ('00000000-0000-0000-0000-000000000001', 'ADMIN', 'Administrador'),
    ('00000000-0000-0000-0000-000000000002', 'MANAGER', 'Gestor'),
    ('00000000-0000-0000-0000-000000000003', 'FINANCE', 'Financeiro'),
    ('00000000-0000-0000-0000-000000000004', 'WAREHOUSE', 'Armazém'),
    ('00000000-0000-0000-0000-000000000005', 'COURIER', 'Entregador');

insert into code_sequences (name, next_value) values ('client', 1);
