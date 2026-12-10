# 02 — Modelo de dados (PostgreSQL)

**Base:** PostgreSQL 16+  
**Migrações:** Flyway (`V1...Vn`)  
**Convenções:** UUID como PK (`id`), `created_at`/`updated_at` em `timestamptz` (UTC), dinheiro `numeric(14,2)`, estados como `varchar` com CHECK (não ENUM nativo, para facilitar evolução), JSON técnico em `jsonb`.

## 1. Compatibilidade com o existente

Tabelas já existentes (não renomear):

| Tabela | Estado | Notas de evolução |
|---|---|---|
| `roles` | V1 | manter |
| `users` | V1 | manter; adicionar colunas por migração só se necessário |
| `user_roles` | V1 | manter |
| `refresh_tokens` | V1 | manter |
| `code_sequences` | V1 | manter; adicionar sequências `order`,`delivery`,`bottle`,`financial_movement`,`payable` |
| `clients` | V2 | manter; evolução por `ALTER TABLE` se necessário (zone_id, version já existe) |
| `operational_events` | V2 | manter; adicionar colunas `server_sequence` já existe, `sync_status` não é necessário no servidor |

Regra: novas FKs para `users`/`clients` usam `uuid` e `ON DELETE RESTRICT` (ou `SET NULL` apenas em referências opcionais de auditoria).

## 2. Diagrama lógico (resumo)

```text
users ─┬─< user_roles >─ roles
       ├─< refresh_tokens
       ├─< user_devices
       └─< sync_cursors

clients ─┬─< orders ─┬─< order_items >─ products ─< product_prices
         │           └─1 deliveries ─┬─< delivery_attempts
         │                            ├─< delivery_occurrences
         │                            ├─< bottle_movements
         │                            └─< financial_movements
         ├─< bottles (current holder when CLIENT)
         ├─< financial_movements
         ├─< wa_conversations ─< wa_messages
         └─< wa_consent_events

bottles ─< bottle_movements >─ operational_events (lógico)
bottle_stock_balances (projeção)

finance_categories ─< financial_movements
finance_categories ─< payables ─< payable_occurrences ─< financial_movements
payables ─< finance_alerts

wa_campaigns ─< wa_campaign_recipients >─ wa_conversations/clients
wa_templates
wa_quick_replies

sync_idempotency (chaves)
operational_events (imutável)
```

## 3. Tabelas por domínio

### 3.1 Utilizadores e dispositivos (V7)

#### `user_devices`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| user_id | uuid FK users | não | |
| device_id | varchar(120) | não | identificador do cliente |
| label | varchar(120) | sim | |
| platform | varchar(20) | não | `ANDROID`,`WINDOWS`,`WEB` |
| app_type | varchar(20) | não | `COURIER`,`MANAGEMENT` |
| active | boolean | não | default true |
| bound_at | timestamptz | não | |
| last_seen_at | timestamptz | sim | |
| revoked_at | timestamptz | sim | |
| revoked_by | uuid FK users | sim | |

Índices/constraints: `unique(device_id) where active = true` (um dispositivo ativo só a um utilizador), `index(user_id, active)`.

Invariante: entregador só pode ter 1 dispositivo ativo por `app_type=COURIER` (validado no serviço; índice parcial recomendado).

#### `auth_audit` (V7)
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| user_id | uuid FK users | sim | null em login falhado desconhecido |
| username | varchar(60) | sim | |
| action | varchar(40) | não | `LOGIN_SUCCESS`,`LOGIN_FAILED`,`REFRESH`,`LOGOUT`,`PASSWORD_RESET` |
| device_id | varchar(120) | sim | |
| ip_address | varchar(60) | sim | |
| occurred_at | timestamptz | não | |
| details | jsonb | sim | |

Índice: `(occurred_at desc)`, `(user_id, occurred_at desc)`.

### 3.2 Clientes (evolução V2/V7)

