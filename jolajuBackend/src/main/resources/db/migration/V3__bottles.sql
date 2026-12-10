-- Garrafões: tipos, garrafões individuais, movimentos imutáveis, contagens e alertas.

create table bottle_types (
    id uuid primary key,
    name varchar(80) not null unique,
    capacity_liters integer not null,
    active boolean not null default true,
    created_at timestamptz not null,
    updated_at timestamptz not null
);

create table bottles (
    id uuid primary key,
    code varchar(40) not null unique,
    bottle_type_id uuid not null references bottle_types (id),
    physical_state varchar(20) not null,
    holder_type varchar(20) not null,
    holder_id uuid,
    condition varchar(20) not null,
    active boolean not null default true,
    provisional boolean not null default false,
    acquired_at timestamptz not null,
    created_at timestamptz not null,
    updated_at timestamptz not null,
    version bigint not null default 0
);

create index idx_bottles_type on bottles (bottle_type_id);
create index idx_bottles_state_holder on bottles (physical_state, holder_type, holder_id);
create index idx_bottles_holder on bottles (holder_type, holder_id);
create index idx_bottles_active on bottles (active);

create table bottle_movements (
    id uuid primary key,
    bottle_id uuid not null references bottles (id),
    event_id uuid not null references operational_events (id),
    movement_type varchar(50) not null,
    from_state varchar(20) not null,
    from_holder_type varchar(20) not null,
    from_holder_id uuid,
    to_state varchar(20) not null,
    to_holder_type varchar(20) not null,
    to_holder_id uuid,
    actor_id uuid,
    actor_role varchar(40),
    device_id varchar(120),
    reason varchar(300),
    notes varchar(500),
    occurred_at timestamptz not null,
    received_at timestamptz not null,
    correlation_id uuid,
    reversed_by_movement_id uuid references bottle_movements (id),
    created_at timestamptz not null
);

create index idx_bottle_movements_bottle on bottle_movements (bottle_id);
create index idx_bottle_movements_event on bottle_movements (event_id);
create index idx_bottle_movements_occurred on bottle_movements (occurred_at);
create index idx_bottle_movements_correlation on bottle_movements (correlation_id);

create table bottle_counts (
    id uuid primary key,
    location_type varchar(20) not null,
    location_id uuid,
    status varchar(20) not null,
    notes varchar(500),
    created_by uuid references users (id),
    created_at timestamptz not null,
    closed_at timestamptz,
    closed_by uuid references users (id)
);

create table bottle_count_items (
    id uuid primary key,
    count_id uuid not null references bottle_counts (id) on delete cascade,
    bottle_type_id uuid not null references bottle_types (id),
    physical_state varchar(20) not null,
    counted_quantity integer not null,
    system_quantity integer not null,
    difference_quantity integer not null
);

create index idx_bottle_count_items_count on bottle_count_items (count_id);

create table bottle_occurrences (
    id uuid primary key,
    bottle_id uuid references bottles (id),
    type varchar(40) not null,
    status varchar(20) not null,
    description varchar(500) not null,
    reported_by uuid references users (id),
    resolved_by uuid references users (id),
    resolution_notes varchar(500),
    created_at timestamptz not null,
    resolved_at timestamptz
);

create index idx_bottle_occurrences_status on bottle_occurrences (status);
create index idx_bottle_occurrences_bottle on bottle_occurrences (bottle_id);

insert into code_sequences (name, next_value) values ('bottle', 1) on conflict (name) do nothing;
insert into code_sequences (name, next_value) values ('bottle_tmp', 1) on conflict (name) do nothing;
