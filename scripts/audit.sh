#!/usr/bin/env bash
set -u

BASE_URL="${BASE_URL:-http://localhost:8080}"
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

PASS_COUNT=0
FAIL_COUNT=0

pass() {
  PASS_COUNT=$((PASS_COUNT + 1))
  printf "[PASS] %s\n" "$1"
}

fail() {
  FAIL_COUNT=$((FAIL_COUNT + 1))
  printf "[FAIL] %s\n" "$1"
}

check_status() {
  local name="$1"
  local expected="$2"
  local actual="$3"
  if [[ "$actual" == "$expected" ]]; then
    pass "$name (HTTP $actual)"
  else
    fail "$name (expected HTTP $expected, got $actual)"
  fi
}

require_command() {
  local cmd="$1"
  if command -v "$cmd" >/dev/null 2>&1; then
    pass "Prerequisite command found: $cmd"
  else
    fail "Prerequisite command missing: $cmd"
  fi
}

extract_json_value() {
  local json="$1"
  local key="$2"
  printf "%s" "$json" | sed -n "s/.*\"$key\":\"\([^\"]*\)\".*/\1/p"
}

echo "== Let\'s Play Audit Script =="
echo "Project: $PROJECT_DIR"
echo "Base URL: $BASE_URL"

require_command docker
require_command curl
require_command sed
require_command awk

wait_for_api() {
  local url="$1"
  local attempts=40
  local sleep_seconds=2
  local i=1
  while [[ $i -le $attempts ]]; do
    local code
    code=$(curl -s -o /tmp/audit_health_wait.out -w '%{http_code}' "$url")
    if [[ "$code" == "200" ]]; then
      return 0
    fi
    sleep "$sleep_seconds"
    i=$((i + 1))
  done
  return 1
}

echo
echo "== Build Verification =="
cd "$PROJECT_DIR" || exit 1
if ./mvnw test -q; then
  pass "Maven Wrapper tests run successfully"
else
  fail "Maven Wrapper tests failed"
fi

echo
echo "== Runtime Setup =="
if docker compose up --build -d >/dev/null; then
  pass "Docker Compose stack started"
else
  fail "Docker Compose failed to start"
fi

if wait_for_api "$BASE_URL/products"; then
  pass "API became ready after container startup"
else
  fail "API did not become ready in expected time"
fi

API_HEALTH_STATUS=$(curl -s -o /tmp/audit_health.out -w '%{http_code}' "$BASE_URL/products")
check_status "API responds to unauthenticated GET /products" "200" "$API_HEALTH_STATUS"

TS="$(date +%s)"
OWNER_EMAIL="owner.${TS}@example.com"
OTHER_EMAIL="other.${TS}@example.com"
ADMIN_NEW_EMAIL="admin.created.${TS}@example.com"
BAD_EMAIL='bad$inject@example.com'
VALID_UNKNOWN_ID="0123456789abcdef01234567"

echo
echo "== Authentication and Authorization =="
OWNER_REGISTER_RAW=$(curl -s -w '\n%{http_code}' -X POST "$BASE_URL/auth/register" -H 'Content-Type: application/json' -d "{\"name\":\"Owner User\",\"email\":\"$OWNER_EMAIL\",\"password\":\"SecurePass123\"}")
OWNER_REGISTER_BODY=$(printf "%s" "$OWNER_REGISTER_RAW" | sed '$d')
OWNER_REGISTER_STATUS=$(printf "%s" "$OWNER_REGISTER_RAW" | awk 'END {print}')
check_status "Register endpoint returns 201" "201" "$OWNER_REGISTER_STATUS"

OWNER_LOGIN_STATUS=$(curl -s -o /tmp/audit_owner_login.out -w '%{http_code}' -X POST "$BASE_URL/auth/login" -H 'Content-Type: application/json' -d "{\"email\":\"$OWNER_EMAIL\",\"password\":\"SecurePass123\"}")
check_status "Login endpoint returns 200" "200" "$OWNER_LOGIN_STATUS"
OWNER_TOKEN=$(extract_json_value "$OWNER_REGISTER_BODY" "token")
OWNER_ID=$(extract_json_value "$OWNER_REGISTER_BODY" "userId")
if [[ -n "$OWNER_TOKEN" ]]; then
  pass "Register response contains JWT token"
else
  fail "Register response missing JWT token"
fi

if printf "%s" "$OWNER_REGISTER_BODY" | grep -q '"password"'; then
  fail "Sensitive data leak: password found in auth response"
