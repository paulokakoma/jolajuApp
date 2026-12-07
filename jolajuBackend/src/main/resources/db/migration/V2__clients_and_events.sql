-- Clientes e registo operacional imutável.

create table clients (
    id uuid primary key,
    code varchar(20) not null unique,
    name varchar(120) not null,
    phone varchar(16) not null,
    phone_raw varchar(40) not null,
    block varchar(80) not null,
    residence_type varchar(30) not null,
    building varchar(80),
    apartment varchar(30),
    location_reference varchar(200) not null,
    notes varchar(500),
    status varchar(20) not null,
    source varchar(30) not null,
    campaign_id uuid,
    registered_by uuid references users (id),
    consent_operational boolean not null,
    consent_marketing boolean not null default false,
    consent_version varchar(40),
    inactive_at timestamptz,
    created_at timestamptz not null,
    updated_at timestamptz not null,
    version bigint not null default 0
);

create index idx_clients_phone on clients (phone);
create index idx_clients_status on clients (status);
create index idx_clients_created_at on clients (created_at);
create index idx_clients_campaign on clients (campaign_id);

create table operational_events (
    id uuid primary key,
    server_sequence bigserial not null,
    event_type varchar(80) not null,
    schema_version integer not null,
    aggregate_type varchar(40) not null,
    aggregate_id uuid not null,
    actor_id uuid,
    actor_role varchar(40),
    device_id varchar(120),
    app_version varchar(40),
    occurred_at timestamptz not null,
    received_at timestamptz not null,
    correlation_id uuid,
    causation_id uuid,
    idempotency_key varchar(120) not null unique,
    payload text not null,
    created_at timestamptz not null default now()
);

create index idx_operational_events_aggregate on operational_events (aggregate_type, aggregate_id);
create index idx_operational_events_occurred_at on operational_events (occurred_at);
create index idx_operational_events_type on operational_events (event_type);
create index idx_operational_events_actor on operational_events (actor_id);
