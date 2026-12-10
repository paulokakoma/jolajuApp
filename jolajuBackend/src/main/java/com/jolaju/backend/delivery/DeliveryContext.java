package com.jolaju.backend.delivery;

import com.jolaju.backend.client.ClientRepository;
import com.jolaju.backend.delivery.dto.DeliveryResponse;
import com.jolaju.backend.order.OrderRepository;
import com.jolaju.backend.user.UserRepository;
import org.springframework.stereotype.Component;

/** Acrescenta à resposta da entrega o cliente e o nome do entregador. */
@Component
public class DeliveryContext {

	private final OrderRepository orderRepository;
	private final ClientRepository clientRepository;
	private final UserRepository userRepository;

	public DeliveryContext(OrderRepository orderRepository, ClientRepository clientRepository,
			UserRepository userRepository) {
		this.orderRepository = orderRepository;
		this.clientRepository = clientRepository;
		this.userRepository = userRepository;
	}

	public DeliveryResponse enrich(DeliveryResponse response) {
		var client = orderRepository.findById(response.orderId())
				.flatMap(order -> clientRepository.findById(order.getClientId()))
				.orElse(null);
		String courierName = response.courierId() == null ? null
				: userRepository.findById(response.courierId()).map(u -> u.getFullName()).orElse(null);
		return response.withContext(client == null ? null : client.getId(),
				client == null ? null : client.getName(), client == null ? null : client.getPhone(), courierName);
	}
}
