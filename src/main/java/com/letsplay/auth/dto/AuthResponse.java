package com.letsplay.auth.dto;

public class AuthResponse {

    private String token;
    private String tokenType;
    private String userId;
    private String email;
    private String role;

    public AuthResponse(String token, String tokenType, String userId, String email, String role) {
        this.token = token;
        this.tokenType = tokenType;
        this.userId = userId;
        this.email = email;
        this.role = role;
    }

    public String getToken() {
        return token;
    }

    public String getTokenType() {
        return tokenType;
    }

    public String getUserId() {
        return userId;
    }

    public String getEmail() {
        return email;
    }

    public String getRole() {
        return role;
    }
}