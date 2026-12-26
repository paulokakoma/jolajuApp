package com.jolaju.backend.bottle;

import java.util.List;
import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface BottleRepository extends JpaRepository<Bottle, UUID>,
		org.springframework.data.jpa.repository.JpaSpecificationExecutor<Bottle> {
	/** Só garrafões não apagados: o código de um garrafão apagado fica livre. */
	Optional<Bottle> findFirstByCodeAndDeletedAtIsNull(String code);

	/** Códigos GAR- em uso (garrafões não apagados). */
	@org.springframework.data.jpa.repository.Query(
			"select b.code from Bottle b where b.deletedAt is null and b.code like 'GAR-%'")
	java.util.List<String> findAliveGarCodes();
	boolean existsByCodeIgnoreCaseAndDeletedAtIsNullAndIdNot(String code, UUID id);
	List<Bottle> findByHolderTypeAndHolderId(HolderType holderType, UUID holderId);
	List<Bottle> findByHolderType(HolderType holderType);

	@Query("select b.physicalState, b.holderType, b.holderId, b.bottleType.id, b.bottleType.name, count(b) " +
			"from Bottle b where b.active = true " +
			"group by b.physicalState, b.holderType, b.holderId, b.bottleType.id, b.bottleType.name")
	List<Object[]> summarizeBalances();

	@Query("select count(b) from Bottle b where b.active = true and b.bottleType = :type and b.physicalState = :state and b.holderType = :holderType and (:holderId is null or b.holderId = :holderId)")
	long countForLocation(@Param("type") BottleType type, @Param("state") BottleState state,
			@Param("holderType") HolderType holderType, @Param("holderId") UUID holderId);
}
