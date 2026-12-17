# 01 — Contratos API REST

**Base:** `/api/v1`  
**Formato:** JSON UTF-8  
**Data/hora:** ISO-8601 UTC (`2026-12-07T10:30:00Z`)  
**Dinheiro:** decimal string/number com 2 casas (`"1500.00"`), moeda AOA.

## 1. Convenções

### 1.1 Autenticação e cabeçalhos

| Cabeçalho | Quando | Descrição |
|---|---|---|
| `Authorization: Bearer <accessToken>` | Endpoints protegidos | JWT emitido por `/auth/login` ou `/auth/refresh` |
| `X-Device-Id` | Escritas operacionais e `/sync/*` | Identificador físico/lógico do dispositivo registado |
| `Idempotency-Key` | Escritas repetíveis não-sync | UUID por tentativa de operação; mesmo pedido = mesmo resultado |
| `X-Correlation-Id` | Opcional | Correlação ponta-a-ponta; se ausente a API gera |

### 1.2 Paginação

Pedido (query): `page=0&size=20&sort=createdAt,desc`.

Resposta (formato existente):

```json
{
  "content": [],
  "page": 0,
  "size": 20,
  "totalElements": 0,
  "totalPages": 0
}
```

### 1.3 Erros

Formato existente `ApiError`:

```json
{
  "timestamp": "2026-12-07T10:30:00Z",
  "status": 409,
  "code": "DUPLICATE_PHONE",
  "message": "Já existe um cliente com este telefone.",
  "path": "/api/v1/clients"
}
```

Códigos base: `VALIDATION_ERROR`, `INVALID_BODY`, `INVALID_PHONE`, `INVALID_CREDENTIALS`, `INVALID_REFRESH_TOKEN`, `USER_DISABLED`, `ACCESS_DENIED`, `NOT_FOUND`, `CONFLICT`, `INTERNAL_ERROR`. Códigos específicos são indicados por endpoint.

### 1.4 Enums comuns

- Perfis: `ADMIN`, `MANAGER`, `FINANCE`, `WAREHOUSE`, `COURIER`.
- Estados cliente: `PROSPECTO`, `INTERESSADO`, `ATIVO`, `INATIVO`.
- Origem cliente: `PORTA_A_PORTA`, `WHATSAPP`, `GESTAO`, `IMPORTACAO`, `API`.
- Estado encomenda: `PENDENTE`, `AGENDADA`, `EM_ENTREGA`, `CONCLUIDA`, `PARCIAL`, `CANCELADA`, `REMARCADA`.
- Estado entrega: `PENDENTE`, `EM_ROTA`, `CONCLUIDA`, `PARCIAL`, `FALHADA`, `CANCELADA`, `REMARCADA`. A atribuição a um entregador não muda o estado.
- Estado físico garrafão: `CHEIO`, `VAZIO`, `DANIFICADO`, `EXTRAVIADO`.
- Detentor garrafão: `ARMAZEM`, `ENTREGADOR`, `CLIENTE`, `NENHUM`.
- Movimento financeiro: `ENTRADA`, `SAIDA`.
- Método pagamento: `DINHEIRO`, `MULTICAIXA`, `TRANSFERENCIA`, `OUTRO`.
- Conta a pagar: `PONTUAL`, `FIXA`, `VARIAVEL`.
- Ocorrência conta: `PENDENTE`, `A_VENCER`, `VENCIDA`, `PAGA`, `CANCELADA`.

## 2. Auth e sessão

### POST `/auth/login` (público, já existe)
- Body: `{ "username": "admin", "password": "...", "deviceId": "uuid-opcional" }`
- 200: `{ "accessToken": "...", "refreshToken": "...", "tokenType": "Bearer", "expiresInSeconds": 900, "user": { "id": "uuid", "username": "admin", "fullName": "...", "status": "ACTIVE", "roles": ["ADMIN"] } }`
- Erros: `401 INVALID_CREDENTIALS`, `401 USER_DISABLED`.