`clients` já existe. Alterações previstas (V7, se necessário):
- `zone_id uuid null` (FK futura `zones` ou tabela simples; V1 pode ser texto/sem FK rígida).
- `merged_into_client_id uuid null references clients(id)`.
- `merged_at timestamptz null`.
- `version` já existe (OK para concorrência otimista).

#### `client_contacts` (V7)
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| client_id | uuid FK clients | não | |
| name | varchar(120) | não | |
| phone | varchar(16) | não | normalizado |
| phone_raw | varchar(40) | não | |
| relationship | varchar(30) | sim | |
| is_primary | boolean | não | default false |
| created_at | timestamptz | não | |

Índices: `(client_id)`, unique parcial `(client_id) where is_primary = true`.

### 3.3 Catálogo (V4)

#### `products`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| code | varchar(40) | não | único |
| name | varchar(120) | não | |
| bottle_type | varchar(30) | não | ex. `20L` |
| capacity_liters | numeric(6,2) | sim | |
| active | boolean | não | |
| created_at/updated_at | timestamptz | não | |
| version | bigint | não | |

#### `product_prices`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| product_id | uuid FK products | não | |
| amount | numeric(14,2) | não | > 0 |
| currency | varchar(3) | não | `AOA` |
| valid_from | timestamptz | não | |
| valid_to | timestamptz | sim | null = atual |
| created_by | uuid FK users | sim | |
| created_at | timestamptz | não | |

Índices: `(product_id, valid_from desc)`, unique parcial `(product_id) where valid_to is null`.

### 3.4 Encomendas e entregas (V4)

#### `orders`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| code | varchar(20) | não | único `ORD-000001` |
| client_id | uuid FK clients | não | |
| status | varchar(20) | não | CHECK |
| source | varchar(30) | não | `GESTAO`,`WHATSAPP`,`PORTA_A_PORTA_CONVERSAO`,`SISTEMA` |
| scheduled_for | timestamptz | sim | |
| zone_id | uuid | sim | |
| address_override | varchar(255) | sim | |
| total_amount | numeric(14,2) | não | default 0 |
| origin_order_id | uuid FK orders | sim | remanescente |
| notes | varchar(500) | sim | |
| created_by | uuid FK users | sim | |
| cancelled_reason | varchar(300) | sim | |
| cancelled_at | timestamptz | sim | |
| created_at/updated_at | timestamptz | não | |
| version | bigint | não | |

Índices: `(client_id, created_at desc)`, `(status, scheduled_for)`, `(origin_order_id)`.

Invariantes: `status=CANCELADA => cancelled_reason not null`; `origin_order_id != id`.

#### `order_items`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| order_id | uuid FK orders | não | |
| product_id | uuid FK products | não | |
| quantity | integer | não | > 0 |
| unit_price | numeric(14,2) | não | >= 0 |
| total_amount | numeric(14,2) | não | quantity*unit_price |
| quantity_delivered | integer | não | default 0 |
| created_at | timestamptz | não | |

Índices: `(order_id)`. CHECK: `quantity_delivered >= 0 and quantity_delivered <= quantity`.

#### `deliveries`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| code | varchar(20) | não | único `DEL-000001` |
| order_id | uuid FK orders | não | **único** (1 encomenda = 1 entrega) |
| client_id | uuid FK clients | não | desnormalizado para consulta |
| courier_id | uuid FK users | sim | |
| status | varchar(20) | não | CHECK |
| scheduled_for | timestamptz | sim | |
| started_at | timestamptz | sim | |
| completed_at | timestamptz | sim | |
| failure_reason | varchar(120) | sim | |
| notes | varchar(500) | sim | |
| created_by | uuid FK users | sim | |
| created_at/updated_at | timestamptz | não | |
| version | bigint | não | |

Constraints/índices: `unique(order_id)`, `(courier_id, scheduled_for)`, `(status, scheduled_for)`, `(client_id, created_at desc)`.

