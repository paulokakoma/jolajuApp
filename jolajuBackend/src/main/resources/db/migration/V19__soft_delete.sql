-- Apagar pela gestão: a linha fica com deleted_at e deixa de aparecer nas
-- consultas (Hibernate @SoftDelete). O histórico de eventos mantém-se.

alter table orders add column deleted_at timestamptz;
alter table deliveries add column deleted_at timestamptz;
alter table plans add column deleted_at timestamptz;
alter table promotions add column deleted_at timestamptz;
alter table products add column deleted_at timestamptz;
alter table finance_categories add column deleted_at timestamptz;
alter table finance_movements add column deleted_at timestamptz;
alter table payables add column deleted_at timestamptz;
alter table payable_occurrences add column deleted_at timestamptz;
alter table subscriptions add column deleted_at timestamptz;

-- Uma categoria apagada não impede criar outra com o mesmo nome.
alter table finance_categories drop constraint if exists uk_finance_categories_name_type;
create unique index if not exists uq_finance_categories_name_type_alive
    on finance_categories (name, type) where deleted_at is null;

-- Uma subscrição apagada não conta como a ativa do cliente.
drop index if exists uq_subscriptions_active_client;
create unique index uq_subscriptions_active_client
    on subscriptions (client_id) where status = 'ATIVA' and deleted_at is null;
