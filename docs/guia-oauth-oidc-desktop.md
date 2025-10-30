# Guia prático: OAuth2 e OpenID Connect (OIDC) para aplicativos desktop instalados

Este guia explica, de forma didática e detalhada, como funciona a autenticação moderna com OAuth2 e OIDC e como você pode implementar um fluxo seguro em aplicações desktop instaladas nas máquinas dos seus clientes (Windows, macOS, Linux) usando este servidor como provedor.


## Para quem é este guia

- Quem está construindo aplicativos desktop e precisa “login com conta do sistema” (autenticação) e/ou acesso a APIs (autorização).
- Quem quer entender as melhores práticas atuais (RFC 8252) para apps nativos: Authorization Code + PKCE usando o navegador do sistema.


## Como funciona (resumo)

Papéis:
- Authorization Server (este projeto): autentica o usuário e emite tokens.
- Client (seu app desktop): inicia o fluxo, recebe um código e troca por tokens.
- Resource Owner (usuário): faz login e concede consentimento.
- Resource Server (suas APIs): valida o access token para liberar dados.

Fluxo Authorization Code + PKCE em alto nível:
```
Seu App           Navegador do Sistema          Provedor OIDC (/oidc)
   |   abrir /auth?client_id&redirect_uri&code_challenge&state&nonce
   |--------------------------------------------------------------->
   |                                 [login + consentimento]
   |<---------------- 302 redirect para redirect_uri?code=XYZ -----|
   |  inicia servidor local (loopback) para receber o code
   |-- POST /oidc/token (code + code_verifier) -------------------->
   |<--------------------- access_token + id_token (+ refresh) -----|
```

Termos importantes:
- PKCE: evita roubo do authorization code; obrigatório para apps nativos.
- ID Token: JWT com a identidade do usuário (quem é o usuário). Vem do OIDC.
- Access Token: token para chamar suas APIs em nome do usuário.
- Refresh Token: opcional, permite novo access token sem novo login.


## Regras para apps nativos (RFC 8252)

- Use Authorization Code Flow com PKCE (S256), sempre.
- Use o navegador do sistema (não WebView embutida). Melhor UX e segurança.
- Não use client_secret (apps nativos são “public clients”). Configure o client com `token_endpoint_auth_method: "none"`.
- Redirect URIs suportadas:
  - Loopback no localhost (recomendado): `http://127.0.0.1:43123/callback`
  - Esquema customizado (fallback): `meuapp://callback`
  - HTTPS “claimed” (avançado): exige associação de domínio ao app.


## Preparando este servidor para o desktop

Este projeto monta o provedor OIDC em `/oidc` (usando `oidc-provider`). Os clientes OIDC são armazenados na tabela `client` (entidade `src/oidc/entities/Client.entity.ts`) com metadados JSON na coluna `data`.

1) Registre um client “nativo” (sem secret), com PKCE e redirect loopback (porta fixa 43123 como exemplo):

```sql
INSERT INTO `oauth`.`client` (`id`, `data`) VALUES (
  'desktop-app',
  '{
    "client_id": "desktop-app",
    "application_type": "native",
    "grant_types": ["authorization_code"],
    "response_types": ["code"],
    "token_endpoint_auth_method": "none",
    "redirect_uris": [
      "http://127.0.0.1:43123/callback"
    ],
    "scope": "openid email"
  }'
);
```

2) Alternativa com esquema customizado:

```sql
INSERT INTO `oauth`.`client` (`id`, `data`) VALUES (
  'desktop-app',
  '{
    "client_id": "desktop-app",
    "application_type": "native",
    "grant_types": ["authorization_code"],
    "response_types": ["code"],
    "token_endpoint_auth_method": "none",
    "redirect_uris": [
      "meuapp://callback"
    ],
    "scope": "openid email"
  }'
);
```

Observações:
- Use um `client_id` específico por aplicativo (ou por distribuição) conforme necessidade.
- Para refresh tokens, inclua `offline_access` no escopo e ajuste a política do provedor conforme sua necessidade.


## Implementando o client desktop (passo a passo)

A implementação varia por linguagem/plataforma, mas os passos são idênticos:

1) Gerar PKCE (code_verifier e code_challenge S256)

Exemplo em Node.js:
```js
const crypto = require('crypto');

function base64url(input) {
  return input.toString('base64').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function createPkce() {
  const verifier = base64url(crypto.randomBytes(32));
  const challenge = base64url(crypto.createHash('sha256').update(verifier).digest());
  return { verifier, challenge, method: 'S256' };
}

const pkce = createPkce();
```

Python (3.8+):
```python
import os, base64, hashlib

def b64url(b: bytes) -> str:
    return base64.urlsafe_b64encode(b).decode().rstrip('=')

verifier = b64url(os.urandom(32))
challenge = b64url(hashlib.sha256(verifier.encode()).digest())
```

C# (.NET):
```csharp
using System;
using System.Security.Cryptography;

string Base64Url(byte[] bytes) => Convert.ToBase64String(bytes).TrimEnd('=').Replace('+','-').Replace('/','_');
var rng = RandomNumberGenerator.Create();
var buffer = new byte[32];
rng.GetBytes(buffer);
var verifier = Base64Url(buffer);
using var sha = SHA256.Create();
var challenge = Base64Url(sha.ComputeHash(System.Text.Encoding.ASCII.GetBytes(verifier)));
```

2) Abrir o navegador do sistema na URL de autorização

Monte a URL:
```
GET http://localhost:3000/oidc/auth
  ?client_id=desktop-app
  &response_type=code
  &redirect_uri=http%3A%2F%2F127.0.0.1%3A43123%2Fcallback
  &scope=openid%20email
  &state=<random>
  &nonce=<random>
  &code_challenge=<challenge>
  &code_challenge_method=S256
```

