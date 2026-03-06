package com.letsplay.user;

import com.letsplay.common.exception.ConflictException;
import com.letsplay.common.exception.ResourceNotFoundException;
import com.letsplay.user.dto.UserCreateRequest;
import com.letsplay.user.dto.UserResponse;
import com.letsplay.user.dto.UserUpdateRequest;
import java.util.List;
import org.bson.types.ObjectId;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;

@Service
public class UserService {

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;

    public UserService(UserRepository userRepository, PasswordEncoder passwordEncoder) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
    }

    public List<UserResponse> getAllUsers() {
        return userRepository.findAll().stream().map(this::toResponse).toList();
    }

    public UserResponse getUserById(String id) {
        User user = getUserEntity(id);
        return toResponse(user);
    }

    public UserResponse createUser(UserCreateRequest request) {
        String email = request.getEmail().trim().toLowerCase();
        if (userRepository.existsByEmail(email)) {
            throw new ConflictException("Email already registered");
        }

        User user = new User();
        user.setName(request.getName().trim());
        user.setEmail(email);
        user.setPassword(passwordEncoder.encode(request.getPassword()));
        user.setRole(request.getRole());

        return toResponse(userRepository.save(user));
    }

    public UserResponse updateUser(String id, UserUpdateRequest request) {
        User user = getUserEntity(id);

        String email = request.getEmail().trim().toLowerCase();
        if (!user.getEmail().equalsIgnoreCase(email) && userRepository.existsByEmail(email)) {
            throw new ConflictException("Email already registered");
        }

        user.setName(request.getName().trim());
        user.setEmail(email);
        if (request.getPassword() != null && !request.getPassword().isBlank()) {
            user.setPassword(passwordEncoder.encode(request.getPassword()));
        }
        user.setRole(request.getRole());

        return toResponse(userRepository.save(user));
    }

    public void deleteUser(String id) {
        User user = getUserEntity(id);
        userRepository.delete(user);
    }

    public User getUserEntity(String id) {
        validateObjectId(id);
        return userRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("User not found"));
    }

    private UserResponse toResponse(User user) {
        return new UserResponse(user.getId(), user.getName(), user.getEmail(), user.getRole());
    }

    private void validateObjectId(String id) {
        if (!ObjectId.isValid(id)) {
            throw new IllegalArgumentException("Invalid user id format");
        }
    }
}