### POST `/auth/refresh` (público, já existe)
- Body: `{ "refreshToken": "...", "deviceId": "..." }`
- 200: mesmo formato de `TokenResponse`; refresh antigo é revogado.
- Erros: `401 INVALID_REFRESH_TOKEN`.

### POST `/auth/logout` (público, já existe)
- Body: `{ "refreshToken": "..." }`
- 204 sem corpo.

### GET `/me` (autenticado, já existe)
- 200: `UserSummary` com `id`, `username`, `fullName`, `status`, `roles`.
- Evolução V1: incluir `permissions`, `deviceBound`, `lastLoginAt`.

## 3. Utilizadores e perfis

### POST `/users` (ADMIN)
- Body: `{ "username": "joao", "fullName": "João Silva", "email": "joao@jolaju.ao", "password": "...", "roles": ["COURIER"], "status": "ACTIVE" }`
- 201: `UserResponse` `{ id, username, fullName, email, status, roles, createdAt, updatedAt, version }`
- Erros: `409 USERNAME_EXISTS`, `409 EMAIL_EXISTS`, `400 INVALID_ROLE`.

### GET `/users` (ADMIN, MANAGER)
- Query: `q`, `role`, `status`, `page/size/sort`.
- 200: `PageResponse<UserResponse>`.

### GET `/users/{id}` (ADMIN, MANAGER; utilizador próprio)
- 200: `UserResponse`.

### PATCH `/users/{id}` (ADMIN)
- Body: `{ "fullName": "...", "email": "...", "roles": ["MANAGER"], "status": "ACTIVE", "version": 0 }`
- 200: `UserResponse`.
- Erros: `409 VERSION_CONFLICT`, `404 USER_NOT_FOUND`.

### POST `/users/{id}/reset-password` (ADMIN)
- Body: `{ "newPassword": "...", "revokeSessions": true }`
- 204. Revoga refresh tokens quando `revokeSessions=true`.

### POST `/users/{id}/devices` (ADMIN, MANAGER; COURIER para o próprio dispositivo no fluxo assistido)
- Body: `{ "deviceId": "android-abc", "label": "Telemóvel João", "platform": "ANDROID", "appType": "COURIER" }`
- 201: `{ "id": "uuid", "deviceId": "android-abc", "label": "...", "active": true, "boundAt": "..." }`
- Erros: `409 DEVICE_ALREADY_BOUND`.

### DELETE `/users/{id}/devices/{deviceId}` (ADMIN, MANAGER)
- 204. Desvincula dispositivo.

### GET `/roles` (ADMIN, MANAGER)
- 200: `[{ "code": "ADMIN", "name": "Administrador" }]`.

## 4. Clientes

### POST `/clients` (ADMIN, MANAGER, COURIER) — já existe
- Headers: `X-Device-Id`, `Idempotency-Key` recomendado.
- Body: `{ "name": "Maria", "phone": "+244923456789", "block": "B", "residenceType": "APARTAMENTO", "building": "3", "apartment": "12", "locationReference": "Portão azul", "notes": "", "status": "PROSPECTO", "source": "PORTA_A_PORTA", "campaignId": "uuid", "consentOperational": true, "consentMarketing": false, "consentVersion": "v1" }`
- 201: `ClientResponse` (campos atuais + `version`).
- Erros: `409 DUPLICATE_PHONE`, `400 CONSENT_REQUIRED`, `400 INVALID_PHONE`, `403 ACTIVATION_FORBIDDEN`.

### GET `/clients` (autenticado) — já existe
- Query: `q`, `status`, `source`, `zoneId`, `campaignId`, `createdFrom`, `createdTo`, `page/size/sort`.
- 200: `PageResponse<ClientResponse>`.

### GET `/clients/{id}` (autenticado) — já existe
- 200: `ClientResponse`.

### GET `/clients/check-phone?phone=` (autenticado) — já existe
- 200: `{ "phone": "+244...", "exists": true, "clientId": "uuid", "clientCode": "CLI-000001", "clientName": "Maria", "clientStatus": "ATIVO" }`

