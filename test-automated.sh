#!/bin/bash

# Script de teste automatizado - Todos os endpoints OAuth2/OIDC
# Execução sem interação manual (exceto fluxo OIDC completo via navegador)

set -e

BASE_URL="http://localhost:3000"
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Contadores
TOTAL=0
PASSED=0
FAILED=0

# Função para verificar resultado
check_result() {
    TOTAL=$((TOTAL + 1))
    if echo "$2" | grep -q "$3"; then
        echo -e "${GREEN}✓${NC} $1"
        PASSED=$((PASSED + 1))
        return 0
    else
        echo -e "${RED}✗${NC} $1"
        echo "   Esperado: $3"
        echo "   Recebido: $2"
        FAILED=$((FAILED + 1))
        return 1
    fi
}

echo -e "${BLUE}╔════════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║   Teste Automatizado OAuth2/OIDC Server       ║${NC}"
echo -e "${BLUE}╔════════════════════════════════════════════════╗${NC}"
echo ""

# ============================================
# 1. TESTE DE USUÁRIOS
# ============================================
echo -e "${YELLOW}📝 1. Testes de Usuários${NC}"

# 1.1 Registrar usuário
TEST_EMAIL="auto-test-$(date +%s)@test.com"
TEST_PASSWORD="AutoTest@123!"
REGISTER_RESP=$(curl -s -X POST "${BASE_URL}/user/register" \
  -H 'Content-Type: application/json' \
  -d "{\"email\":\"${TEST_EMAIL}\",\"password\":\"${TEST_PASSWORD}\",\"fullName\":\"Auto Test User\"}")

check_result "1.1 Registrar usuário" "$REGISTER_RESP" "\"email\":\"${TEST_EMAIL}\""

USER_ID=$(echo "$REGISTER_RESP" | grep -o '"id":"[^"]*' | cut -d'"' -f4)

# 1.2 Login de usuário
LOGIN_RESP=$(curl -s -X POST "${BASE_URL}/user/login" \
  -H 'Content-Type: application/json' \
  -d "{\"email\":\"${TEST_EMAIL}\",\"password\":\"${TEST_PASSWORD}\"}")

check_result "1.2 Login de usuário" "$LOGIN_RESP" "\"email\":\"${TEST_EMAIL}\""

# 1.3 Login com senha incorreta (deve falhar)
LOGIN_FAIL=$(curl -s -X POST "${BASE_URL}/user/login" \
  -H 'Content-Type: application/json' \
  -d "{\"email\":\"${TEST_EMAIL}\",\"password\":\"SenhaErrada123!\"}" 2>&1)

check_result "1.3 Rejeitar senha incorreta" "$LOGIN_FAIL" "401"

echo ""

# ============================================
# 2. TESTE DE CLIENTS
# ============================================
echo -e "${YELLOW}📋 2. Testes de Clients${NC}"

# 2.1 Criar client OAuth2
CLIENT_UUID=$(uuidgen | tr '[:upper:]' '[:lower:]')
CLIENT_SECRET="test-secret-12345678"

CLIENT_RESP=$(curl -s -X POST "${BASE_URL}/client" \
  -H 'Content-Type: application/json' \
  -d "{\"clientId\":\"${CLIENT_UUID}\",\"clientSecret\":\"${CLIENT_SECRET}\",\"redirectUris\":[\"https://example.com/callback\"],\"grants\":[\"authorization_code\"]}")

check_result "2.1 Criar client OAuth2" "$CLIENT_RESP" "\"clientId\":\"${CLIENT_UUID}\""

# 2.2 Validação de client inválido (clientId não é UUID)
INVALID_CLIENT=$(curl -s -X POST "${BASE_URL}/client" \
  -H 'Content-Type: application/json' \
  -d '{"clientId":"not-a-uuid","clientSecret":"12345678","redirectUris":["https://example.com"],"grants":["authorization_code"]}')

check_result "2.2 Rejeitar clientId inválido" "$INVALID_CLIENT" "must be a UUID"

