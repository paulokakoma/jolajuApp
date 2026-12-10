package com.jolaju.backend.product;
import java.net.URI;
import java.util.List;
import java.util.UUID;
import com.jolaju.backend.product.dto.ProductRequest;
import com.jolaju.backend.product.dto.ProductResponse;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;
@RestController
@RequestMapping("/api/v1/products")
@Tag(name = "Produtos")
@SecurityRequirement(name = "bearerAuth")
public class ProductController {
	private final ProductService service;
	public ProductController(ProductService service) { this.service = service; }
	@PostMapping @PreAuthorize("hasAnyRole('ADMIN','MANAGER')") @Operation(summary = "Criar produto")
	public ResponseEntity<ProductResponse> create(@Valid @RequestBody ProductRequest request) {
		ProductResponse created = service.create(request); return ResponseEntity.created(URI.create("/api/v1/products/" + created.id())).body(created);
	}
	@PutMapping("/{id}") @PreAuthorize("hasAnyRole('ADMIN','MANAGER')") @Operation(summary = "Atualizar produto")
	public ProductResponse update(@PathVariable UUID id, @Valid @RequestBody ProductRequest request) { return service.update(id, request); }
	@GetMapping @Operation(summary = "Listar produtos")
	public List<ProductResponse> list() { return service.list(); }
	@GetMapping("/{id}") @Operation(summary = "Obter produto")
	public ProductResponse get(@PathVariable UUID id) { return service.get(id); }
}
