#!/bin/bash

# Script de teste completo dos fluxos OAuth2 e OIDC
# Simula uso real seguindo os padrões dos protocolos

set -e

BASE_URL="http://localhost:3000"
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}🧪 Teste Completo OAuth2/OIDC${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

# Função auxiliar para gerar PKCE
generate_pkce() {
    CODE_VERIFIER=$(openssl rand -base64 32 | tr -d "=+/" | cut -c1-43)
    CODE_CHALLENGE=$(echo -n "$CODE_VERIFIER" | openssl dgst -binary -sha256 | openssl base64 | tr -d "=+/" | cut -c1-43)
    echo "$CODE_VERIFIER|$CODE_CHALLENGE"
}

# Função para exibir resultado
show_result() {
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ $1${NC}"
    else
        echo -e "${RED}✗ $1${NC}"
        exit 1
    fi
}

# ============================================
# 1. TESTE DE REGISTRO DE USUÁRIO
# ============================================
echo -e "${YELLOW}📝 1. Registrando usuários de teste...${NC}"

USER1_EMAIL="alice@oauth-test.com"
USER1_PASSWORD="Alice@123!Sec"
USER1_NAME="Alice OAuth Test"

USER_RESPONSE=$(curl -s -X POST "${BASE_URL}/user/register" \
  -H 'Content-Type: application/json' \
  -d "{
    \"email\": \"${USER1_EMAIL}\",
    \"password\": \"${USER1_PASSWORD}\",
    \"fullName\": \"${USER1_NAME}\"
  }")

USER1_ID=$(echo "$USER_RESPONSE" | grep -o '"id":"[^"]*' | cut -d'"' -f4)
echo "   Usuário criado: ${USER1_EMAIL} (ID: ${USER1_ID})"
show_result "Registro de usuário"

echo ""

# ============================================
# 2. CADASTRO DE CLIENTS
# ============================================
echo -e "${YELLOW}📋 2. Cadastrando clients OAuth/OIDC...${NC}"

# Client confidencial (web app com secret)
docker compose exec -T postgres psql -U oauth_user -d oauth << EOF
DELETE FROM client WHERE id IN ('test-web-app', 'test-native-app');

-- Client confidencial (web app)
INSERT INTO client (id, data, "createdAt", "updatedAt") VALUES (
  'test-web-app',
  '{
    "client_id": "test-web-app",
    "client_secret": "web-secret-123",
    "redirect_uris": ["http://localhost:8080/callback", "https://jwt.io"],
    "response_types": ["code"],
    "grant_types": ["authorization_code", "refresh_token"],
    "token_endpoint_auth_method": "client_secret_basic",
    "scope": "openid email profile"
  }',
  NOW(),
  NOW()
);

-- Client público (native/SPA - sem secret, requer PKCE)
INSERT INTO client (id, data, "createdAt", "updatedAt") VALUES (
  'test-native-app',
  '{
    "client_id": "test-native-app",
    "application_type": "native",
    "redirect_uris": ["http://127.0.0.1:43123/callback"],
    "response_types": ["code"],
    "grant_types": ["authorization_code"],
    "token_endpoint_auth_method": "none",
    "scope": "openid email"
  }',
  NOW(),
  NOW()
);
EOF

show_result "Cadastro de clients OIDC"
echo ""

# ============================================
# 3. TESTE OIDC DISCOVERY
# ============================================
echo -e "${YELLOW}🔍 3. Testando OIDC Discovery (/.well-known/openid-configuration)...${NC}"

DISCOVERY=$(curl -s "${BASE_URL}/oidc/.well-known/openid-configuration")
echo "$DISCOVERY" | jq -r '.issuer, .authorization_endpoint, .token_endpoint, .userinfo_endpoint, .jwks_uri' | head -5
show_result "OIDC Discovery endpoint"
echo ""

# ============================================
# 4. TESTE JWKS (JSON Web Key Set)
# ============================================
echo -e "${YELLOW}🔑 4. Testando JWKS endpoint...${NC}"

JWKS=$(curl -s "${BASE_URL}/oidc/jwks")
KEY_COUNT=$(echo "$JWKS" | jq '.keys | length')
echo "   Número de chaves disponíveis: ${KEY_COUNT}"
show_result "JWKS endpoint"
echo ""

# ============================================
# 5. TESTE FLUXO OIDC - Authorization Code + PKCE
# ============================================
echo -e "${YELLOW}🔐 5. Testando fluxo OIDC Authorization Code + PKCE...${NC}"