### PATCH `/clients/{id}` (ADMIN, MANAGER)
- Body: `{ "name": "...", "block": "...", "residenceType": "...", "building": "...", "apartment": "...", "locationReference": "...", "notes": "...", "version": 0 }`
- 200: `ClientResponse`. Erro `409 VERSION_CONFLICT`.

### PATCH `/clients/{id}/status` (ADMIN, MANAGER; COURIER transições limitadas) — já existe
- Body: `{ "status": "INTERESSADO", "reason": "Manifestou interesse" }`
- 200: `ClientResponse`.
- Erros: `400 INVALID_STATUS_TRANSITION`, `400 SAME_STATUS`, `403 STATUS_FORBIDDEN`, `400 REASON_REQUIRED`.

### POST `/clients/{id}/contacts` (ADMIN, MANAGER)
- Body: `{ "name": "Membro agregado", "phone": "+244...", "relationship": "FAMILIAR", "isPrimary": false }`
- 201: contacto. Suporta agregado familiar (D/E4).

### POST `/clients/{id}/merge` (ADMIN)
- Body: `{ "duplicateClientIds": ["uuid"], "reason": "Telefone duplicado", "version": 0 }`
- 200: `ClientResponse` do cliente principal. Gera evento `CLIENT_MERGED`.

## 5. Produtos e catálogo

### POST `/products` (ADMIN, MANAGER)
- Body: `{ "code": "AGUA-20L", "name": "Água 20L", "bottleType": "20L", "capacityLiters": 20.0, "price": 1500.00, "active": true }`
- 201: `{ "id": "uuid", "code": "...", "name": "...", "bottleType": "20L", "capacityLiters": 20.0, "activePrice": { "amount": 1500.00, "currency": "AOA", "validFrom": "..." }, "active": true, "version": 0 }`

### GET `/products` (autenticado)
- Query: `active`, `q`, `page/size/sort`.
- 200: `PageResponse<ProductResponse>`.

### PATCH `/products/{id}` (ADMIN, MANAGER)
- Body: `{ "name": "...", "active": true, "version": 0 }`
- 200: `ProductResponse`.

### POST `/products/{id}/prices` (ADMIN, MANAGER)
- Body: `{ "amount": 1600.00, "currency": "AOA", "validFrom": "2026-12-10T00:00:00Z" }`
- 201: preço. Preço anterior recebe `validTo`.

## 6. Encomendas

### POST `/orders` (ADMIN, MANAGER)
- Headers: `Idempotency-Key`.
- Body:
```json
{
  "clientId": "uuid",
  "source": "GESTAO",
  "scheduledFor": "2026-12-08T09:00:00Z",
  "zoneId": "uuid",
  "addressOverride": null,
  "items": [{ "productId": "uuid", "quantity": 2, "unitPrice": 1500.00 }],
  "notes": "Entregar de manhã",
  "originOrderId": null,
  "externalReference": null
}
```
- 201: `OrderResponse`.
- Erros: `404 CLIENT_NOT_FOUND`, `400 CLIENT_NOT_ACTIVE`, `400 INVALID_ORDER_ITEMS`.

`OrderResponse`:
```json
{
  "id": "uuid",
  "code": "ORD-000001",
  "clientId": "uuid",
  "status": "PENDENTE",
  "source": "GESTAO",
  "scheduledFor": "...",
  "items": [{ "productId": "uuid", "productName": "Água 20L", "quantity": 2, "unitPrice": 1500.00, "total": 3000.00 }],
  "totalAmount": 3000.00,
  "originOrderId": null,
  "createdBy": "uuid",
  "createdAt": "...",
  "updatedAt": "...",
  "version": 0
}
```

### GET `/orders` (ADMIN, MANAGER, FINANCE, WAREHOUSE)
- Query: `clientId`, `status`, `courierId`, `from`, `to`, `q` (código/cliente), `page/size/sort`.
- 200: `PageResponse<OrderResponse>`.

### GET `/orders/{id}` (ADMIN, MANAGER, FINANCE, WAREHOUSE)
- 200: `OrderResponse` com resumo de entrega ligada.

