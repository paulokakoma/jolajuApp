-- Financeiro: categorias, movimentos imutáveis, contas a pagar e ocorrências.

create table finance_categories (
    id uuid primary key,
    name varchar(80) not null,
    type varchar(10) not null,
    active boolean not null default true,
    created_at timestamptz not null,
    updated_at timestamptz not null,
    constraint uk_finance_categories_name_type unique (name, type)
);

create table finance_movements (
    id uuid primary key,
    movement_type varchar(10) not null,
    amount numeric(14,2) not null,
    occurred_at timestamptz not null,
    category_id uuid not null references finance_categories (id),
    description varchar(300) not null,
    payment_method varchar(30) not null,
    reference varchar(120),
    responsible_id uuid references users (id),
    client_id uuid references clients (id),
    order_id uuid references orders (id),
    delivery_id uuid references deliveries (id),
    payable_occurrence_id uuid,
    reversed_movement_id uuid references finance_movements (id),
    device_id varchar(120),
    created_offline boolean not null default false,
    created_at timestamptz not null
);

create index idx_finance_movements_type on finance_movements (movement_type);
create index idx_finance_movements_occurred on finance_movements (occurred_at);
create index idx_finance_movements_category on finance_movements (category_id);
create index idx_finance_movements_delivery on finance_movements (delivery_id);
create index idx_finance_movements_payable_occ on finance_movements (payable_occurrence_id);

create table payables (
    id uuid primary key,
    name varchar(120) not null,
    payee varchar(120) not null,
    category_id uuid not null references finance_categories (id),
    payable_type varchar(20) not null,
    estimated_amount numeric(14,2) not null,
    fixed_amount numeric(14,2),
    due_day integer not null,
    alert_day integer,
    alert_days_before integer,
    recurrence varchar(20) not null,
    start_date date not null,
    end_date date,
    responsible_id uuid references users (id),
    notes varchar(500),
    active boolean not null default true,
    created_at timestamptz not null,
    updated_at timestamptz not null
);

create table payable_occurrences (
    id uuid primary key,
    payable_id uuid not null references payables (id),
    period varchar(7) not null,
    due_date date not null,
    alert_date date not null,
    expected_amount numeric(14,2) not null,
    confirmed_amount numeric(14,2),
    paid_amount numeric(14,2) not null default 0,
    status varchar(20) not null,
    paid_at timestamptz,
    cancelled_reason varchar(300),
    created_at timestamptz not null,
    updated_at timestamptz not null,
    constraint uk_payable_occurrence_period unique (payable_id, period)
);

create index idx_payable_occurrences_due on payable_occurrences (due_date);
create index idx_payable_occurrences_status on payable_occurrences (status);
create index idx_payable_occurrences_alert on payable_occurrences (alert_date);