- Abra esta URL usando a API de “open URL” do sistema (ex.: `xdg-open` no Linux, `start` no Windows, `open` no macOS) ou via chamadas de alto nível na sua linguagem.
- O usuário fará login e dará consentimento nas telas do provedor.

3) Receber o `code` (loopback)

Inicie um servidor HTTP local (porta 43123) antes de abrir a URL. Exemplo em Node.js:
```js
const http = require('http');

const server = http.createServer((req, res) => {
  const url = new URL(req.url, 'http://127.0.0.1:43123');
  if (url.pathname === '/callback') {
    const code = url.searchParams.get('code');
    const state = url.searchParams.get('state');
    // Verifique se o state é o mesmo que você enviou
    res.end('Login concluído. Você pode fechar esta janela.');
    server.close();
    // Prossiga para a troca de token com "code" em mãos
  } else {
    res.statusCode = 404; res.end();
  }
});
server.listen(43123, '127.0.0.1');
```

4) Trocar o code por tokens

Como `token_endpoint_auth_method` é `none`, não envie Authorization Basic. Use PKCE `code_verifier`.

```bash
curl -X POST 'http://localhost:3000/oidc/token' \
  -H 'Content-Type: application/x-www-form-urlencoded' \
  --data-urlencode 'grant_type=authorization_code' \
  --data-urlencode 'code=XYZ' \
  --data-urlencode 'redirect_uri=http://127.0.0.1:43123/callback' \
  --data-urlencode 'client_id=desktop-app' \
  --data-urlencode 'code_verifier=<seu_verifier>'
```

Resposta esperada:
```json
{
  "access_token": "...",
  "expires_in": 3600,
  "id_token": "...",
  "token_type": "Bearer"
}
```

5) Validar o ID Token e armazenar tokens com segurança

- Descoberta OIDC: `http://localhost:3000/oidc/.well-known/openid-configuration`
- JWKS (chaves públicas): `http://localhost:3000/oidc/jwks`
- Valide assinatura e claims (aud, iss, exp, iat, nonce) com uma lib JWT/JOSE da sua linguagem.
- Armazene tokens no cofre do SO:
  - Windows: DPAPI/Credential Manager
  - macOS: Keychain
  - Linux: Secret Service (libsecret/gnome-keyring) ou equivalente

6) Chamar suas APIs com o access token

- Envie `Authorization: Bearer <access_token>` nas requisições.
- No servidor de API (Resource Server), valide o access token (assinatura/exp/issuer/audience) usando a JWKS do provedor.

7) (Opcional) Refresh Tokens

- Solicite o escopo `offline_access` para receber refresh tokens (se habilitado). Troque via `grant_type=refresh_token`.
- Rode rotação de refresh tokens e proteja-os como segredo do usuário no cofre do SO.


## Segurança: checklist essencial

- PKCE (S256) obrigatório; nunca reutilize o mesmo `code_verifier`.
- Use `state` (anti-CSRF) e `nonce` (anti-replay do ID Token) e valide na volta.
- Prefira loopback com porta fixa pré-registrada (ex.: 43123) para facilitar validação de redirect_uri.
- Não use `client_secret` em desktop; configure `token_endpoint_auth_method: none`.
- Habilite HTTPS em produção no provedor (frontend pode permanecer em loopback http). Proteja `JWT_SECRET` e `SECURE_KEY` no servidor.
- Trate clock skew (sincronize relógio da máquina) para evitar erros de expiração/iat.


## Solução de problemas comuns

- invalid_redirect_uri: a `redirect_uri` usada não está registrada no client. Cadastre exatamente a mesma string.
- invalid_grant: o `code` expirou, já foi usado ou o `code_verifier` não bate com o `code_challenge`.
- unauthorized_client: o `client_id` não permite `authorization_code` ou `token_endpoint_auth_method` não corresponde ao seu uso.
- login/consent em loop: apague cookies/sessões do provedor ou confira se o navegador do sistema não está bloqueando cookies.


## Como testar rapidamente com este projeto

1) Suba o servidor:
```bash
npm install
npm run start:dev
```

2) Crie um usuário:
```bash
curl -X POST 'http://localhost:3000/user/register' \
  -H 'Content-Type: application/json' \
  -d '{"email":"alice@example.com","password":"Sup3r_Segr3to!","fullName":"Alice"}'
```

3) Registre o client nativo (SQL acima) e rode o fluxo conforme os passos do client.


## Perguntas frequentes

- Posso reutilizar o mesmo client para todas as instalações? Sim, desde que todas usem a(s) mesma(s) redirect_uri(s) registradas. Para portabilidade, prefira porta fixa e/ou esquema customizado.
- Preciso de WebView? Não. Use o navegador do sistema (melhor segurança, SSO, acesso a cookies do usuário se apropriado).
- Onde encontro as endpoints OIDC? Em `/.well-known/openid-configuration` do provedor (`/oidc`).
- E se eu quiser só “login” sem acessar APIs? Use apenas o `id_token` do OIDC (com `nonce` validado). Ainda assim, siga o fluxo Authorization Code + PKCE.

---

Com isso, você tem um caminho completo para autenticar usuários de aplicativos desktop com OAuth2/OIDC, seguindo as melhores práticas. Adapte os exemplos ao seu stack (Electron, .NET, Java, Python) e mantenha o foco nos pilares: PKCE, navegador do sistema, redirect_uri registrada e armazenamento seguro das credenciais do usuário.