### PATCH `/orders/{id}` (ADMIN, MANAGER)
- Body: `{ "scheduledFor": "...", "notes": "...", "version": 0 }`
- 200: `OrderResponse`. Só enquanto `PENDENTE`/`AGENDADA`.

### POST `/orders/{id}/cancel` (ADMIN, MANAGER)
- Body: `{ "reason": "Cliente desistiu", "version": 0 }`
- 200: `OrderResponse` com estado `CANCELADA`.
- Erro: `400 ORDER_NOT_CANCELLABLE`.

## 7. Entregas e ocorrências

### POST `/deliveries` (ADMIN, MANAGER)
- Headers: `Idempotency-Key`.
- Body: `{ "orderId": "uuid", "courierId": "uuid", "scheduledFor": "2026-12-08T09:00:00Z" }`
- 201: `DeliveryResponse`.
- Erros: `409 ORDER_ALREADY_HAS_DELIVERY`, `404 ORDER_NOT_FOUND`.

### GET `/deliveries` (ADMIN, MANAGER, FINANCE, WAREHOUSE; COURIER vê as próprias)
- Query: `status`, `courierId`, `clientId`, `orderId`, `dateFrom`, `dateTo`, `page/size/sort`.
- 200: `PageResponse<DeliveryResponse>`.

### GET `/deliveries/{id}` (autenticado com escopo)
- 200: `DeliveryResponse` com itens, garrafões previstos/entregues/recolhidos, ocorrências e pagamentos ligados.

### POST `/deliveries/{id}/assign` (ADMIN, MANAGER)
- Body: `{ "courierId": "uuid", "version": 0 }`
- 200: `DeliveryResponse`.
- Atribuição automática: um job diário (`jolaju.assignment.cron`, por omissão
  `0 0 7 * * *`, `jolaju.assignment.zone` por omissão `Africa/Luanda`) atribui as
  entregas `PENDENTE`/`REMARCADA` sem entregador e já devidas ao primeiro
  entregador ativo. Nunca sobrescreve uma atribuição manual. O destinatário pode
  ser fixado com `jolaju.assignment.default-courier-username`. Tanto a atribuição
  manual como a automática gravam `DELIVERY_ASSIGNED` e publicam uma alteração
  `DELIVERY`/`UPDATED` no change feed — é isso que faz a atribuição chegar às
  apps sem intervenção.

### POST `/deliveries/{id}/start` (COURIER dono, ADMIN, MANAGER)
- Body: `{ "occurredAt": "...", "version": 0 }`
- 200: estado `EM_CURSO`.

### POST `/deliveries/{id}/complete` (COURIER dono, ADMIN, MANAGER)
- Headers: `Idempotency-Key`, `X-Device-Id`.
- Body:
```json
{
  "occurredAt": "2026-12-08T10:15:00Z",
  "deliveredItems": [{ "orderItemId": "uuid", "quantityDelivered": 2 }],
  "deliveredBottles": [{ "bottleId": "uuid", "bottleCode": "BOT-000001" }],
  "emptyBottlesCollected": [{ "bottleId": "uuid", "bottleCode": "BOT-000009" }],
  "payment": { "amount": 3000.00, "method": "DINHEIRO", "reference": null },
  "notes": "Entregue ao porteiro",
  "version": 1
}
```
- 200: `DeliveryResponse` (`CONCLUIDA` ou `PARCIAL`).
- Regras: gera evento de entrega; movimentos de garrafão; movimento financeiro `ENTRADA` quando há pagamento; se parcial, cria nova encomenda ligada (`originOrderId`) com remanescente e marca original como `PARCIAL`.
- Erros: `400 INVALID_BOTTLE_STATE`, `400 DELIVERY_NOT_IN_PROGRESS`, `409 VERSION_CONFLICT`.

### POST `/deliveries/{id}/fail` (COURIER dono, ADMIN, MANAGER)
- Body: `{ "occurredAt": "...", "failureReason": "CLIENTE_AUSENTE", "notes": "...", "version": 1 }`
- 200: estado `FALHADA`.

