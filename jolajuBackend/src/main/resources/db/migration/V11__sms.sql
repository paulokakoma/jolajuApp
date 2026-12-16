-- SMS aos clientes (enviados pela MIMO). Postos na fila pelas apps (também
-- offline, via sincronização) e enviados pelo servidor em segundo plano.
create table sms_messages (
    id uuid primary key,
    client_id uuid references clients (id),
    phone varchar(20) not null,
    text varchar(640) not null,
    status varchar(20) not null,
    provider_id varchar(60),
    error varchar(300),
    attempts integer not null default 0,
    created_by uuid,
    created_at timestamptz not null,
    sent_at timestamptz,
    updated_at timestamptz not null
);

create index idx_sms_status on sms_messages (status, created_at);
create index idx_sms_client on sms_messages (client_id, created_at);
