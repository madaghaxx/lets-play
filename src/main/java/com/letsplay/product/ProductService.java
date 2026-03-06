package com.letsplay.product;

import com.letsplay.common.exception.ForbiddenOperationException;
import com.letsplay.common.exception.ResourceNotFoundException;
import com.letsplay.product.dto.ProductCreateRequest;
import com.letsplay.product.dto.ProductResponse;
import com.letsplay.product.dto.ProductUpdateRequest;
import com.letsplay.security.UserPrincipal;
import com.letsplay.user.Role;
import java.util.List;
import org.bson.types.ObjectId;
import org.springframework.stereotype.Service;

@Service
public class ProductService {

    private final ProductRepository productRepository;

    public ProductService(ProductRepository productRepository) {
        this.productRepository = productRepository;
    }

    public List<ProductResponse> getAllProducts() {
        return productRepository.findAll().stream().map(this::toResponse).toList();
    }

    public ProductResponse getProductById(String id) {
        return toResponse(getProductEntity(id));
    }

    public ProductResponse createProduct(ProductCreateRequest request, UserPrincipal principal) {
        Product product = new Product();
        product.setName(request.getName().trim());
        product.setDescription(request.getDescription().trim());
        product.setPrice(request.getPrice());
        product.setUserId(principal.getId());

        return toResponse(productRepository.save(product));
    }

    public ProductResponse updateProduct(String id, ProductUpdateRequest request, UserPrincipal principal) {
        Product product = getProductEntity(id);
        validateOwnershipOrAdmin(product, principal);

        product.setName(request.getName().trim());
        product.setDescription(request.getDescription().trim());
        product.setPrice(request.getPrice());

        return toResponse(productRepository.save(product));
    }

    public void deleteProduct(String id, UserPrincipal principal) {
        Product product = getProductEntity(id);
        validateOwnershipOrAdmin(product, principal);
        productRepository.delete(product);
    }

    private void validateOwnershipOrAdmin(Product product, UserPrincipal principal) {
        boolean isAdmin = principal.getRole() == Role.ROLE_ADMIN;
        boolean isOwner = product.getUserId().equals(principal.getId());
        if (!isAdmin && !isOwner) {
            throw new ForbiddenOperationException("Only product owner or admin can perform this action");
        }
    }

    private Product getProductEntity(String id) {
        validateObjectId(id);
        return productRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Product not found"));
    }

    private ProductResponse toResponse(Product product) {
        return new ProductResponse(
                product.getId(),
                product.getName(),
                product.getDescription(),
                product.getPrice(),
                product.getUserId()
        );
    }

    private void validateObjectId(String id) {
        if (!ObjectId.isValid(id)) {
            throw new IllegalArgumentException("Invalid product id format");
        }
    }
}