#### `delivery_attempts`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| delivery_id | uuid FK deliveries | não | |
| attempt_no | integer | não | |
| status | varchar(20) | não | |
| reason | varchar(120) | sim | |
| notes | varchar(500) | sim | |
| occurred_at | timestamptz | não | |
| actor_id | uuid FK users | sim | |
| device_id | varchar(120) | sim | |
| created_at | timestamptz | não | |

Unique `(delivery_id, attempt_no)`.

#### `delivery_occurrences`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| delivery_id | uuid FK deliveries | sim | |
| order_id | uuid FK orders | sim | |
| client_id | uuid FK clients | sim | |
| type | varchar(60) | não | |
| severity | varchar(20) | não | `BAIXA`,`MEDIA`,`ALTA` |
| description | varchar(500) | não | |
| occurred_at | timestamptz | não | |
| actor_id | uuid FK users | sim | |
| device_id | varchar(120) | sim | |
| created_at | timestamptz | não | |

## 4. Garrafões e stock (V3)

### `bottles`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| code | varchar(30) | não | único `BOT-000001` |
| bottle_type | varchar(30) | não | ex. `20L` |
| current_state | varchar(20) | não | `CHEIO`,`VAZIO`,`DANIFICADO`,`EXTRAVIADO` |
| current_holder_type | varchar(20) | não | `ARMAZEM`,`ENTREGADOR`,`CLIENTE`,`NENHUM` |
| current_holder_id | uuid | sim | user/client id conforme holder |
| condition | varchar(20) | não | `BOM`,`DANIFICADO`,`INUTILIZAVEL` |
| active | boolean | não | default true |
| acquired_at | timestamptz | sim | |
| notes | varchar(500) | sim | |
| last_movement_id | uuid | sim | |
| created_at/updated_at | timestamptz | não | |
| version | bigint | não | |

Índices: unique `(code)`, `(current_state, current_holder_type)`, `(current_holder_type, current_holder_id)`, `(bottle_type)`.

Invariantes: `holder_type=CLIENTE => current_holder_id not null`; `holder_type=NENHUM => current_holder_id is null`; `EXTRAVIADO => holder_type=NENHUM`.

### `bottle_movements` (imutável)
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| event_id | uuid FK operational_events | não | |
| bottle_id | uuid FK bottles | não | |
| from_state | varchar(20) | não | |
| from_holder_type | varchar(20) | não | |
| from_holder_id | uuid | sim | |
| to_state | varchar(20) | não | |
| to_holder_type | varchar(20) | não | |
| to_holder_id | uuid | sim | |
| occurred_at | timestamptz | não | hora dispositivo |
| received_at | timestamptz | não | hora servidor |
| actor_id | uuid FK users | sim | |
| device_id | varchar(120) | sim | |
| reason | varchar(120) | sim | obrigatório em ajustes |
| notes | varchar(500) | sim | |
| correlation_id | uuid | sim | |
| reversal_of_movement_id | uuid FK bottle_movements | sim | estorno |

Índices: `(bottle_id, occurred_at desc)`, `(event_id)`, `(to_holder_type, to_holder_id)`, `(occurred_at desc)`.
Proteção: trigger `BEFORE UPDATE OR DELETE` a levantar exceção.

### `bottle_stock_balances` (projeção)
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| bottle_type | varchar(30) | não | |
| state | varchar(20) | não | |
| holder_type | varchar(20) | não | |
| holder_id | uuid | sim | |
| quantity | bigint | não | >= 0 |
| updated_at | timestamptz | não | |

PK composta: `(bottle_type, state, holder_type, coalesce(holder_id, '00000000-0000-0000-0000-000000000000'))` (ou usar unique index com `coalesce`).

## 5. Financeiro (V5)

### `finance_categories`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| name | varchar(80) | não | único por tipo |
| type | varchar(10) | não | `ENTRADA`,`SAIDA` |
| active | boolean | não | |
| system_code | varchar(40) | sim | ex. `WATER_SALE`,`PAYABLE_PAYMENT` |
| created_at/updated_at | timestamptz | não | |
| version | bigint | não | |

