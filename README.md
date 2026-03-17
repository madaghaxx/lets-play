# Let's Play API

Secure RESTful CRUD API built with Spring Boot and MongoDB.

## Features

- JWT authentication (`/auth/register`, `/auth/login`)
- Role-based authorization (`ROLE_ADMIN`, `ROLE_USER`)
- Product CRUD with owner-or-admin write rules
- Admin-only user management CRUD
- BCrypt password hashing
- Global JSON error handling with meaningful HTTP status codes
- Input validation and basic NoSQL injection safeguards

## Tech Stack

- Java 17
- Spring Boot 3.x
- Spring Security + JWT (`jjwt`)
- Spring Data MongoDB
- Maven
- Docker / Docker Compose

## Run Locally

### 1) Prerequisites

- Java 17+
- MongoDB running locally or remotely
- Docker (optional, for containerized run)

### 2) Quick Setup (Recommended)

Create your local environment file:

```bash
cp .env.example .env
```

Generate a strong JWT secret:

```bash
openssl rand -base64 64
```

Open `.env` and set:

- `JWT_SECRET=<paste-generated-secret>`
- `MONGODB_URI=<your-mongo-uri>`

If you run MongoDB locally, keep:

```env
MONGODB_URI=mongodb://localhost:27017/lets_play_db
```

### 3) Environment Variables

Create a local env file from the template:

```bash
cp .env.example .env
```

Generate a strong JWT secret (Base64):

```bash
openssl rand -base64 64
```

Set the generated value in `.env` as `JWT_SECRET`.

- `MONGODB_URI` (default: `mongodb://localhost:27017/lets_play_db`)
- `JWT_SECRET` (**required**, Base64-encoded secret)
- `JWT_EXPIRATION_MS` (default: `3600000` = 1 hour)
- `PORT` (default: `8080`)
- `SSL_ENABLED` (default: `false`)
- `SSL_KEY_STORE` (path to PKCS12/JKS keystore)
- `SSL_KEY_STORE_PASSWORD`
- `SSL_KEY_STORE_TYPE` (default: `PKCS12`)

### 4) Start

```bash
./mvnw spring-boot:run
```

Application URL: `http://localhost:8080`

## Run with Docker

Start API + MongoDB:

```bash
cp .env.example .env
# set JWT_SECRET in .env first
docker compose up --build
```

Stop and remove containers:

```bash
docker compose down
```

The API is exposed on `http://localhost:8080`.

## Quick API Test Flow

### 1) Register

```bash
curl -X POST http://localhost:8080/auth/register \
  -H "Content-Type: application/json" \
  -d '{"name":"Test User","email":"test@example.com","password":"SecurePass123"}'
```

Copy `token` from the response.

### 2) Create Product (Authenticated)

```bash
curl -X POST http://localhost:8080/products \
  -H "Authorization: Bearer <TOKEN>" \
  -H "Content-Type: application/json" \
  -d '{"name":"Keyboard","description":"Mechanical keyboard","price":79.99}'
```

### 3) Get Products (Public)

```bash
curl http://localhost:8080/products
```

## Test

Run tests with Maven Wrapper:

```bash
./mvnw test
```

## Authentication

Use token in header:

```http
Authorization: Bearer <JWT>
```

## Access Rules

- Public:
  - `GET /products`
  - `GET /products/{id}`
  - `POST /auth/register`
  - `POST /auth/login`
- Authenticated users:
  - `POST /products`
  - `PUT /products/{id}` (owner or admin)
  - `DELETE /products/{id}` (owner or admin)
- Admin only:
  - `GET /users`
  - `GET /users/{id}`
  - `POST /users`
  - `PUT /users/{id}`
  - `DELETE /users/{id}`

## Endpoints

### Auth

- `POST /auth/register`
  - body: `{ "name", "email", "password" }`
  - returns `201 Created` + token payload

- `POST /auth/login`
  - body: `{ "email", "password" }`
  - returns `200 OK` + token payload

### Products

- `GET /products` → `200 OK`
- `GET /products/{id}` → `200 OK` / `404 Not Found`
- `POST /products` → `201 Created`
- `PUT /products/{id}` → `200 OK`, `403 Forbidden`, `404 Not Found`
- `DELETE /products/{id}` → `204 No Content`, `403 Forbidden`, `404 Not Found`

Product body:

```json
{
  "name": "Keyboard",
  "description": "Mechanical keyboard",
  "price": 79.99
}
```

### Users (Admin)

- `GET /users` → `200 OK`
- `GET /users/{id}` → `200 OK` / `404 Not Found`
- `POST /users` → `201 Created`
- `PUT /users/{id}` → `200 OK`
- `DELETE /users/{id}` → `204 No Content`

User create/update body:

```json
{
  "name": "Admin User",
  "email": "admin@example.com",
  "password": "SecurePass123",
  "role": "ROLE_ADMIN"
}
```

## Error Format

All errors are returned as JSON:

```json
{
  "timestamp": "2026-03-06T10:00:00Z",
  "status": 400,
  "error": "Bad Request",
  "message": "Validation failed",
  "path": "/products",
  "details": ["name: must not be blank"]
}
```

## Security Notes

- Passwords are hashed with BCrypt before storage.
- Password fields are never returned in API responses.
- API is stateless with JWT bearer tokens.
- Configure HTTPS at deployment/reverse-proxy layer for secure transport.
- Never commit `.env` to GitHub; use `.env.example` for shared configuration.
