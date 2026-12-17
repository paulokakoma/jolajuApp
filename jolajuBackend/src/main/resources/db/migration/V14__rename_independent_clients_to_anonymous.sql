UPDATE clients
SET customer_type = 'ANONIMO'
WHERE UPPER(customer_type) = 'INDEPENDENTE';