### `financial_movements` (imutável, correção por estorno)
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| code | varchar(20) | não | único `FIN-000001` |
| movement_type | varchar(10) | não | `ENTRADA`,`SAIDA` |
| amount | numeric(14,2) | não | > 0 |
| occurred_at | timestamptz | não | |
| category_id | uuid FK finance_categories | não | |
| description | varchar(255) | não | |
| payment_method | varchar(20) | não | |
| reference | varchar(120) | sim | |
| responsible_id | uuid FK users | não | |
| client_id | uuid FK clients | sim | |
| order_id | uuid FK orders | sim | |
| delivery_id | uuid FK deliveries | sim | |
| payable_occurrence_id | uuid FK payable_occurrences | sim | |
| reversed_movement_id | uuid FK financial_movements | sim | movimento original estornado |
| reversal_reason | varchar(300) | sim | |
| device_id | varchar(120) | sim | |
| created_offline | boolean | não | default false |
| created_at | timestamptz | não | |
| correlation_id | uuid | sim | |

Índices: `(occurred_at desc)`, `(movement_type, occurred_at desc)`, `(category_id)`, `(client_id)`, `(delivery_id)`, `(payable_occurrence_id)`.
Trigger de imutabilidade (sem UPDATE/DELETE).

Invariantes: valor > 0; categoria.type == movement_type; pagamento de conta a pagar => `movement_type=SAIDA` e `payable_occurrence_id not null`.

### `payables`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| code | varchar(20) | não | único `CAP-000001` |
| name | varchar(120) | não | |
| payee | varchar(120) | não | |
| category_id | uuid FK finance_categories | não | tipo SAIDA |
| payable_type | varchar(20) | não | `PONTUAL`,`FIXA`,`VARIAVEL` |
| amount | numeric(14,2) | sim | obrigatório se FIXA |
| estimated_amount | numeric(14,2) | não | |
| due_day | smallint | não | 1-31 |
| alert_days_before | smallint | sim | |
| recurrence | varchar(20) | não | `NENHUMA`,`MENSAL`,`TRIMESTRAL`,`SEMESTRAL`,`ANUAL` |
| start_date | date | não | |
| end_date | date | sim | |
| responsible_user_id | uuid FK users | não | |
| notes | varchar(500) | sim | |
| active | boolean | não | |
| created_by | uuid FK users | sim | |
| created_at/updated_at | timestamptz | não | |
| version | bigint | não | |

### `payable_occurrences`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| payable_id | uuid FK payables | não | |
| period_reference | varchar(7) | sim | `2026-12` |
| due_date | date | não | |
| alert_date | date | não | |
| expected_amount | numeric(14,2) | não | |
| confirmed_amount | numeric(14,2) | sim | |
| paid_amount | numeric(14,2) | não | default 0 |
| status | varchar(20) | não | CHECK |
| paid_at | timestamptz | sim | |
| cancelled_reason | varchar(300) | sim | |
| created_at/updated_at | timestamptz | não | |
| version | bigint | não | |

Índices: unique `(payable_id, period_reference)` para recorrentes, `(status, due_date)`, `(alert_date, status)`.
Invariante: `PAGA => paid_at not null`; `CANCELADA => cancelled_reason not null`.

### `finance_alerts`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| type | varchar(40) | não | `PAYABLE_DUE`,`PAYABLE_OVERDUE`,`STOCK_DIVERGENCE` |
| status | varchar(20) | não | `ATIVO`,`LIDO`,`SILENCIADO` |
| severity | varchar(20) | não | |
| title | varchar(160) | não | |
| message | varchar(500) | não | |
| payable_occurrence_id | uuid FK payable_occurrences | sim | |
| responsible_user_id | uuid FK users | sim | |
| due_date | date | sim | |
| read_at | timestamptz | sim | |
| silenced_at | timestamptz | sim | |
| silence_reason | varchar(300) | sim | |
| created_at | timestamptz | não | |

Índices: `(status, created_at desc)`, `(responsible_user_id, status)`, unique parcial para evitar alerta duplicado por ocorrência/tipo/dia.

