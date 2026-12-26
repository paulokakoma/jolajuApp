package com.jolaju.backend.order;
import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
public interface OrderRepository extends JpaRepository<Order, UUID> {
	@Query("select o.id from Order o where o.clientId = :clientId")
	List<UUID> findIdsByClientId(@Param("clientId") UUID clientId);

	/** Encomendas por concluir de clientes apagados. */
	@Query("select o from Order o where o.status <> com.jolaju.backend.order.OrderStatus.CONCLUIDA "
			+ "and o.clientId in (select c.id from Client c where c.deletedAt is not null)")
	List<Order> findOpenOfDeletedClients();

	List<Order> findByClientIdAndStatusNot(UUID clientId, OrderStatus status);
}
