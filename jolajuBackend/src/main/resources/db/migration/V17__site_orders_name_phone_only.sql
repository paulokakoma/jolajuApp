-- O site passa a pedir só o nome e o telefone de quem compra.
alter table site_orders alter column customer_email drop not null;