### POST `/deliveries/{id}/reschedule` (ADMIN, MANAGER, COURIER dono)
- Body: `{ "scheduledFor": "2026-12-09T09:00:00Z", "reason": "Cliente pediu", "version": 1 }`
- 200: estado `REMARCADA` e nova data.

### POST `/deliveries/{id}/cancel` (ADMIN, MANAGER)
- Body: `{ "reason": "Cancelada pelo gestor", "version": 1 }`
- 200: estado `CANCELADA`.

### POST `/deliveries/{id}/occurrences` (COURIER dono, ADMIN, MANAGER)
- Body: `{ "type": "CLIENTE_AUSENTE", "description": "Telefone desligado", "occurredAt": "...", "severity": "BAIXA" }`
- 201: ocorrência.

## 8. Garrafões, movimentos e stock

### POST `/bottles` (ADMIN, MANAGER, WAREHOUSE)
- Body: `{ "bottleCode": "BOT-000123", "bottleType": "20L", "status": "VAZIO", "holderType": "ARMAZEM", "holderId": null, "notes": "Entrada inicial" }`
- 201: `BottleResponse`.
- Erro: `409 BOTTLE_CODE_EXISTS`.

### GET `/bottles` (ADMIN, MANAGER, WAREHOUSE, FINANCE leitura)
- Query: `q` (código), `bottleType`, `status`, `holderType`, `holderId`, `page/size/sort`.
- 200: `PageResponse<BottleResponse>`.

### GET `/bottles/{id}` (ADMIN, MANAGER, WAREHOUSE)
- 200: `BottleResponse` com estado atual.

### GET `/bottles/{id}/movements` (ADMIN, MANAGER, WAREHOUSE)
- Query: `from`, `to`, `page/size/sort`.
- 200: `PageResponse<BottleMovementResponse>`.

### POST `/bottles/movements` (ADMIN, MANAGER, WAREHOUSE)
- Headers: `Idempotency-Key`.
- Body:
```json
{
  "bottleId": "uuid",
  "toState": "CHEIO",
  "toHolderType": "ARMAZEM",
  "toHolderId": null,
  "reason": "Reenchimento",
  "occurredAt": "...",
  "notes": ""
}
```
- 201: `BottleMovementResponse`. Valida transição contra estado atual.
- Erros: `400 INVALID_BOTTLE_TRANSITION`, `409 BOTTLE_STATE_CONFLICT`.

### POST `/bottles/adjustments` (ADMIN, MANAGER)
- Body: `{ "bottleId": "uuid", "toState": "EXTRAVIADO", "toHolderType": "NENHUM", "reason": "Perda confirmada em inventário", "approvedBy": "uuid", "occurredAt": "..." }`
- 201: movimento de ajuste. Exige motivo.

### GET `/stock/summary` (ADMIN, MANAGER, WAREHOUSE, FINANCE)
- Query: `bottleType`, `holderType`.
- 200:
```json
{
  "generatedAt": "...",
  "items": [
    { "bottleType": "20L", "state": "CHEIO", "holderType": "ARMAZEM", "quantity": 120 },
    { "bottleType": "20L", "state": "VAZIO", "holderType": "CLIENTE", "quantity": 35 }
  ]
}
```

### GET `/stock/reconciliation` (ADMIN, MANAGER)
- Query: `date`.
- 200: `{ "balanced": true, "differences": [], "generatedAt": "..." }`. Diferenças geram alerta.

## 9. Financeiro

### Categorias
- `POST /finance/categories` (ADMIN, MANAGER): `{ "name": "Combustível", "type": "SAIDA", "active": true }` → 201.
- `GET /finance/categories` (ADMIN, MANAGER, FINANCE): query `type`, `active` → 200 lista.
- `PATCH /finance/categories/{id}` (ADMIN, MANAGER): `{ "name": "...", "active": false, "version": 0 }` → 200.

### Movimentos
- `POST /finance/movements` (ADMIN, MANAGER, FINANCE; COURIER apenas `ENTRADA` de pagamento de entrega)
  - Headers: `Idempotency-Key`.
  - Body:
