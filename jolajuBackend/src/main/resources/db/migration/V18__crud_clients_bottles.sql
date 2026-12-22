-- Apagar clientes e garrafões pela gestão: saem das listas, o histórico fica.

alter table clients add column deleted_at timestamptz;

alter table bottles add column deleted_at timestamptz;
-- O código de um garrafão apagado pode voltar a ser usado.
alter table bottles drop constraint if exists bottles_code_key;
create unique index if not exists uq_bottles_code_alive on bottles (code) where deleted_at is null;

-- Só há clientes ativos e inativos.
update clients set status = 'ATIVO' where status in ('PROSPECTO', 'INTERESSADO');
