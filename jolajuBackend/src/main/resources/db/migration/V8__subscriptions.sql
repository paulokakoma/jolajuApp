-- Planos mensais, promoções e subscrições dos clientes. Uma subscrição gera
-- sozinha as entregas do ciclo (N abastecimentos de X em X dias) e renova-se
-- até o gestor a terminar.

create table plans (
    id uuid primary key,
    name varchar(120) not null,
    refills_per_cycle integer not null check (refills_per_cycle > 0),
    interval_days integer not null check (interval_days > 0),
    bottles_per_refill integer not null default 1 check (bottles_per_refill > 0),
    price numeric(14, 2) not null check (price >= 0),
    active boolean not null default true,
    created_at timestamptz not null,
    updated_at timestamptz not null
);

create table promotions (
    id uuid primary key,
    name varchar(120) not null,
    discount_percent numeric(5, 2) not null default 0
        check (discount_percent >= 0 and discount_percent <= 100),
    free_refills integer not null default 0 check (free_refills >= 0),
    starts_on date,
    ends_on date,
    active boolean not null default true,
    created_at timestamptz not null,
    updated_at timestamptz not null
);

create table subscriptions (
    id uuid primary key,
    client_id uuid not null references clients (id),
    plan_id uuid not null references plans (id),
    promotion_id uuid references promotions (id),
    status varchar(20) not null,
    starts_on date not null,
    cycle_number integer not null default 1,
    cycle_starts_on date not null,
    cycle_ends_on date not null,
    refills_per_cycle integer not null,
    free_refills integer not null default 0,
    interval_days integer not null,
    bottles_per_refill integer not null,
    plan_price numeric(14, 2) not null,
    discount_percent numeric(5, 2) not null default 0,
    price numeric(14, 2) not null,
    end_reason varchar(300),
    ended_at timestamptz,
    created_at timestamptz not null,
    updated_at timestamptz not null
);

create index idx_subscriptions_client on subscriptions (client_id);
create index idx_subscriptions_status on subscriptions (status, cycle_ends_on);
-- Um cliente só tem uma subscrição ativa de cada vez.
create unique index uq_subscriptions_active_client
    on subscriptions (client_id) where status = 'ATIVA';

create table subscription_deliveries (
    id uuid primary key,
    subscription_id uuid not null references subscriptions (id),
    cycle_number integer not null,
    kind varchar(20) not null,
    scheduled_on date not null,
    order_id uuid not null references orders (id),
    delivery_id uuid not null references deliveries (id),
    created_at timestamptz not null
);

create index idx_subscription_deliveries_sub
    on subscription_deliveries (subscription_id, cycle_number);
