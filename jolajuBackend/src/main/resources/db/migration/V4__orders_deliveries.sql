-- Produtos, encomendas e entregas.

create table products (
    id uuid primary key,
    name varchar(120) not null,
    size_label varchar(60),
    unit_price numeric(14,2) not null,
    active boolean not null default true,
    created_at timestamptz not null,
    updated_at timestamptz not null
);

create table orders (
    id uuid primary key,
    code varchar(20) not null unique,
    client_id uuid not null references clients (id),
    status varchar(30) not null,
    address_snapshot varchar(300) not null,
    delivery_window varchar(120),
    notes varchar(500),
    total_amount numeric(14,2) not null,
    source varchar(30) not null,
    created_by uuid references users (id),
    created_at timestamptz not null,
    updated_at timestamptz not null,
    version bigint not null default 0
);

create index idx_orders_client on orders (client_id);
create index idx_orders_status on orders (status);
create index idx_orders_created on orders (created_at);

create table order_items (
    id uuid primary key,
    order_id uuid not null references orders (id) on delete cascade,
    product_id uuid references products (id),
    description varchar(160) not null,
    quantity integer not null,
    unit_price numeric(14,2) not null,
    line_total numeric(14,2) not null
);

create index idx_order_items_order on order_items (order_id);

create table deliveries (
    id uuid primary key,
    code varchar(20) not null unique,
    order_id uuid not null unique references orders (id),
    courier_id uuid references users (id),
    status varchar(30) not null,
    scheduled_for timestamptz,
    started_at timestamptz,
    completed_at timestamptz,
    failure_reason varchar(300),
    rescheduled_for timestamptz,
    notes varchar(500),
    created_at timestamptz not null,
    updated_at timestamptz not null,
    version bigint not null default 0
);

create index idx_deliveries_courier on deliveries (courier_id);
create index idx_deliveries_status on deliveries (status);
create index idx_deliveries_scheduled on deliveries (scheduled_for);

create table delivery_items (
    id uuid primary key,
    delivery_id uuid not null references deliveries (id) on delete cascade,
    order_item_id uuid references order_items (id),
    product_id uuid references products (id),
    description varchar(160) not null,
    quantity_ordered integer not null,
    quantity_delivered integer not null default 0
);

create index idx_delivery_items_delivery on delivery_items (delivery_id);

create table delivery_occurrences (
    id uuid primary key,
    delivery_id uuid not null references deliveries (id) on delete cascade,
    type varchar(40) not null,
    description varchar(500) not null,
    reported_by uuid references users (id),
    created_at timestamptz not null
);

create index idx_delivery_occurrences_delivery on delivery_occurrences (delivery_id);

insert into code_sequences (name, next_value) values ('order', 1) on conflict (name) do nothing;
insert into code_sequences (name, next_value) values ('delivery', 1) on conflict (name) do nothing;