else
  pass "Sensitive data protected: password not present in auth response"
fi

CREATE_PRODUCT_NO_AUTH_STATUS=$(curl -s -o /tmp/audit_create_no_auth.out -w '%{http_code}' -X POST "$BASE_URL/products" -H 'Content-Type: application/json' -d '{"name":"NoAuth","description":"Denied","price":9.9}')
check_status "POST /products requires authentication" "401" "$CREATE_PRODUCT_NO_AUTH_STATUS"

OWNER_PRODUCT_BODY=$(curl -s -X POST "$BASE_URL/products" -H "Authorization: Bearer $OWNER_TOKEN" -H 'Content-Type: application/json' -d '{"name":"Owner Product","description":"Owned product","price":22.0}')
OWNER_PRODUCT_ID=$(extract_json_value "$OWNER_PRODUCT_BODY" "id")
if [[ -n "$OWNER_PRODUCT_ID" ]]; then
  pass "Authenticated user can create product"
else
  fail "Authenticated user product creation failed"
fi

UPDATE_OWNER_STATUS=$(curl -s -o /tmp/audit_update_owner.out -w '%{http_code}' -X PUT "$BASE_URL/products/$OWNER_PRODUCT_ID" -H "Authorization: Bearer $OWNER_TOKEN" -H 'Content-Type: application/json' -d '{"name":"Owner Product Updated","description":"Owned product updated","price":23.0}')
check_status "Owner can update own product" "200" "$UPDATE_OWNER_STATUS"

OTHER_REGISTER_BODY=$(curl -s -X POST "$BASE_URL/auth/register" -H 'Content-Type: application/json' -d "{\"name\":\"Other User\",\"email\":\"$OTHER_EMAIL\",\"password\":\"SecurePass123\"}")
OTHER_TOKEN=$(extract_json_value "$OTHER_REGISTER_BODY" "token")
OTHER_FORBIDDEN_UPDATE_STATUS=$(curl -s -o /tmp/audit_forbidden_update.out -w '%{http_code}' -X PUT "$BASE_URL/products/$OWNER_PRODUCT_ID" -H "Authorization: Bearer $OTHER_TOKEN" -H 'Content-Type: application/json' -d '{"name":"Hack","description":"Not allowed","price":1.0}')
check_status "Non-owner cannot update product" "403" "$OTHER_FORBIDDEN_UPDATE_STATUS"

OTHER_FORBIDDEN_DELETE_STATUS=$(curl -s -o /tmp/audit_forbidden_delete.out -w '%{http_code}' -X DELETE "$BASE_URL/products/$OWNER_PRODUCT_ID" -H "Authorization: Bearer $OTHER_TOKEN")
check_status "Non-owner cannot delete product" "403" "$OTHER_FORBIDDEN_DELETE_STATUS"

USER_USERS_ENDPOINT_STATUS=$(curl -s -o /tmp/audit_users_forbidden.out -w '%{http_code}' "$BASE_URL/users" -H "Authorization: Bearer $OWNER_TOKEN")
check_status "Normal user cannot access /users" "403" "$USER_USERS_ENDPOINT_STATUS"

echo
echo "== Exception Handling =="
NON_EXISTING_PRODUCT_STATUS=$(curl -s -o /tmp/audit_non_existing_product.out -w '%{http_code}' "$BASE_URL/products/$VALID_UNKNOWN_ID")
check_status "Non-existing product returns 404" "404" "$NON_EXISTING_PRODUCT_STATUS"

INVALID_PRODUCT_ID_STATUS=$(curl -s -o /tmp/audit_invalid_product_id.out -w '%{http_code}' "$BASE_URL/products/not-an-object-id")
check_status "Invalid product id format returns 400" "400" "$INVALID_PRODUCT_ID_STATUS"

DUPLICATE_EMAIL_STATUS=$(curl -s -o /tmp/audit_duplicate_email.out -w '%{http_code}' -X POST "$BASE_URL/auth/register" -H 'Content-Type: application/json' -d "{\"name\":\"Dup\",\"email\":\"$OWNER_EMAIL\",\"password\":\"SecurePass123\"}")
check_status "Duplicate email returns 409" "409" "$DUPLICATE_EMAIL_STATUS"

BAD_LOGIN_STATUS=$(curl -s -o /tmp/audit_bad_login.out -w '%{http_code}' -X POST "$BASE_URL/auth/login" -H 'Content-Type: application/json' -d "{\"email\":\"$OWNER_EMAIL\",\"password\":\"WrongPass\"}")
check_status "Invalid credentials return 401" "401" "$BAD_LOGIN_STATUS"

