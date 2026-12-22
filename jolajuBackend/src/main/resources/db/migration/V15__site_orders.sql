-- Pedidos de planos feitos no site (jolaju.shop), pagos por referência
-- Multicaixa através da PayGo.
create table site_orders (
    id uuid primary key,
    plan_code varchar(40) not null,
    plan_name varchar(120) not null,
    amount numeric(18, 2) not null,
    customer_name varchar(120) not null,
    customer_email varchar(160) not null,
    customer_phone varchar(20) not null,
    status varchar(20) not null,
    paygo_payment_id varchar(60) unique,
    entity varchar(10),
    reference_number varchar(20),
    expires_at timestamptz,
    paid_at timestamptz,
    created_ip varchar(64),
    created_at timestamptz not null,
    updated_at timestamptz not null
);

create index idx_site_orders_status on site_orders (status, created_at);

-- Cada aviso recebido da PayGo, tal como chegou (auditoria e diagnóstico).
create table paygo_webhook_events (
    id uuid primary key,
    signature_valid boolean not null,
    payment_id varchar(60),
    body varchar(10000) not null,
    received_at timestamptz not null
);

create index idx_paygo_webhook_payment on paygo_webhook_events (payment_id, received_at);
