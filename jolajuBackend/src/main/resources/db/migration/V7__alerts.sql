-- Alertas persistidos (contas a pagar a vencer e vencidas).
-- Um alerta por (tipo, ocorrência); "lido" não é "pago" e não o apaga.
create table alerts (
    id uuid primary key,
    alert_type varchar(30) not null,
    occurrence_id uuid not null references payable_occurrences (id),
    payable_id uuid not null references payables (id),
    title varchar(160) not null,
    message varchar(400) not null,
    priority smallint not null,
    status varchar(20) not null,
    silenced_reason varchar(300),
    read_at timestamptz,
    resolved_at timestamptz,
    created_at timestamptz not null,
    updated_at timestamptz not null,
    constraint uk_alert_type_occurrence unique (alert_type, occurrence_id)
);

create index idx_alerts_status on alerts (status, priority);
