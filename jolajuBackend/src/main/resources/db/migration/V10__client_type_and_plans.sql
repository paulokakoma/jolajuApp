-- Tipo de cliente: SUBSCRITO (planos) ou INDEPENDENTE (comprou galão +
-- dispensador e abastece quando liga). Os subscritos têm prioridade.
alter table clients add column customer_type varchar(20);

-- Planos de 30 dias (ids fixos, os mesmos nas apps).
insert into plans (id, name, refills_per_cycle, interval_days, bottles_per_refill, price, active, created_at, updated_at)
values
    ('00000000-0000-4000-9000-000000000001', 'Plano Normal (5 em 5 dias)', 6, 5, 1, 6000, true, now(), now()),
    ('00000000-0000-4000-9000-000000000002', 'Plano 3 em 3 dias', 10, 3, 1, 10000, true, now(), now())
on conflict (id) do nothing;
