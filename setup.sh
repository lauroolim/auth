#!/bin/bash

set -e

echo "🚀 Setup do NestJS OAuth2/OIDC Server"
echo "======================================"
echo ""

# Cores para output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 1. Verificar Docker
echo "📦 Verificando Docker..."
if ! command -v docker &> /dev/null; then
    echo "❌ Docker não encontrado. Instale o Docker primeiro."
    exit 1
fi
echo -e "${GREEN}✓${NC} Docker encontrado"
echo ""

# 2. Instalar dependências
echo "📥 Instalando dependências..."
npm install
echo -e "${GREEN}✓${NC} Dependências instaladas"
echo ""

# 3. Criar arquivo .env
if [ ! -f .env ]; then
    echo "📝 Criando arquivo .env..."
    cp .env.example .env
    echo -e "${GREEN}✓${NC} Arquivo .env criado"
else
    echo -e "${YELLOW}⚠${NC}  Arquivo .env já existe, mantendo configuração atual"
fi
echo ""

# 4. Iniciar PostgreSQL
echo "🐘 Iniciando PostgreSQL..."
docker compose up -d postgres
echo -e "${GREEN}✓${NC} PostgreSQL iniciado"
echo ""

# 5. Aguardar PostgreSQL
echo "⏳ Aguardando PostgreSQL ficar pronto..."
sleep 5
echo -e "${GREEN}✓${NC} PostgreSQL pronto"
echo ""

echo "======================================"
echo -e "${GREEN}✅ Setup concluído com sucesso!${NC}"
echo ""
echo "Próximos passos:"
echo "  1. Inicie a aplicação: npm run start:dev"
echo "  2. Acesse: http://localhost:3000"
echo "  3. Swagger: http://localhost:3000/api"
echo "  4. Leia: docs/guia-oauth-oidc.md"
echo ""
echo "Para gerar novas chaves:"
echo "  - JWKS: npm run gen:jwks"
echo "  - Secure Key: npm run gen:secure-key"
echo ""
