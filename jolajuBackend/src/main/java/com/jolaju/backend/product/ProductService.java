package com.jolaju.backend.product;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.product.dto.ProductRequest;
import com.jolaju.backend.product.dto.ProductResponse;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
@Service
public class ProductService {
	private final ProductRepository repository;
	public ProductService(ProductRepository repository) { this.repository = repository; }
	@Transactional
	public ProductResponse create(ProductRequest request) {
		Product product = new Product(UUID.randomUUID(), request.name().trim(), trim(request.sizeLabel()), request.unitPrice(), request.active() == null || request.active(), Instant.now());
		return ProductResponse.from(repository.save(product));
	}
	@Transactional
	public ProductResponse update(UUID id, ProductRequest request) {
		Product product = repository.findById(id).orElseThrow(() -> ApiException.notFound("PRODUCT_NOT_FOUND", "Produto não encontrado."));
		product.update(request.name().trim(), trim(request.sizeLabel()), request.unitPrice(), request.active() == null || request.active(), Instant.now());
		return ProductResponse.from(repository.save(product));
	}
	/** Criado ou alterado offline: o id vem do dispositivo. */
	@Transactional
	public ProductResponse upsert(UUID id, ProductRequest request) {
		Product product = repository.findById(id).orElse(null);
		if (product == null) {
			product = new Product(id, request.name().trim(), trim(request.sizeLabel()), request.unitPrice(),
					request.active() == null || request.active(), Instant.now());
		}
		else {
			product.update(request.name().trim(), trim(request.sizeLabel()), request.unitPrice(),
					request.active() == null || request.active(), Instant.now());
		}
		return ProductResponse.from(repository.save(product));
	}

	@Transactional
	public boolean delete(UUID id) {
		return repository.findById(id).map(p -> {
			repository.delete(p);
			return true;
		}).orElse(false);
	}

	@Transactional(readOnly = true)
	public List<ProductResponse> list() { return repository.findAll().stream().map(ProductResponse::from).toList(); }
	@Transactional(readOnly = true)
	public ProductResponse get(UUID id) { return ProductResponse.from(repository.findById(id).orElseThrow(() -> ApiException.notFound("PRODUCT_NOT_FOUND", "Produto não encontrado."))); }
	private String trim(String v) { return v == null || v.isBlank() ? null : v.trim(); }
}