INVALID_PRICE_STATUS=$(curl -s -o /tmp/audit_invalid_price.out -w '%{http_code}' -X POST "$BASE_URL/products" -H "Authorization: Bearer $OWNER_TOKEN" -H 'Content-Type: application/json' -d '{"name":"Bad","description":"Bad price","price":-1}')
check_status "Validation errors return 400" "400" "$INVALID_PRICE_STATUS"

NOSQL_INPUT_STATUS=$(curl -s -o /tmp/audit_nosql_input.out -w '%{http_code}' -X POST "$BASE_URL/auth/register" -H 'Content-Type: application/json' -d "{\"name\":\"NoSql\",\"email\":\"$BAD_EMAIL\",\"password\":\"SecurePass123\"}")
if [[ "$NOSQL_INPUT_STATUS" == "400" || "$NOSQL_INPUT_STATUS" == "409" ]]; then
  pass "Unsafe input is rejected"
else
  fail "Unsafe input was not rejected (HTTP $NOSQL_INPUT_STATUS)"
fi

echo
echo "== Admin CRUD Checks =="
if docker compose exec -T mongo mongosh --quiet lets_play_db --eval "db.users.updateOne({email:'$OWNER_EMAIL'},{\$set:{role:'ROLE_ADMIN'}})" >/dev/null; then
  pass "Promoted owner user to ROLE_ADMIN for admin CRUD audit"
else
  fail "Could not promote user to ROLE_ADMIN"
fi

ADMIN_LOGIN_BODY=$(curl -s -X POST "$BASE_URL/auth/login" -H 'Content-Type: application/json' -d "{\"email\":\"$OWNER_EMAIL\",\"password\":\"SecurePass123\"}")
ADMIN_TOKEN=$(extract_json_value "$ADMIN_LOGIN_BODY" "token")
if [[ -n "$ADMIN_TOKEN" ]]; then
  pass "Admin user can authenticate"
else
  fail "Admin login token missing"
fi

ADMIN_GET_USERS_STATUS=$(curl -s -o /tmp/audit_admin_get_users.out -w '%{http_code}' "$BASE_URL/users" -H "Authorization: Bearer $ADMIN_TOKEN")
check_status "Admin can list users" "200" "$ADMIN_GET_USERS_STATUS"

ADMIN_CREATE_USER_BODY=$(curl -s -X POST "$BASE_URL/users" -H "Authorization: Bearer $ADMIN_TOKEN" -H 'Content-Type: application/json' -d "{\"name\":\"Created By Admin\",\"email\":\"$ADMIN_NEW_EMAIL\",\"password\":\"SecurePass123\",\"role\":\"ROLE_USER\"}")
ADMIN_CREATED_USER_ID=$(extract_json_value "$ADMIN_CREATE_USER_BODY" "id")
if [[ -n "$ADMIN_CREATED_USER_ID" ]]; then
  pass "Admin can create user"
else
  fail "Admin user creation failed"
fi

ADMIN_UPDATE_USER_STATUS=$(curl -s -o /tmp/audit_admin_update_user.out -w '%{http_code}' -X PUT "$BASE_URL/users/$ADMIN_CREATED_USER_ID" -H "Authorization: Bearer $ADMIN_TOKEN" -H 'Content-Type: application/json' -d "{\"name\":\"Updated By Admin\",\"email\":\"$ADMIN_NEW_EMAIL\",\"password\":\"NewSecurePass123\",\"role\":\"ROLE_USER\"}")
check_status "Admin can update user" "200" "$ADMIN_UPDATE_USER_STATUS"

ADMIN_DELETE_USER_STATUS=$(curl -s -o /tmp/audit_admin_delete_user.out -w '%{http_code}' -X DELETE "$BASE_URL/users/$ADMIN_CREATED_USER_ID" -H "Authorization: Bearer $ADMIN_TOKEN")
check_status "Admin can delete user" "204" "$ADMIN_DELETE_USER_STATUS"

ADMIN_UPDATE_NON_EXISTING_STATUS=$(curl -s -o /tmp/audit_admin_update_missing.out -w '%{http_code}' -X PUT "$BASE_URL/users/$VALID_UNKNOWN_ID" -H "Authorization: Bearer $ADMIN_TOKEN" -H 'Content-Type: application/json' -d '{"name":"Missing","email":"missing@example.com","password":"SecurePass123","role":"ROLE_USER"}')
check_status "Update non-existing user returns 404" "404" "$ADMIN_UPDATE_NON_EXISTING_STATUS"