## 6. WhatsApp (V6)

### `wa_conversations`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| wa_number | varchar(16) | não | normalizado |
| client_id | uuid FK clients | sim | |
| status | varchar(20) | não | `NOVA`,`ABERTA`,`PENDENTE`,`RESOLVIDA`,`BLOQUEADA` |
| assigned_to_user_id | uuid FK users | sim | |
| last_message_at | timestamptz | sim | |
| last_message_preview | varchar(255) | sim | |
| unread_count | integer | não | default 0 |
| window_expires_at | timestamptz | sim | última msg cliente + 24h |
| labels | jsonb | não | default `[]` |
| created_at/updated_at | timestamptz | não | |
| version | bigint | não | |

Índices: unique `(wa_number)` (V1 um número = uma conversa ativa), `(status, last_message_at desc)`, `(client_id)`.

### `wa_messages`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| conversation_id | uuid FK wa_conversations | não | |
| direction | varchar(10) | não | `INBOUND`,`OUTBOUND` |
| wa_message_id | varchar(120) | sim | id Meta; único quando presente |
| type | varchar(20) | não | `TEXT`,`IMAGE`,`AUDIO`,`DOCUMENT`,`VIDEO`,`LOCATION`,`TEMPLATE`,`INTERACTIVE` |
| status | varchar(20) | não | `EM_FILA`,`ENVIADA`,`ENTREGUE`,`LIDA`,`FALHOU`,`RECEBIDA` |
| body_text | text | sim | |
| payload_raw | jsonb | sim | mensagem normalizada/bruta |
| template_id | uuid FK wa_templates | sim | |
| idempotency_key | varchar(120) | sim | único quando presente |
| error_code | varchar(60) | sim | |
| error_message | varchar(500) | sim | |
| sent_by_user_id | uuid FK users | sim | |
| occurred_at | timestamptz | não | |
| created_at | timestamptz | não | |

Índices: unique `(wa_message_id)` onde not null, unique `(idempotency_key)` onde not null, `(conversation_id, occurred_at desc)`, `(status)`.

### `wa_templates`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| template_name | varchar(120) | não | |
| language | varchar(10) | não | `pt_PT`/`pt_AO` |
| category | varchar(30) | não | `UTILITY`,`MARKETING`,`AUTHENTICATION` |
| status | varchar(20) | não | `RASCUNHO`,`EM_APROVACAO`,`APROVADO`,`REJEITADO`,`PAUSADO` |
| version | integer | não | |
| header | text | sim | |
| body | text | não | |
| footer | text | sim | |
| buttons | jsonb | sim | |
| variables | jsonb | sim | |
| meta_template_id | varchar(120) | sim | |
| rejection_reason | varchar(500) | sim | |
| approved_at | timestamptz | sim | |
| created_at/updated_at | timestamptz | não | |

Unique `(template_name, language, version)`.

### `wa_quick_replies`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| title | varchar(120) | não | |
| category | varchar(60) | sim | |
| text | text | não | |
| active | boolean | não | |
| created_by | uuid FK users | sim | |
| created_at/updated_at | timestamptz | não | |

### `wa_campaigns`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| name | varchar(120) | não | |
| template_id | uuid FK wa_templates | não | |
| status | varchar(20) | não | `RASCUNHO`,`AGENDADA`,`A_ENVIAR`,`CONCLUIDA`,`CANCELADA` |
| audience_filter | jsonb | não | |
| scheduled_for | timestamptz | sim | |
| created_by | uuid FK users | sim | |
| created_at/updated_at | timestamptz | não | |

### `wa_campaign_recipients`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| campaign_id | uuid FK wa_campaigns | não | |
| client_id | uuid FK clients | sim | |
| wa_number | varchar(16) | não | |
| status | varchar(20) | não | `PENDENTE`,`ENVIADA`,`FALHOU`,`IGNORADA_OPT_OUT` |
| message_id | uuid FK wa_messages | sim | |
| created_at | timestamptz | não | |