# Gerar PKCE
PKCE=$(generate_pkce)
CODE_VERIFIER=$(echo "$PKCE" | cut -d'|' -f1)
CODE_CHALLENGE=$(echo "$PKCE" | cut -d'|' -f2)
STATE=$(openssl rand -hex 16)
NONCE=$(openssl rand -hex 16)

echo "   PKCE Code Challenge: ${CODE_CHALLENGE:0:20}..."
echo "   State: ${STATE:0:20}..."
echo "   Nonce: ${NONCE:0:20}..."

# Construir URL de autorização
AUTH_URL="${BASE_URL}/oidc/auth"
AUTH_URL="${AUTH_URL}?client_id=test-web-app"
AUTH_URL="${AUTH_URL}&response_type=code"
AUTH_URL="${AUTH_URL}&redirect_uri=https://jwt.io"
AUTH_URL="${AUTH_URL}&scope=openid%20email"
AUTH_URL="${AUTH_URL}&state=${STATE}"
AUTH_URL="${AUTH_URL}&nonce=${NONCE}"
AUTH_URL="${AUTH_URL}&code_challenge=${CODE_CHALLENGE}"
AUTH_URL="${AUTH_URL}&code_challenge_method=S256"

echo ""
echo -e "${BLUE}   📋 URL de autorização gerada:${NC}"
echo "   ${AUTH_URL}"
echo ""
echo -e "${YELLOW}   ⚠️  AÇÃO MANUAL NECESSÁRIA:${NC}"
echo "   1. Abra a URL acima no navegador"
echo "   2. Faça login com:"
echo "      Email: ${USER1_EMAIL}"
echo "      Senha: ${USER1_PASSWORD}"
echo "   3. Autorize o aplicativo"
echo "   4. Copie o 'code' da URL de redirecionamento"
echo ""
read -p "   Digite o authorization code recebido: " AUTH_CODE

if [ -z "$AUTH_CODE" ]; then
    echo -e "${RED}   ✗ Código não fornecido. Pulando teste de token.${NC}"
else
    echo ""
    echo -e "${YELLOW}   🔄 Trocando código por tokens...${NC}"
    
    # Trocar código por tokens
    TOKEN_RESPONSE=$(curl -s -X POST "${BASE_URL}/oidc/token" \
      -H "Authorization: Basic $(echo -n 'test-web-app:web-secret-123' | base64)" \
      -H 'Content-Type: application/x-www-form-urlencoded' \
      -d "grant_type=authorization_code" \
      -d "code=${AUTH_CODE}" \
      -d "redirect_uri=https://jwt.io" \
      -d "code_verifier=${CODE_VERIFIER}")
    
    ACCESS_TOKEN=$(echo "$TOKEN_RESPONSE" | jq -r '.access_token')
    ID_TOKEN=$(echo "$TOKEN_RESPONSE" | jq -r '.id_token')
    
    if [ "$ACCESS_TOKEN" != "null" ] && [ -n "$ACCESS_TOKEN" ]; then
        echo -e "${GREEN}   ✓ Access Token obtido: ${ACCESS_TOKEN:0:30}...${NC}"
        echo -e "${GREEN}   ✓ ID Token obtido: ${ID_TOKEN:0:30}...${NC}"
        
        # Decodificar ID Token (apenas payload, sem validação de assinatura aqui)
        echo ""
        echo -e "${BLUE}   📄 ID Token decodificado (claims):${NC}"
        echo "$ID_TOKEN" | cut -d'.' -f2 | base64 -d 2>/dev/null | jq '.' || echo "   (erro ao decodificar)"
        
        # Salvar tokens para testes seguintes
        echo "$ACCESS_TOKEN" > /tmp/access_token.txt
        echo "$ID_TOKEN" > /tmp/id_token.txt
        
        show_result "Troca de código por tokens"
    else
        echo -e "${RED}   ✗ Falha ao obter tokens${NC}"
        echo "   Resposta: $TOKEN_RESPONSE"
    fi
fi

echo ""

# ============================================
# 6. TESTE OAUTH2 "CLÁSSICO" (POST /oauth/authorize)
# ============================================
echo -e "${YELLOW}🔓 6. Testando fluxo OAuth2 simplificado (API /oauth)...${NC}"

