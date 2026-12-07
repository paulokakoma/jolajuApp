package com.jolaju.backend.client;

import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;

public interface ClientRepository extends JpaRepository<Client, UUID>, JpaSpecificationExecutor<Client> {

	boolean existsByPhone(String phone);

	Optional<Client> findByPhone(String phone);

	Optional<Client> findByCode(String code);

}
