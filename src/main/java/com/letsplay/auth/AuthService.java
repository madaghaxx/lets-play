package com.letsplay.auth;

import com.letsplay.auth.dto.AuthResponse;
import com.letsplay.auth.dto.LoginRequest;
import com.letsplay.auth.dto.RegisterRequest;
import com.letsplay.common.exception.ConflictException;
import com.letsplay.security.JwtService;
import com.letsplay.security.UserPrincipal;
import com.letsplay.user.Role;
import com.letsplay.user.User;
import com.letsplay.user.UserRepository;
import org.springframework.security.authentication.AuthenticationManager;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;

@Service
public class AuthService {

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final AuthenticationManager authenticationManager;
    private final JwtService jwtService;

    public AuthService(UserRepository userRepository,
                       PasswordEncoder passwordEncoder,
                       AuthenticationManager authenticationManager,
                       JwtService jwtService) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
        this.authenticationManager = authenticationManager;
        this.jwtService = jwtService;
    }

    public AuthResponse register(RegisterRequest request) {
        String email = request.getEmail().trim().toLowerCase();
        if (userRepository.existsByEmail(email)) {
            throw new ConflictException("Email already registered");
        }

        User user = new User();
        user.setName(request.getName().trim());
        user.setEmail(email);
        user.setPassword(passwordEncoder.encode(request.getPassword()));
        user.setRole(Role.ROLE_USER);

        User saved = userRepository.save(user);
        UserPrincipal principal = new UserPrincipal(saved.getId(), saved.getEmail(), saved.getPassword(), saved.getRole());
        String token = jwtService.generateToken(principal);
        return new AuthResponse(token, "Bearer", saved.getId(), saved.getEmail(), saved.getRole().name());
    }

    public AuthResponse login(LoginRequest request) {
        Authentication authentication = authenticationManager.authenticate(
                new UsernamePasswordAuthenticationToken(request.getEmail().trim().toLowerCase(), request.getPassword())
        );

        String email = authentication.getName();
        User user = userRepository.findByEmail(email)
                .orElseThrow(() -> new UsernameNotFoundException("Invalid credentials"));

        UserPrincipal principal = new UserPrincipal(user.getId(), user.getEmail(), user.getPassword(), user.getRole());
        String token = jwtService.generateToken(principal);

        return new AuthResponse(token, "Bearer", user.getId(), user.getEmail(), user.getRole().name());
    }
}