# 2.3 Validação de redirect_uri HTTP (deve exigir HTTPS)
HTTP_REDIRECT=$(curl -s -X POST "${BASE_URL}/client" \
  -H 'Content-Type: application/json' \
  -d "{\"clientId\":\"$(uuidgen | tr '[:upper:]' '[:lower:]')\",\"clientSecret\":\"12345678\",\"redirectUris\":[\"http://example.com\"],\"grants\":[\"authorization_code\"]}")

check_result "2.3 Rejeitar HTTP redirect_uri" "$HTTP_REDIRECT" "must be a URL address"

echo ""

# ============================================
# 3. TESTE OIDC DISCOVERY
# ============================================
echo -e "${YELLOW}🔍 3. Testes OIDC Discovery${NC}"

# 3.1 Discovery endpoint
DISCOVERY=$(curl -s "${BASE_URL}/oidc/.well-known/openid-configuration")

check_result "3.1 OIDC Discovery endpoint" "$DISCOVERY" "\"issuer\""
check_result "3.2 Authorization endpoint presente" "$DISCOVERY" "\"authorization_endpoint\""
check_result "3.3 Token endpoint presente" "$DISCOVERY" "\"token_endpoint\""
check_result "3.4 JWKS URI presente" "$DISCOVERY" "\"jwks_uri\""
check_result "3.5 Suporte a PKCE S256" "$DISCOVERY" "\"S256\""

echo ""

# ============================================
# 4. TESTE JWKS
# ============================================
echo -e "${YELLOW}🔑 4. Testes JWKS${NC}"

# 4.1 JWKS endpoint
JWKS=$(curl -s "${BASE_URL}/oidc/jwks")

check_result "4.1 JWKS endpoint" "$JWKS" "\"keys\""
check_result "4.2 Chaves com KID" "$JWKS" "\"kid\""
check_result "4.3 Algoritmo de assinatura" "$JWKS" "\"alg\""

KEY_COUNT=$(echo "$JWKS" | grep -o '"kty"' | wc -l)
if [ "$KEY_COUNT" -gt 0 ]; then
    echo -e "${GREEN}✓${NC} 4.4 Número de chaves: $KEY_COUNT"
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗${NC} 4.4 Nenhuma chave encontrada"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

echo ""

# ============================================
# 5. TESTE FLUXO OAUTH2
# ============================================
echo -e "${YELLOW}🔐 5. Testes Fluxo OAuth2 Authorization Code${NC}"

# 5.1 Authorization request
AUTH_RESP=$(curl -s -i -X POST "${BASE_URL}/oauth/authorize" \
  -H 'Content-Type: application/json' \
  -d "{\"client_id\":\"${CLIENT_UUID}\",\"redirect_uri\":\"https://example.com/callback\",\"grant_type\":\"authorization_code\",\"response_type\":\"code\",\"userEmail\":\"${TEST_EMAIL}\",\"userPassword\":\"${TEST_PASSWORD}\"}")

check_result "5.1 Authorization request" "$AUTH_RESP" "302 Found"
check_result "5.2 Location header presente" "$AUTH_RESP" "Location:"

# Extrair authorization code
AUTH_CODE=$(echo "$AUTH_RESP" | grep -i "Location:" | sed 's/.*code=\([^&[:space:]]*\).*/\1/' | tr -d '\r\n')

if [ -n "$AUTH_CODE" ] && [ "$AUTH_CODE" != "$AUTH_RESP" ]; then
    echo -e "${GREEN}✓${NC} 5.3 Authorization code gerado: ${AUTH_CODE:0:20}..."
    PASSED=$((PASSED + 1))
else
    echo -e "${RED}✗${NC} 5.3 Falha ao gerar authorization code"
    FAILED=$((FAILED + 1))
fi
TOTAL=$((TOTAL + 1))