```json
{
  "movementType": "ENTRADA",
  "amount": 3000.00,
  "occurredAt": "2026-12-08T10:15:00Z",
  "categoryId": "uuid",
  "description": "Pagamento entrega DEL-000001",
  "paymentMethod": "DINHEIRO",
  "reference": null,
  "clientId": "uuid",
  "orderId": "uuid",
  "deliveryId": "uuid",
  "payableOccurrenceId": null,
  "notes": null
}
```
  - 201: `FinancialMovementResponse` com `id`, `code`, campos, `createdBy`, `createdAt`.
  - Erros: `400 CATEGORY_TYPE_MISMATCH`, `400 AMOUNT_MUST_BE_POSITIVE`, `400 PAYABLE_PAYMENT_REQUIRED` (quando saída ligada a conta sem ocorrência).

- `GET /finance/movements` (ADMIN, MANAGER, FINANCE)
  - Query: `type`, `categoryId`, `clientId`, `deliveryId`, `payableId`, `from`, `to`, `q`, `page/size/sort`.
  - 200: `PageResponse<FinancialMovementResponse>`.

- `GET /finance/movements/{id}` (ADMIN, MANAGER, FINANCE) → 200.

- `POST /finance/movements/{id}/reverse` (ADMIN, MANAGER)
  - Body: `{ "reason": "Registo duplicado", "occurredAt": "..." }`
  - 201: movimento de estorno ligado (`reversesMovementId`). Se ligado a ocorrência de conta a pagar, reabre a ocorrência.

### Contas a pagar
- `POST /finance/payables` (ADMIN, MANAGER)
  - Body:
```json
{
  "name": "Renda do armazém",
  "payee": "Senhorio",
  "categoryId": "uuid",
  "payableType": "FIXA",
  "amount": 250000.00,
  "estimatedAmount": 250000.00,
  "dueDay": 5,
  "alertDaysBefore": 2,
  "recurrence": "MENSAL",
  "startDate": "2026-12-01",
  "endDate": null,
  "responsibleUserId": "uuid",
  "notes": ""
}
```
  - 201: `PayableResponse`. Gera ocorrências futuras conforme recorrência.

- `GET /finance/payables` (ADMIN, MANAGER, FINANCE) — query `status`, `responsibleUserId`, `type`, `q`, `page/size/sort`.
- `GET /finance/payables/{id}` (ADMIN, MANAGER, FINANCE) — inclui ocorrências recentes.
- `PATCH /finance/payables/{id}` (ADMIN, MANAGER) — atualiza dados futuros; não altera ocorrências pagas/passadas.
- `POST /finance/payables/{id}/cancel` (ADMIN, MANAGER) — body `{ "reason": "..." }`; cancela conta e ocorrências futuras não pagas.

### Ocorrências de contas a pagar
- `GET /finance/payables/{id}/occurrences` (ADMIN, MANAGER, FINANCE) — query `status`, `from`, `to`.
- `POST /finance/payable-occurrences/{id}/pay` (ADMIN, MANAGER, FINANCE)
  - Headers: `Idempotency-Key`.
  - Body: `{ "amount": 250000.00, "occurredAt": "...", "paymentMethod": "TRANSFERENCIA", "reference": "TRF123", "notes": "" }`
  - 201: `{ "occurrence": {...}, "movement": {...} }`. Cria movimento `SAIDA` ligado à ocorrência.
  - Erros: `400 OCCURRENCE_NOT_PAYABLE`, `400 INVALID_PAYMENT_AMOUNT`.

- `POST /finance/payable-occurrences/{id}/cancel` (ADMIN, MANAGER)
  - Body: `{ "reason": "Serviço cancelado" }` → 200.

### Alertas e saldo
- `GET /finance/alerts` (ADMIN, MANAGER, FINANCE)
  - Query: `status` (`ATIVO`, `LIDO`, `SILENCIADO`), `type`, `from`, `to`, `page/size/sort`.
