# NestJS OAuth2 e OIDC Server - Setup Rápido

Servidor de autenticação OAuth2 e OpenID Connect (OIDC) construído com NestJS e TypeORM, usando PostgreSQL.

## 🚀 Setup Rápido

### 1. Pré-requisitos

- Node.js (v18+ recomendado, v23 funciona com warning)
- Docker e Docker Compose
- npm ou yarn

### 2. Instalação

```bash
# Clone o repositório (se ainda não clonou)
git clone <repo-url>
cd nestjs-oauth2-example

# Instale as dependências
npm install

# Copie o arquivo de ambiente
cp .env.example .env
```

### 3. Inicie o banco de dados PostgreSQL

```bash
# Inicia o container PostgreSQL
docker compose up -d

# Verifique se está rodando
docker compose ps
```

O PostgreSQL estará disponível em:
- Host: `localhost`
- Porta: `5432`
- Database: `oauth`
- Usuário: `oauth_user`
- Senha: `oauth_password`

### 4. (Opcional) Gere novas chaves de segurança

```bash
# Gera chaves JWKS para assinatura de tokens OIDC
npm run gen:jwks

# Gera secure key para cookies de sessão OIDC
npm run gen:secure-key
```

Atualize o arquivo `.env` com a `SECURE_KEY` gerada se desejar.

### 5. Inicie a aplicação

```bash
# Modo desenvolvimento (com hot-reload)
npm run start:dev

# Ou em produção
npm run build
npm run start:prod
```

A aplicação estará disponível em:
- API: http://localhost:3000
- Swagger: http://localhost:3000/api
- OIDC Discovery: http://localhost:3000/oidc/.well-known/openid-configuration

## 📚 Documentação

Consulte os guias detalhados na pasta `docs/`:

- **[docs/guia-oauth-oidc.md](docs/guia-oauth-oidc.md)** - Guia didático sobre OAuth2 e OIDC neste projeto
- **[docs/guia-oauth-oidc-desktop.md](docs/guia-oauth-oidc-desktop.md)** - Implementando autenticação em apps desktop

## 🧪 Testando os fluxos

### Fluxo OIDC (Recomendado)

#### 1. Cadastre um usuário

```bash
curl -X POST 'http://localhost:3000/user/register' \
  -H 'Content-Type: application/json' \
  -d '{
    "email": "alice@example.com",
    "password": "Sup3r_Segr3to!",
    "fullName": "Alice"
  }'
```

#### 2. Cadastre um client OIDC no banco

Conecte no PostgreSQL e execute:

```bash
docker compose exec postgres psql -U oauth_user -d oauth
```

Dentro do psql:

```sql
INSERT INTO client (id, data) VALUES (
  'foo',
  '{"client_id":"foo","client_secret":"foobar","redirect_uris":["https://jwt.io"],"response_types":["code"],"grant_types":["authorization_code"],"token_endpoint_auth_method":"client_secret_basic"}'
);
```

#### 3. Inicie o fluxo de autorização

Abra no navegador:

```
http://localhost:3000/oidc/auth?client_id=foo&response_type=code&redirect_uri=https%3A%2F%2Fjwt.io&scope=openid&nonce=foobar&code_challenge=LOqTgN1kQhLnRWXY8LQbXN032SBJqCxgCYdTcIoUyto&code_challenge_method=S256
```

- Faça login com `alice@example.com` / `Sup3r_Segr3to!`
- Autorize o aplicativo
- Você será redirecionado para `https://jwt.io?code=...`

#### 4. Troque o código por tokens