# 5.4 Token exchange
if [ -n "$AUTH_CODE" ]; then
    TOKEN_RESP=$(curl -s -X POST "${BASE_URL}/oauth/token" \
      -H "Authorization: Basic $(echo -n "${CLIENT_UUID}:${CLIENT_SECRET}" | base64)" \
      -H 'Content-Type: application/x-www-form-urlencoded' \
      -d "grant_type=authorization_code&code=${AUTH_CODE}&redirect_uri=https://example.com/callback")
    
    check_result "5.4 Token exchange" "$TOKEN_RESP" "\"accessToken\""
    
    ACCESS_TOKEN=$(echo "$TOKEN_RESP" | grep -o '"accessToken":"[^"]*' | cut -d'"' -f4)
    
    if [ -n "$ACCESS_TOKEN" ]; then
        # Decodificar JWT
        JWT_HEADER=$(echo "$ACCESS_TOKEN" | cut -d'.' -f1 | base64 -d 2>/dev/null || echo "{}")
        JWT_PAYLOAD=$(echo "$ACCESS_TOKEN" | cut -d'.' -f2 | base64 -d 2>/dev/null || echo "{}")
        
        check_result "5.5 JWT Header válido" "$JWT_HEADER" "\"alg\""
        check_result "5.6 JWT Payload com email" "$JWT_PAYLOAD" "\"email\""
        check_result "5.7 JWT com exp (expiração)" "$JWT_PAYLOAD" "\"exp\""
    fi
    
    # 5.8 Tentar reutilizar código (deve falhar)
    REUSE_RESP=$(curl -s -X POST "${BASE_URL}/oauth/token" \
      -H "Authorization: Basic $(echo -n "${CLIENT_UUID}:${CLIENT_SECRET}" | base64)" \
      -H 'Content-Type: application/x-www-form-urlencoded' \
      -d "grant_type=authorization_code&code=${AUTH_CODE}&redirect_uri=https://example.com/callback")
    
    check_result "5.8 Rejeitar reutilização de código" "$REUSE_RESP" "error"
fi

echo ""

# ============================================
# 6. VALIDAÇÕES DE SEGURANÇA
# ============================================
echo -e "${YELLOW}🛡️  6. Testes de Segurança${NC}"

# 6.1 Senha fraca (sem caracteres especiais)
WEAK_PASS=$(curl -s -X POST "${BASE_URL}/user/register" \
  -H 'Content-Type: application/json' \
  -d "{\"email\":\"weak@test.com\",\"password\":\"WeakPass123\",\"fullName\":\"Weak\"}")

check_result "6.1 Rejeitar senha fraca" "$WEAK_PASS" "password"

# 6.2 Email inválido
INVALID_EMAIL=$(curl -s -X POST "${BASE_URL}/user/register" \
  -H 'Content-Type: application/json' \
  -d "{\"email\":\"not-an-email\",\"password\":\"Strong@123!\",\"fullName\":\"Test\"}")

check_result "6.2 Rejeitar email inválido" "$INVALID_EMAIL" "email"

# 6.3 Client secret curto
SHORT_SECRET=$(curl -s -X POST "${BASE_URL}/client" \
  -H 'Content-Type: application/json' \
  -d "{\"clientId\":\"$(uuidgen | tr '[:upper:]' '[:lower:]')\",\"clientSecret\":\"short\",\"redirectUris\":[\"https://example.com\"],\"grants\":[\"authorization_code\"]}")

check_result "6.3 Rejeitar secret curto" "$SHORT_SECRET" "at least 8"

echo ""

# ============================================
# RESUMO
# ============================================
echo -e "${BLUE}╔════════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║              RESUMO DOS TESTES                 ║${NC}"
echo -e "${BLUE}╚════════════════════════════════════════════════╝${NC}"
echo ""
echo -e "Total de testes: ${TOTAL}"
echo -e "${GREEN}Passou: ${PASSED}${NC}"
echo -e "${RED}Falhou: ${FAILED}${NC}"
echo ""

if [ "$FAILED" -eq 0 ]; then
    echo -e "${GREEN}✅ Todos os testes passaram!${NC}"
    exit 0
else
    echo -e "${RED}❌ Alguns testes falharam.${NC}"
    exit 1
fi