- `POST /finance/alerts/{id}/read` (ADMIN, MANAGER, FINANCE) → 204.
- `POST /finance/alerts/{id}/silence` (ADMIN, MANAGER) — body `{ "reason": "Tratado fora do sistema" }` → 204.

- `GET /finance/summary` (ADMIN, MANAGER, FINANCE)
  - Query: `from`, `to`, `groupBy=day|month|category`.
  - 200:
```json
{
  "from": "2026-12-01",
  "to": "2026-12-31",
  "totalIn": 500000.00,
  "totalOut": 320000.00,
  "balance": 180000.00,
  "byCategory": [{ "categoryId": "uuid", "name": "Venda de água", "type": "ENTRADA", "total": 500000.00 }]
}
```

## 10. WhatsApp

### Webhook (público, chamado pela Meta)
- `GET /whatsapp/webhook` — verificação: query `hub.mode`, `hub.verify_token`, `hub.challenge`. Responde `200` com challenge quando válido; `403` caso contrário.
- `POST /whatsapp/webhook` — receção: valida assinatura `X-Hub-Signature-256`, persiste payload bruto, enfileira processamento e responde `200` rapidamente. Idempotência por `wa_message_id`.

### Conversas
- `GET /whatsapp/conversations` (ADMIN, MANAGER)
  - Query: `status`, `assignedTo`, `unread`, `q` (telefone/nome/texto), `label`, `campaignId`, `from`, `to`, `page/size/sort`.
  - 200: `PageResponse<ConversationResponse>`.
- `GET /whatsapp/conversations/{id}` (ADMIN, MANAGER) — inclui cliente associado, última mensagem, janela 24h.
- `PATCH /whatsapp/conversations/{id}` (ADMIN, MANAGER) — body `{ "status": "ABERTA", "assignedToUserId": "uuid", "labels": ["entrega"], "version": 0 }`.
- `GET /whatsapp/conversations/{id}/messages` (ADMIN, MANAGER) — query `before`, `after`, `page/size/sort`.

`ConversationResponse` (resumo): `{ "id", "waNumber", "clientId", "clientName", "status", "assignedToUserId", "lastMessagePreview", "lastMessageAt", "unreadCount", "windowOpen", "labels", "version" }`.

### Mensagens
- `POST /whatsapp/conversations/{id}/messages` (ADMIN, MANAGER)
  - Headers: `Idempotency-Key`.
  - Body:
```json
{
  "type": "TEXT",
  "text": "Bom dia, a sua entrega está a caminho.",
  "templateId": null,
  "templateVariables": {},
  "replyToMessageId": null
}
```
  - 201: `MessageResponse` com estado inicial `EM_FILA`.
  - Erros: `400 WINDOW_CLOSED_USE_TEMPLATE`, `400 TEMPLATE_NOT_APPROVED`, `429 WHATSAPP_RATE_LIMIT`.

- `POST /whatsapp/messages/{id}/retry` (ADMIN, MANAGER) — reenvia mensagem falhada; 202.

### Templates e respostas rápidas
- `POST /whatsapp/templates` (ADMIN, MANAGER) — cria rascunho local.
- `GET /whatsapp/templates` (ADMIN, MANAGER) — query `status`, `category`, `language`.
- `POST /whatsapp/templates/{id}/submit` (ADMIN) — submete à Meta.
- `POST /whatsapp/templates/sync` (ADMIN) — sincroniza estados da Meta.
- `POST /whatsapp/quick-replies` (ADMIN, MANAGER) — `{ "title": "Saudação", "category": "GERAL", "text": "Bom dia {{nome}}" }`.
- `GET /whatsapp/quick-replies` (ADMIN, MANAGER).

### Campanhas e consentimento
- `POST /whatsapp/campaigns` (ADMIN, MANAGER)
  - Body: `{ "name": "Promoção Dezembro", "templateId": "uuid", "audience": { "clientStatus": ["ATIVO"], "consentMarketing": true }, "scheduledFor": "..." }`
  - 201: campanha em `RASCUNHO`.
