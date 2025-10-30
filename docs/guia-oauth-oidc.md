# Guia didático: entendendo este servidor OAuth2 e OpenID Connect (OIDC)

Este projeto é um exemplo de servidor de autenticação/autorizações escrito com NestJS. Ele expõe:

- Uma API OAuth2 “clássica” em `POST /oauth/authorize` e `POST /oauth/token` (usando a biblioteca oauth2-server).
- Um Provedor OIDC completo montado em `/oidc` (usando a biblioteca oidc-provider), com telas de login e consentimento.

A ideia é te mostrar, de forma simples, o que é OAuth2 e OIDC, como esse projeto implementa cada parte e como você testa os fluxos na sua máquina.


## Conceitos, em poucas palavras

- Resource Owner (Usuário): a pessoa que possui os dados e que vai se autenticar.
- Client (Aplicação Cliente): o app que quer acessar os dados do usuário (ex.: um SPA, mobile, backend). Recebe permissões via tokens.
- Authorization Server (este projeto): valida o usuário e emite códigos e tokens para os clients.
- Resource Server (APIs de dados): confiam nos tokens emitidos pelo Authorization Server.
- Authorization Code Flow: fluxo padrão para apps com navegador. O client redireciona o usuário para o servidor de autorização, o usuário faz login/consente, o client recebe um código e troca por tokens.
- Access Token: token de acesso para chamar APIs em nome do usuário.
- Refresh Token: token para obter um novo access token sem pedir novo login (não detalhado aqui no fluxo OIDC deste repo).
- OpenID Connect (OIDC): camada de identidade sobre o OAuth2 que adiciona o ID Token (um JWT com a identidade do usuário) e endpoints padronizados como discovery e userinfo.
- ID Token: JWT assinado pelo provedor OIDC contendo quem é o usuário (ex.: sub, email, nome) para autenticação em clientes.


## Visão geral do projeto

- Framework: NestJS (TypeScript).
- Banco: MySQL (TypeORM com synchronize=true para criar as tabelas automaticamente em dev).
- Bibliotecas principais:
  - `oauth2-server`/`express-oauth-server`: base da API “/oauth”.
  - `oidc-provider`: provedor OIDC completo montado em “/oidc”.
  - `@nestjs/config`: carrega variáveis de ambiente como chaves secretas.
  - `ejs`: renderiza páginas de login/consentimento do OIDC.

Estrutura relevante:

- `src/oauth/*`: implementação minimalista do fluxo Authorization Code do OAuth2 (e suporte a Client Credentials pelo model).
  - Controller: `src/oauth/oauth.controller.ts`
  - Model/integração com BD: `src/oauth/oauth-model.service.ts`
  - Entidades: `src/oauth/**/**.entity.ts` (AccessToken, AuthorizationCode, Client, User)
- `src/oidc/*`: provedor OIDC completo com telas de interação.
  - Controller: `src/oidc/oidc.controller.ts` (monta o provider em `/oidc`)
  - Provider: `src/oidc/oidc-provider.service.ts`
  - Interações: `src/oidc/interactions/interactions.controller.ts` (login/consentimento)
  - Adapter TypeORM: `src/oidc/adapter/typeorm-adapter.service.ts` (persiste sessões/tokens/consents)
  - Views EJS: `src/views/*.ejs`


## Como executar localmente

Pré-requisitos:
- Node.js LTS e npm
- MySQL rodando localmente (conf padrão espera `root`/`su4tu8hieN233` e database `oauth` em `ormconfig.json`). Ajuste conforme seu ambiente.

Passo a passo:

1) Instale dependências

```bash
npm install
```

2) Configure variáveis de ambiente

Crie um arquivo `.env` na raiz do projeto com pelo menos:

```
JWT_SECRET=uma_chave_bem_secreta
SECURE_KEY=parte1:parte2
```

- Gere um par seguro para `SECURE_KEY` (duas partes separadas por `:`):

```bash
npm run gen:secure-key
```

Copie a saída para `SECURE_KEY` no `.env`.

3) (Opcional) Gere/atualize o JWKS usado pelo OIDC

```bash
npm run gen:jwks
```

Isso escreve chaves em `src/jwks.json` que o provedor OIDC usa para assinar tokens.

4) Ajuste o MySQL, se necessário

Confira `ormconfig.json`. Em dev, o TypeORM usa `synchronize: true` e cria as tabelas automaticamente. Se seu MySQL não usa a senha/porta padrão do arquivo, ajuste.

5) Inicie a aplicação

```bash
npm run start:dev
```

- Swagger estará em http://localhost:3000/api
- O provedor OIDC estará montado em http://localhost:3000/oidc
- As telas de login/consentimento são servidas automaticamente durante o fluxo.


## Fluxos suportados e como testar

Este projeto expõe dois “sabores” que você pode testar separadamente:

### 1) Provedor OIDC completo (recomendado para entender identidade)

Você vai usar o endpoint de autorização do OIDC e as telas prontas.

Passos:

1) Crie um usuário (será o Resource Owner)

```bash
curl --location --request POST 'http://localhost:3000/user/register' \
  --header 'Content-Type: application/json' \
  --data-raw '{
    "email": "alice@example.com",
    "password": "Sup3r_Segr3to!",
    "fullName": "Alice"
  }'
```

2) Cadastre um client no banco

Você pode inserir diretamente na tabela `client` ou expor via `POST /client`. Exemplo SQL (ajuste se necessário):

```sql
INSERT INTO `oauth`.`client` (`id`, `data`) VALUES (
  'foo',
  '{"client_id":"foo","client_secret":"foobar","redirect_uris":["https://jwt.io"],"response_types":["code"],"grant_types":["authorization_code"],"token_endpoint_auth_method":"client_secret_basic"}'
);
```

3) Inicie o fluxo Authorization Code + PKCE

Abra no navegador (substitua `nonce`, `code_challenge`/`method` se quiser):

```
http://localhost:3000/oidc/auth?client_id=foo&response_type=code&redirect_uri=https%3A%2F%2Fjwt.io&scope=openid&nonce=foobar&code_challenge=LOqTgN1kQhLnRWXY8LQbXN032SBJqCxgCYdTcIoUyto&code_challenge_method=S256
```

Você verá:
- Tela de login (use o email e senha criados no passo 1).
- Tela de consentimento (autorizar o client a acessar seus dados).

Ao autorizar, você será redirecionado para `https://jwt.io?code=...` com um `authorization_code` na URL.

4) Troque o código por tokens

Use o código obtido para trocar por `access_token` e `id_token`:

```bash
curl --location --request POST 'http://localhost:3000/oidc/token' \
  --header 'Authorization: Basic Zm9vOmZvb2Jhcg==' \
  --header 'Content-Type: application/x-www-form-urlencoded' \
  --data-urlencode 'code=<COLOQUE_O_CODE_AQUI>' \
  --data-urlencode 'grant_type=authorization_code' \
  --data-urlencode 'redirect_uri=https://jwt.io' \
  --data-urlencode 'code_verifier=_z9u~RxevCk0jbFOfky1xEJcT-60Wgsl2QrU8DvBaNp755VNt8P_vbMKSWn6GIUShBwS~LT5vULj7Qnmt0bk38T8aeOiG3MOLPY~0_5fxW6p3SLbyw0Px.z9JW_hqs6E'
```

Resposta esperada (exemplo):

```json
{
  "access_token": "...",
  "expires_in": 3600,
  "id_token": "eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCIsImtpZCI6Ii4uLiJ9.eyJzdWIiOiJhbGljZUBleGFtcGxlLmNvbSIsImVtYWlsIjoiYWxpY2VAZXhhbXBsZS5jb20iLCJmdWxsTmFtZSI6IkFsaWNlIiwiaWF0IjoxNjAwMDAwMDAwLCJleHAiOjE2MDAwMDM2MDB9.signature",
  "scope": "openid",
  "token_type": "Bearer"
}
```

- Visualize o `id_token` em https://jwt.io para ver as claims (sub, email, fullName). As chaves públicas do provedor estão em `/oidc/jwks`.
- O endpoint de discovery fica em `/oidc/.well-known/openid-configuration`.

Diagrama (alto nível):

```
Client (browser)         Provedor OIDC (/oidc)          Usuário
     |  GET /auth (login+consent)  ->   [telas EJS]   <- |
     |<------- 302 code=XYZ -----------------------------|
     |-- POST /token (code, verifier) ------------------>|
     |<------- access_token + id_token ------------------|
```


### 2) API OAuth2 “clássica” (/oauth)

Aqui o fluxo está simplificado para fins didáticos: você chama `POST /oauth/authorize` passando `userEmail` e `userPassword` no corpo (o controller autentica o usuário e emite o authorization code). Em seguida, troca o código em `POST /oauth/token` por um access token.

Passos:

1) Cadastre um usuário (mesmo endpoint do OIDC):

```bash
curl --location --request POST 'http://localhost:3000/user/register' \
  --header 'Content-Type: application/json' \
  --data-raw '{
    "email": "bob@example.com",
    "password": "Sup3r_Segr3to!",
    "fullName": "Bob"
  }'
```

2) Cadastre um client para a API OAuth2

Use `POST /client` para criar (exemplo mínimo):

```bash
curl --location --request POST 'http://localhost:3000/client' \
  --header 'Content-Type: application/json' \
  --data-raw '{
    "clientId": "meu-client",
    "clientSecret": "minha_senha_123",
    "redirectUris": ["https://example.com/callback"],
    "grants": ["authorization_code"]
  }'
```