Unique `(campaign_id, wa_number)`.

### `wa_consent_events`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| client_id | uuid FK clients | não | |
| scope | varchar(20) | não | `OPERATIONAL`,`MARKETING` |
| action | varchar(20) | não | `OPT_IN`,`OPT_OUT` |
| channel | varchar(20) | não | `WHATSAPP`,`PORTA_A_PORTA`,`GESTAO` |
| consent_version | varchar(40) | sim | |
| reason | varchar(300) | sim | |
| actor_id | uuid FK users | sim | |
| occurred_at | timestamptz | não | |

## 7. Sincronização (V7)

### `sync_cursors`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| device_id | varchar(120) PK | não | |
| user_id | uuid FK users | não | |
| last_pulled_server_sequence | bigint | não | default 0 |
| last_push_at | timestamptz | sim | |
| last_pull_at | timestamptz | sim | |
| updated_at | timestamptz | não | |

### `sync_idempotency`
| Coluna | Tipo | Nulo | Notas |
|---|---|---:|---|
| id | uuid PK | não | |
| scope | varchar(60) | não | ex. `SYNC_EVENT`,`HTTP_CREATE_ORDER` |
| idempotency_key | varchar(120) | não | |
| request_hash | varchar(64) | não | SHA-256 |
| response_status | integer | não | |
| response_body | jsonb | não | resultado armazenado |
| created_at | timestamptz | não | |
| expires_at | timestamptz | sim | |

Unique `(scope, idempotency_key)`.

### `sync_event_results` (opcional mas recomendado)
Tabela de apoio para devolver o mesmo resultado em reenvios de sync: `event_id` (PK), `device_id`, `status`, `server_sequence`, `code`, `message`, `aggregate_version`, `processed_at`.

## 8. Plano de migrações

| Migração | Conteúdo | Dependências |
|---|---|---|
| V1 (existe) | roles, users, user_roles, refresh_tokens, code_sequences | — |
| V2 (existe) | clients, operational_events | V1 |
| V3 | `bottles`, `bottle_movements` (imutável), `bottle_stock_balances`, sequências `bottle`, índices/triggers | V2 |
| V4 | `products`, `product_prices`, `orders`, `order_items`, `deliveries`, `delivery_attempts`, `delivery_occurrences`, sequências `order`,`delivery` | V2,V3 |
| V5 | `finance_categories`, `financial_movements` (imutável), `payables`, `payable_occurrences`, `finance_alerts`, sequência `financial_movement`,`payable`, seed categorias base | V4 |
| V6 | `wa_conversations`, `wa_messages`, `wa_templates`, `wa_quick_replies`, `wa_campaigns`, `wa_campaign_recipients`, `wa_consent_events` | V2,V4,V5 |
| V7 | `user_devices`, `auth_audit`, `client_contacts`, `sync_cursors`, `sync_idempotency`, `sync_event_results`, alterações `clients` (merge/zone), índices adicionais | V1-V6 |

Notas:
- Cada migração deve incluir `CHECK` constraints para estados.
- Triggers de imutabilidade em `operational_events` (reforço), `bottle_movements`, `financial_movements`.
- Seeds: categorias financeiras mínimas e sequências novas (`insert ... on conflict do nothing`).

## 9. Invariantes globais

- Nenhum movimento financeiro ou de garrafão é atualizado/apagado por SQL aplicacional normal.
- `financial_movements.amount > 0`; o sinal é dado por `movement_type`.
- Uma ocorrência paga tem pelo menos um movimento `SAIDA` ligado.
- Um garrafão tem no máximo um estado atual; `bottles` é a projeção e `bottle_movements` é a verdade histórica.
- `orders` com entrega: `deliveries.order_id` é único.
- Saldo financeiro = `sum(ENTRADA) - sum(SAIDA)` sobre movimentos não estornados/ajustados conforme regra de estorno.
- Clientes fundidos mantêm `merged_into_client_id`; consultas operacionais usam o cliente principal.
