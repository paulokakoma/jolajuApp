package com.jolaju.backend.client;

import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;

public interface ClientRepository extends JpaRepository<Client, UUID>, JpaSpecificationExecutor<Client> {

	/** Só clientes não apagados: o telefone de um cliente apagado fica livre. */
	boolean existsByPhoneAndDeletedAtIsNull(String phone);

	boolean existsByPhoneAndDeletedAtIsNullAndIdNot(String phone, UUID id);

	Optional<Client> findFirstByPhoneAndDeletedAtIsNull(String phone);

	Optional<Client> findByCode(String code);

}