- `POST /whatsapp/campaigns/{id}/schedule` (ADMIN, MANAGER) → 200.
- `POST /whatsapp/campaigns/{id}/send` (ADMIN) — confirma envio; apenas destinatários com `consentMarketing=true` e opt-out ausente.
- `GET /whatsapp/campaigns` / `GET /whatsapp/campaigns/{id}` (ADMIN, MANAGER).
- `POST /whatsapp/consents/{clientId}/opt-out` (ADMIN, MANAGER) — body `{ "reason": "Pedido do cliente", "channel": "WHATSAPP" }` → 200.
- `POST /whatsapp/consents/{clientId}/opt-in` (ADMIN, MANAGER) — body `{ "scope": "MARKETING", "consentVersion": "v1" }` → 200.

## 11. Sync offline

### POST `/sync/push` (autenticado, X-Device-Id obrigatório)
- Body:
```json
{
  "deviceId": "android-abc",
  "events": [
    {
      "eventId": "uuid",
      "idempotencyKey": "uuid",
      "eventType": "DELIVERY_COMPLETED",
      "schemaVersion": 1,
      "occurredAt": "2026-12-08T10:15:00Z",
      "localSequence": 123,
      "correlationId": "uuid",
      "causationId": null,
      "aggregateType": "DELIVERY",
      "aggregateId": "uuid",
      "payload": { }
    }
  ]
}
```
- 200:
```json
{
  "serverReceivedAt": "...",
  "results": [
    {
      "eventId": "uuid",
      "status": "ACCEPTED",
      "serverSequence": 10045,
      "code": null,
      "message": null,
      "aggregateVersion": 2
    }
  ]
}
```
- Estados por evento: `ACCEPTED`, `DUPLICATE`, `REJECTED`, `CONFLICT`.
- Erros de pedido inteiro: `401`, `403 DEVICE_NOT_BOUND`, `400 INVALID_SYNC_BATCH`.

### GET `/sync/pull` (autenticado, X-Device-Id obrigatório)
- Query: `cursor` (server_sequence inteiro, opcional), `limit` (default 200, máx 1000).
- 200:
```json
{
  "cursor": 10045,
  "nextCursor": 10200,
  "hasMore": true,
  "serverTime": "...",
  "changes": [
    {
      "serverSequence": 10046,
      "entityType": "CLIENT",
      "entityId": "uuid",
      "operation": "UPSERT",
      "version": 3,
      "payload": { }
    }
  ]
}
```
- `operation`: `UPSERT` ou `DELETE_LOGICAL`.

## 12. Dashboard, relatórios e exportação

### GET `/dashboard/summary` (ADMIN, MANAGER, FINANCE)
- Query: `date` ou `from/to`.
- 200: `{ "deliveriesToday": 0, "deliveriesCompleted": 0, "deliveriesFailed": 0, "bottlesOut": 0, "bottlesReturned": 0, "cashIn": 0.00, "cashOut": 0.00, "balance": 0.00, "payablesDueToday": 0, "payablesOverdue": 0 }`.

### Relatórios (JSON)
- `GET /reports/deliveries` (ADMIN, MANAGER) — filtros `from,to,courierId,status,zoneId`.
- `GET /reports/bottles` (ADMIN, MANAGER, WAREHOUSE) — filtros `from,to,bottleType,holderType`.
- `GET /reports/financial` (ADMIN, MANAGER, FINANCE) — filtros `from,to,type,categoryId`.
- `GET /reports/payables` (ADMIN, MANAGER, FINANCE) — filtros `from,to,status`.
- `GET /reports/clients` (ADMIN, MANAGER) — filtros `from,to,status,source,campaignId`.

### Exportações
- `GET /exports/deliveries.csv|pdf`
- `GET /exports/bottles.csv|pdf`
- `GET /exports/financial.csv|pdf`
- `GET /exports/payables.csv|pdf`
- Mesmos filtros dos relatórios. Resposta `200` com `Content-Type` adequado e `Content-Disposition`.
- Cada exportação gera evento `REPORT_EXPORTED` com filtros, ator e data.
