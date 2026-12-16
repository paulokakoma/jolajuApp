-- Último cliente de cada garrafão (controlo de danos): preenchido quando o
-- garrafão sai de um cliente (recolha). O histórico completo está nos
-- movimentos.
alter table bottles add column last_client_id uuid;
alter table bottles add column last_client_name varchar(120);
alter table bottles add column last_returned_at timestamp with time zone;