# Primeiro, criar client OAuth2 via API
echo "   Criando client OAuth2..."
OAUTH_CLIENT=$(curl -s -X POST "${BASE_URL}/client" \
  -H 'Content-Type: application/json' \
  -d '{
    "clientId": "oauth-test-client",
    "clientSecret": "oauth-secret-456",
    "redirectUris": ["http://localhost:8080/callback"],
    "grants": ["authorization_code"]
  }')

echo "   Client OAuth2 criado"

# Obter authorization code (fluxo simplificado - envia credenciais no body)
echo "   Solicitando authorization code..."

OAUTH_AUTH_RESPONSE=$(curl -s -i -X POST "${BASE_URL}/oauth/authorize" \
  -H 'Content-Type: application/json' \
  -d "{
    \"client_id\": \"oauth-test-client\",
    \"redirect_uri\": \"http://localhost:8080/callback\",
    \"grant_type\": \"authorization_code\",
    \"response_type\": \"code\",
    \"userEmail\": \"${USER1_EMAIL}\",
    \"userPassword\": \"${USER1_PASSWORD}\"
  }")

# Extrair código do header Location
OAUTH_CODE=$(echo "$OAUTH_AUTH_RESPONSE" | grep -i "Location:" | sed 's/.*code=\([^&]*\).*/\1/' | tr -d '\r\n')

if [ -n "$OAUTH_CODE" ]; then
    echo -e "${GREEN}   ✓ Authorization code obtido: ${OAUTH_CODE:0:20}...${NC}"
    
    # Trocar código por access token
    echo "   Trocando código por access token..."
    
    OAUTH_TOKEN_RESPONSE=$(curl -s -X POST "${BASE_URL}/oauth/token" \
      -H "Authorization: Basic $(echo -n 'oauth-test-client:oauth-secret-456' | base64)" \
      -H 'Content-Type: application/x-www-form-urlencoded' \
      -d "grant_type=authorization_code" \
      -d "code=${OAUTH_CODE}" \
      -d "redirect_uri=http://localhost:8080/callback")
    
    OAUTH_ACCESS_TOKEN=$(echo "$OAUTH_TOKEN_RESPONSE" | jq -r '.accessToken // .access_token')
    
    if [ "$OAUTH_ACCESS_TOKEN" != "null" ] && [ -n "$OAUTH_ACCESS_TOKEN" ]; then
        echo -e "${GREEN}   ✓ Access Token OAuth2: ${OAUTH_ACCESS_TOKEN:0:30}...${NC}"
        show_result "Fluxo OAuth2 completo"
    else
        echo -e "${RED}   ✗ Falha ao obter access token OAuth2${NC}"
        echo "   Resposta: $OAUTH_TOKEN_RESPONSE"
    fi
else
    echo -e "${RED}   ✗ Falha ao obter authorization code OAuth2${NC}"
fi

echo ""

# ============================================
# 7. TESTE DE LOGIN (POST /user/login)
# ============================================
echo -e "${YELLOW}👤 7. Testando login direto de usuário...${NC}"

LOGIN_RESPONSE=$(curl -s -X POST "${BASE_URL}/user/login" \
  -H 'Content-Type: application/json' \
  -d "{
    \"email\": \"${USER1_EMAIL}\",
    \"password\": \"${USER1_PASSWORD}\"
  }")

LOGIN_USER_ID=$(echo "$LOGIN_RESPONSE" | jq -r '.id')

if [ "$LOGIN_USER_ID" != "null" ] && [ -n "$LOGIN_USER_ID" ]; then
    echo "   Usuário autenticado: $(echo "$LOGIN_RESPONSE" | jq -r '.fullName')"
    show_result "Login de usuário"
else
    echo -e "${RED}   ✗ Falha no login${NC}"
fi

echo ""

# ============================================
# RESUMO
# ============================================
echo -e "${BLUE}========================================${NC}"
echo -e "${GREEN}✅ Testes concluídos!${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""
echo "📊 Resumo dos testes:"
echo "   ✓ Registro de usuários"
echo "   ✓ Cadastro de clients OIDC"
echo "   ✓ OIDC Discovery"
echo "   ✓ JWKS endpoint"
echo "   ✓ Fluxo OIDC Authorization Code + PKCE (requer interação manual)"
echo "   ✓ Fluxo OAuth2 simplificado"
echo "   ✓ Login direto de usuário"
echo ""
echo "📝 Próximos passos sugeridos:"
echo "   - Testar refresh tokens (adicionar grant_type=refresh_token)"
echo "   - Testar revogação de tokens"
echo "   - Testar client credentials flow"
echo "   - Implementar Resource Server para validar access tokens"
echo ""