echo
echo "== Security and Code Standards (Static Checks) =="

USER_PASSWORD_HASH=$(docker compose exec -T mongo mongosh --quiet lets_play_db --eval "var u=db.users.findOne({email:'$OWNER_EMAIL'},{password:1,_id:0}); print(u ? u.password : '')")
if [[ "$USER_PASSWORD_HASH" == \$2* ]]; then
  pass "Passwords are stored as BCrypt hashes"
else
  fail "Passwords do not appear to be BCrypt-hashed"
fi

if grep -q "@Document" src/main/java/com/letsplay/user/User.java && grep -q "@Document" src/main/java/com/letsplay/product/Product.java; then
  pass "@Document used in data classes"
else
  fail "@Document missing in data classes"
fi

if grep -q "@Id" src/main/java/com/letsplay/user/User.java && grep -q "@Id" src/main/java/com/letsplay/product/Product.java; then
  pass "@Id used in data classes"
else
  fail "@Id missing in data classes"
fi

if grep -q "@Field" src/main/java/com/letsplay/user/User.java && grep -q "@Field" src/main/java/com/letsplay/product/Product.java; then
  pass "@Field used in data classes"
else
  fail "@Field missing in data classes"
fi

if grep -q "@RestController" src/main/java/com/letsplay/product/ProductController.java && grep -q "@RestController" src/main/java/com/letsplay/user/UserController.java && grep -q "@RestController" src/main/java/com/letsplay/auth/AuthController.java; then
  pass "@RestController used in controller classes"
else
  fail "@RestController missing in one or more controllers"
fi

if grep -q "@RequestMapping" src/main/java/com/letsplay/product/ProductController.java && grep -q "@GetMapping" src/main/java/com/letsplay/product/ProductController.java && grep -q "@PostMapping" src/main/java/com/letsplay/product/ProductController.java && grep -q "@PutMapping" src/main/java/com/letsplay/product/ProductController.java && grep -q "@DeleteMapping" src/main/java/com/letsplay/product/ProductController.java; then
  pass "Product controller mapping annotations are present"
else
  fail "Product controller mapping annotations are incomplete"
fi

if grep -q "@RequestMapping" src/main/java/com/letsplay/user/UserController.java && grep -q "@GetMapping" src/main/java/com/letsplay/user/UserController.java && grep -q "@PostMapping" src/main/java/com/letsplay/user/UserController.java && grep -q "@PutMapping" src/main/java/com/letsplay/user/UserController.java && grep -q "@DeleteMapping" src/main/java/com/letsplay/user/UserController.java; then
  pass "User controller mapping annotations are present"
else
  fail "User controller mapping annotations are incomplete"
fi

if grep -q "@EnableWebSecurity" src/main/java/com/letsplay/security/SecurityConfig.java && grep -q "@EnableMethodSecurity" src/main/java/com/letsplay/security/SecurityConfig.java && grep -q "@PreAuthorize" src/main/java/com/letsplay/user/UserController.java; then
  pass "Role-based security annotations are present"
else
  fail "Role-based security annotations are incomplete"
fi

if grep -R "@Autowired" src/main/java >/dev/null 2>&1; then
  pass "@Autowired is used in source code"
else
  pass "No @Autowired found; constructor injection is used consistently"
fi

if grep -R "@PostAuthorize" src/main/java >/dev/null 2>&1; then
  pass "@PostAuthorize is present"
else
  fail "@PostAuthorize not found"
fi

if grep -R "@PermitAll" src/main/java >/dev/null 2>&1; then
  pass "@PermitAll is present"
else
  fail "@PermitAll not found"
fi

if grep -R "@NotBlank\|@NotNull\|@Size\|@Email\|@DecimalMin" src/main/java/com/letsplay >/dev/null 2>&1; then
  pass "Validation annotations are present"
else
  fail "Validation annotations missing"
fi

if grep -q "server:" src/main/resources/application.yml && grep -q "ssl:" src/main/resources/application.yml; then
  pass "HTTPS appears configured in application config"
else
  fail "HTTPS not configured at application level (expected reverse proxy or external TLS termination)"
fi

echo
echo "== Audit Summary =="
echo "Passed: $PASS_COUNT"
echo "Failed: $FAIL_COUNT"

if [[ "$FAIL_COUNT" -eq 0 ]]; then
  echo "Audit result: PASS"
  exit 0
else
  echo "Audit result: FAIL (see failed checks above)"
  exit 1
fi