-- Cópia cifrada (AES-GCM) da palavra-passe das contas de entregador e
-- operador, para o gestor a poder ver. Só existe para senhas definidas
-- depois desta versão; as antigas só têm o hash.
alter table users add column password_copy varchar(255);
