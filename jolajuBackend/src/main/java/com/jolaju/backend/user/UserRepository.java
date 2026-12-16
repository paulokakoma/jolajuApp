package com.jolaju.backend.user;

import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface UserRepository extends JpaRepository<User, UUID> {

	Optional<User> findByUsernameIgnoreCase(String username);

	boolean existsByUsernameIgnoreCase(String username);

	@org.springframework.data.jpa.repository.Query(
			"select u from User u join u.roles r where r.code = :code order by u.createdAt")
	java.util.List<User> findByRole(@org.springframework.data.repository.query.Param("code") RoleCode code);

}