3) Obtenha um authorization code

```bash
curl --location --request POST 'http://localhost:3000/oauth/authorize' \
  --header 'Content-Type: application/json' \
  --data-raw '{
    "client_id": "meu-client",
    "redirect_uri": "https://example.com/callback",
    "grant_type": "authorization_code",
    "response_type": "code",
    "userEmail": "bob@example.com",
    "userPassword": "Sup3r_Segr3to!"
  }' \
  -i
```

- Resposta: `302 Found` com header `Location: https://example.com/callback?code=...`.

4) Troque o code por access token

```bash
curl --location --request POST 'http://localhost:3000/oauth/token' \
  --header 'Authorization: Basic <base64(clientId:clientSecret)>' \
  --header 'Content-Type: application/x-www-form-urlencoded' \
  --data-urlencode 'grant_type=authorization_code' \
  --data-urlencode 'code=<code_recebido>' \
  --data-urlencode 'redirect_uri=https://example.com/callback'
```

- A resposta inclui um `accessToken` armazenado em `access_token` no banco e também assinado como JWT (gerado com `JWT_SECRET` em `OauthModelService.generateAccessToken`). Você usaria este token para chamar APIs protegidas.

Observações:
- O model implementa interfaces para Authorization Code e Client Credentials; você pode estender facilmente para suportar outros grants (ex.: refresh_token). O fluxo de senha do dono do recurso não está implementado por segurança.


## Onde cada peça mora no código

- Controller OAuth2: `src/oauth/oauth.controller.ts`
  - `POST /oauth/authorize`: autentica o usuário e emite authorization code com redirecionamento 302.
  - `POST /oauth/token`: troca o code por access token.
- Model OAuth2: `src/oauth/oauth-model.service.ts`
  - Fala com os serviços/entidades do TypeORM para salvar/ler AuthorizationCode e AccessToken.
  - Gera JWT de access token usando `JWT_SECRET` do `.env`.
- Entidades OAuth2: `src/oauth/**/ *.entity.ts`
  - `ClientOauth`, `User`, `AuthorizationCodeOauth`, `AccessTokenOauth`.
- Provedor OIDC: `src/oidc/oidc-provider.service.ts`
  - Configura chaves (`src/jwks.json`), cookies de sessão (`SECURE_KEY`), claims (openid, email, fullName) e interações.
- Montagem do OIDC: `src/oidc/oidc.controller.ts`
  - Encaminha tudo que chega em `/oidc/*` para o provider.
- Interações OIDC (telas): `src/oidc/interactions/interactions.controller.ts` + `src/views/*.ejs`
  - GET `/interaction/:uid`: renderiza login/consent.
  - POST `/interaction/:uid/login`: faz login via `AccountService` (que usa `UserService`).
  - POST `/interaction/:uid/confirm`: registra consentimento (grants) e prossegue.
- Persistência do OIDC: `src/oidc/adapter/typeorm-adapter.service.ts`
  - Salva sessões, tokens, grants etc. nas entidades `src/oidc/entities/*`.


## Segurança e boas práticas (resumo)

- Nunca exponha `client_secret` em front-ends públicos. Use PKCE no Authorization Code para SPAs/mobile (o OIDC deste projeto já suporta PKCE).
- Proteja bem `JWT_SECRET` e `SECURE_KEY` e rode com HTTPS em produção.
- Separe Authorization Server e Resource Server em aplicações diferentes em cenários reais.
- Evite o grant `password` (Resource Owner Password Credentials) em novos projetos.


## Dúvidas frequentes

- “Qual a diferença entre OAuth2 e OIDC?”
  - OAuth2 trata de autorizações (acesso a recursos). OIDC adiciona identidade (quem é o usuário) via `id_token`, discovery, `userinfo` etc.
- “Por que vejo páginas de login no OIDC e não no /oauth?”
  - O fluxo OIDC monta uma jornada completa de usuário (login/consent). O exemplo `/oauth` é propositalmente simplificado para fins didáticos, aceitando `userEmail`/`userPassword` no corpo do authorize.
- “Posso usar só o OIDC?”
  - Sim. O OIDC já cobre o caso de autenticação moderna e ainda te dá `access_token` para APIs.


## Próximos passos sugeridos

- Expor um endpoint protegido de exemplo (Resource Server) que aceite o `access_token` do OIDC.
- Adicionar refresh tokens (grant `refresh_token`) tanto no OIDC (já suportado pela lib) quanto no model do `/oauth`.
- Configurar HTTPS e variáveis seguras para ambientes de staging/produção.

---

Se algo do guia não bater com seu código/ambiente, confira as versões do Node, as variáveis `.env` e o banco MySQL. Em caso de dúvidas, abra uma issue descrevendo o passo que travou e o log de erro.