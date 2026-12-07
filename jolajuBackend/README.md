# Jolaju API

API central do sistema de distribuição de água Jolaju. Spring Boot 4.2 / Java 21, PostgreSQL como fonte de verdade, Redis para cache/coordenação e empacotamento Docker.

## Estado atual

Fundação pronta:

- Autenticação JWT com *access token* e *refresh token* revogável.
- Perfis `ADMIN`, `MANAGER`, `FINANCE`, `WAREHOUSE` e `COURIER`.
- Administrador inicial criado no arranque (configurável).
- Clientes / porta-a-porta: criação, consulta, lista com pesquisa, verificação de telefone duplicado e transição de estados.
- Registo de eventos operacionais imutáveis (`operational_events`) para cada alteração relevante.
- Sequências legíveis (`CLI-000001`) geradas com bloqueio de linha.
- Migrações Flyway `V1` (fundação) e `V2` (clientes + eventos).
- Documentação OpenAPI em `/swagger-ui.html` e `/v3/api-docs`.
- Docker Compose com API, PostgreSQL, Redis e proxy reverso Nginx.

Próximos módulos: encomendas/entregas, histórico de garrafões, financeiro/contas a pagar e WhatsApp.

## Requisitos

- Java 21 (`JAVA_HOME=/opt/homebrew/opt/openjdk@21` neste Mac).
- Docker Desktop + Docker Compose.
- Maven Wrapper incluído (`./mvnw`).

## Desenvolvimento local

Sem Docker, é necessário um PostgreSQL e Redis locais:

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@21
./mvnw test
./mvnw spring-boot:run
```

As migrações Flyway correm automaticamente. A API fica em `http://localhost:8080`.

## Arranque com Docker

1. Copiar a configuração e alterar todos os segredos:

```bash
cp .env.example .env
```

2. Subir tudo:

```bash
docker compose up -d --build
```

3. Verificar:

```bash
curl http://localhost:8080/actuator/health
curl http://localhost:8080/healthz
```

O proxy publicado em `JOLAJU_HTTP_PORT` (8080 por defeito) encaminha para a API. PostgreSQL e Redis não são expostos ao exterior.

4. Primeiro login:

```bash
curl -X POST http://localhost:8080/api/v1/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"admin","password":"<JOLAJU_ADMIN_PASSWORD>"}'
```

5. Documentação interativa: `http://localhost:8080/swagger-ui.html`.

### Comandos úteis

```bash
docker compose ps
docker compose logs -f api
docker compose down            # mantém volumes
docker compose down -v         # apaga base de dados e Redis
```

## Variáveis principais

| Variável | Descrição |
|---|---|
| `JOLAJU_HTTP_PORT` | Porta pública do proxy |
| `JOLAJU_DB_NAME` / `JOLAJU_DB_USERNAME` / `JOLAJU_DB_PASSWORD` | Credenciais PostgreSQL |
| `JOLAJU_REDIS_PASSWORD` | Password do Redis |
| `JOLAJU_JWT_SECRET` | Segredo HMAC, mínimo 32 caracteres (obrigatório) |
| `JOLAJU_ADMIN_USERNAME` / `JOLAJU_ADMIN_PASSWORD` | Administrador criado no primeiro arranque |
| `JOLAJU_CORS_ORIGINS` | Origens permitidas, separadas por vírgulas |
| `JOLAJU_DB_POOL_SIZE` | Tamanho máximo do pool Hikari |

Todas as variáveis são lidas em `src/main/resources/application.yml`; os valores de produção vivem apenas no `.env` (ignorado pelo Git).

## Endpoints implementados

| Método | Caminho | Acesso |
|---|---|---|
| `POST` | `/api/v1/auth/login` | Público |
| `POST` | `/api/v1/auth/refresh` | Público |
| `POST` | `/api/v1/auth/logout` | Público (revoga o *refresh token*) |
| `GET` | `/api/v1/me` | Autenticado |
| `POST` | `/api/v1/clients` | Admin, Gestor, Entregador |
| `GET` | `/api/v1/clients` | Autenticado |
| `GET` | `/api/v1/clients/{id}` | Autenticado |
| `GET` | `/api/v1/clients/check-phone?phone=` | Autenticado |
| `PATCH` | `/api/v1/clients/{id}/status` | Admin, Gestor; Entregador com transições limitadas |
| `GET` | `/actuator/health` | Público |

Regras já aplicadas: telefone normalizado para `+244XXXXXXXXX`, duplicados devolvem `409`, consentimento operacional obrigatório, só Admin/Gestor ativam clientes, inativação exige motivo e o histórico é registado em eventos.

## Estrutura

```text
src/main/java/com/jolaju/backend/
├── auth/          login, refresh, logout
├── client/        porta-a-porta, estados e duplicados
├── common/        erros, paginação, normalização de telefone
├── config/        segurança, OpenAPI, propriedades, bootstrap
├── event/         registo operacional imutável
├── security/      JWT, filtro e respostas 401/403
├── sequence/      códigos legíveis
└── user/          utilizadores, perfis e refresh tokens
src/main/resources/db/migration/
├── V1__foundation.sql
└── V2__clients_and_events.sql
```

## Testes

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@21
./mvnw test
```

Cobrem o arranque do contexto, autenticação, rejeição de pedidos sem token, credenciais inválidas, criação de cliente, normalização de telefone, duplicados e mudança de estado.
