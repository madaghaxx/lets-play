package com.letsplay.user.dto;

import com.letsplay.user.Role;

public class UserResponse {

    private String id;
    private String name;
    private String email;
    private Role role;

    public UserResponse(String id, String name, String email, Role role) {
        this.id = id;
        this.name = name;
        this.email = email;
        this.role = role;
    }

    public String getId() {
        return id;
    }

    public String getName() {
        return name;
    }

    public String getEmail() {
        return email;
    }

    public Role getRole() {
        return role;
    }
}