```bash
curl -X POST 'http://localhost:3000/oidc/token' \
  -H 'Authorization: Basic Zm9vOmZvb2Jhcg==' \
  -H 'Content-Type: application/x-www-form-urlencoded' \
  --data-urlencode 'code=<COLOQUE_O_CODIGO_AQUI>' \
  --data-urlencode 'grant_type=authorization_code' \
  --data-urlencode 'redirect_uri=https://jwt.io' \
  --data-urlencode 'code_verifier=_z9u~RxevCk0jbFOfky1xEJcT-60Wgsl2QrU8DvBaNp755VNt8P_vbMKSWn6GIUShBwS~LT5vULj7Qnmt0bk38T8aeOiG3MOLPY~0_5fxW6p3SLbyw0Px.z9JW_hqs6E'
```

Resposta esperada:

```json
{
  "access_token": "...",
  "expires_in": 3600,
  "id_token": "eyJhbGci...",
  "scope": "openid",
  "token_type": "Bearer"
}
```

Cole o `id_token` em https://jwt.io para visualizar as claims do usuário.

## 🛠️ Comandos úteis

```bash
# Desenvolvimento
npm run start:dev      # Inicia com hot-reload
npm run build          # Build de produção
npm run start:prod     # Executa build de produção

# Testes
npm run test           # Testes unitários
npm run test:e2e       # Testes end-to-end
npm run test:cov       # Cobertura de testes

# Banco de dados
docker compose up -d           # Inicia PostgreSQL
docker compose down            # Para PostgreSQL
docker compose down -v         # Para e remove volumes (apaga dados)
docker compose logs postgres   # Visualiza logs do PostgreSQL

# Utilitários
npm run gen:jwks        # Gera chaves JWKS
npm run gen:secure-key  # Gera chave de sessão
npm run lint            # Lint do código
npm run format          # Formata código
```

## 📁 Estrutura do Projeto

```
src/
├── oauth/                    # API OAuth2 "clássica"
│   ├── oauth.controller.ts   # Endpoints /oauth/authorize e /oauth/token
│   ├── oauth-model.service.ts # Lógica OAuth2 (authorization code, tokens)
│   ├── client/               # Gerenciamento de clients OAuth
│   ├── user/                 # Gerenciamento de usuários
│   ├── access-token/         # Tokens de acesso
│   └── authorization-code/   # Códigos de autorização
├── oidc/                     # Provedor OIDC completo
│   ├── oidc.controller.ts    # Monta provider em /oidc
│   ├── oidc-provider.service.ts # Configuração do oidc-provider
│   ├── interactions/         # Controllers de login/consentimento
│   ├── account/              # Serviço de contas OIDC
│   ├── adapter/              # Adapter TypeORM para persistência
│   └── entities/             # Entidades OIDC (Session, AccessToken, etc)
├── views/                    # Templates EJS (login/consent)
└── main.ts                   # Bootstrap da aplicação
```

## 🔧 Configuração

Variáveis de ambiente (`.env`):

```bash
# Chave para assinar JWT tokens OAuth
JWT_SECRET="super duper secret"

# Chave dupla para cookies de sessão OIDC (gere com npm run gen:secure-key)
SECURE_KEY=hash1:hash2

# Configuração do banco de dados PostgreSQL
DB_HOST=localhost
DB_PORT=5432
DB_USER=oauth_user
DB_PASSWORD=oauth_password
DB_NAME=oauth
```

## 🐛 Troubleshooting

### Erro de conexão ao banco

```bash
# Verifique se o PostgreSQL está rodando
docker compose ps

# Veja os logs
docker compose logs postgres

# Reinicie o container
docker compose restart postgres
```

### Porta 3000 ou 5432 já em uso

Altere no `docker-compose.yml` (para PostgreSQL) ou no `src/main.ts` (para a aplicação).

### Erro "datetime not supported by postgres"

Já corrigido! As entidades agora usam `timestamp` ao invés de `datetime`.

### Warning "Unsupported runtime"

O `oidc-provider` recomenda Node.js v18 LTS, mas funciona em versões mais recentes (como v23) com este warning. É seguro ignorar em desenvolvimento.

## 📝 License

MIT

---

Para dúvidas ou problemas, consulte a documentação completa em `docs/` ou abra uma issue.
