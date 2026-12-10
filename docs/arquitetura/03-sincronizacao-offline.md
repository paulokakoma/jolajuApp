# 03 — Sincronização offline

## 1. Objetivo

Permitir que Windows Gestão e Android Entregador (e futuramente Android Gestão) trabalhem sem rede, enviando operações para a API quando houver ligação, sem duplicar efeitos nem perder histórico.

PostgreSQL é a autoridade final. SQLite local é fila + cache de trabalho.

## 2. Modelo de dados local (SQLite, cliente)

Tabelas mínimas por app offline:

### `outbox_events`
| Campo | Tipo | Notas |
|---|---|---|
| local_sequence | integer PK autoincrement | ordem local |
| event_id | text UUID único | id global do evento |
| idempotency_key | text único | igual a event_id por omissão |
| event_type | text | ex. `DELIVERY_COMPLETED` |
| schema_version | integer | |
| aggregate_type | text | |
| aggregate_id | text | |
| occurred_at_utc | text | ISO-8601 |
| correlation_id | text | nullable |
| causation_id | text | nullable |
| payload_json | text | |
| status | text | `PENDENTE`,`ENVIADO`,`ACEITE`,`DUPLICADO`,`REJEITADO`,`CONFLITO` |
| attempts | integer | |
| last_error_code | text | |
| last_error_message | text | |
| server_sequence | integer | nullable |
| created_at_utc | text | |

### `sync_state`
- `device_id`, `last_pulled_cursor`, `last_push_at`, `last_pull_at`, `app_version`.

### Projeções locais
Tabelas locais espelhando dados necessários (clientes, encomendas, entregas, garrafões, saldos, contas). Atualizadas por: (a) escrita local otimista após colocar na outbox; (b) confirmação/reconciliação no pull.

## 3. Envelope de evento

```json
{
  "eventId": "2f9d...",
  "idempotencyKey": "2f9d...",
  "eventType": "DELIVERY_COMPLETED",
  "schemaVersion": 1,
  "occurredAt": "2026-12-08T10:15:00Z",
  "localSequence": 123,
  "actorId": "uuid",
  "actorRole": "COURIER",
  "deviceId": "android-abc",
  "appVersion": "1.2.0",
  "aggregateType": "DELIVERY",
  "aggregateId": "uuid",
  "correlationId": "uuid",
  "causationId": null,
  "payload": {}
}
```

Regras:
- `eventId` é gerado no cliente no momento da ação; nunca muda.
- `idempotencyKey` = `eventId` por omissão.
- O servidor preenche `receivedAt` e `serverSequence`.
- O servidor rejeita `deviceId` diferente do header `X-Device-Id`.
- O servidor rejeita eventos de ator/dispositivo não vinculado.

## 4. Push (`POST /api/v1/sync/push`)

### Fluxo
1. Cliente envia lote ordenado por `localSequence` (máx. 100 eventos).
2. API autentica utilizador e valida `X-Device-Id` vinculado/ativo.
3. API abre transação por evento (ou subtransação/savepoint por item) para isolar falhas.
4. Para cada evento:
   - verifica idempotência (`sync_event_results`/`sync_idempotency` por `eventId`);
   - se já processado com mesmo payload: devolve resultado anterior `DUPLICATE`;
   - se já processado com payload diferente: devolve `CONFLICT` (`IDEMPOTENCY_PAYLOAD_MISMATCH`);
   - valida schema, permissões, versão/estado atual do agregado;
   - aplica efeito de domínio e insere `operational_event`;
   - guarda resultado.
5. Devolve resultados na mesma ordem.

### Resposta por evento

| status | Quando | Ação no cliente |
|---|---|---|
| `ACCEPTED` | aplicado | marcar outbox como aceite; guardar `serverSequence` |
| `DUPLICATE` | mesmo evento já aplicado | marcar como aceite (idempotente) |
| `REJECTED` | inválido/regra de negócio | marcar rejeitado; mostrar erro; exigir correção manual |
| `CONFLICT` | versão/estado divergiu | marcar conflito; abrir fluxo de resolução |

Exemplo:
```json
{
  "serverReceivedAt": "2026-12-08T10:15:02Z",
  "results": [
    { "eventId": "...", "status": "ACCEPTED", "serverSequence": 10045, "code": null, "message": null, "aggregateVersion": 2 },
    { "eventId": "...", "status": "REJECTED", "serverSequence": null, "code": "INVALID_BOTTLE_STATE", "message": "Garrafão não está em posse do entregador.", "aggregateVersion": 5 }
  ]
}
```

## 5. Pull (`GET /api/v1/sync/pull`)

### Fluxo
1. Cliente envia `cursor` (último `server_sequence` aplicado localmente) e `limit`.
2. Servidor devolve mudanças com `server_sequence > cursor`, ordenadas asc.
3. Cliente aplica em transação local, atualiza projeções e guarda `nextCursor`.
4. Repete até `hasMore=false`.

### Fonte das mudanças
- V1: leitura de projeções por `server_sequence`/`updated_at` lógico via tabela de *change feed* simples (`sync_changes`) alimentada na mesma transação do evento; ou derivação por entidades com `version/updated_at` + eventos.
- Recomendação: tabela `sync_changes` (append-only) para pull determinístico:

`sync_changes(server_sequence bigserial PK, entity_type, entity_id, operation, aggregate_version, payload jsonb, occurred_at)`.

Vantagem: cursor monotónico, simples para SQLite, suporta DELETE lógico.

### Tipos de entidade no pull
`CLIENT`, `PRODUCT`, `ORDER`, `DELIVERY`, `BOTTLE`, `BOTTLE_STOCK_SUMMARY`, `FINANCE_CATEGORY`, `FINANCIAL_MOVEMENT`, `PAYABLE`, `PAYABLE_OCCURRENCE`, `ALERT`, `WHATSAPP_CONVERSATION` (apenas gestão), `WHATSAPP_MESSAGE` (apenas gestão).

## 6. Idempotência

- Chave natural do evento: `event_id` (UUID). Constraint única em `operational_events.id` e índice único em `sync_event_results.event_id`.
- `Idempotency-Key` HTTP para endpoints REST não-sync: tabela `sync_idempotency` com hash do pedido.
- Mesmo `event_id` + mesmo payload: `DUPLICATE` com resultado original.
- Mesmo `event_id` + payload diferente: `CONFLICT` (possível corrupção/replay indevido).
- Reenvio nunca cria segundo movimento financeiro nem segundo movimento de garrafão.

## 7. Ordem e atomicidade

- Ordem de emissão: `localSequence` por dispositivo.
- Ordem de aplicação no servidor: por lote recebido, respeitando `localSequence`. Eventos de dispositivos diferentes podem intercalar.
- Atomicidade: um evento é tudo-ou-nada. Exemplo `DELIVERY_COMPLETED` aplica numa transação: valida entrega, cria movimentos de garrafão, cria movimento financeiro, atualiza projeções, insere `operational_event`, insere `sync_change`s.
- Se falhar um evento, os seguintes do mesmo lote não são automaticamente aplicados quando dependem dele; servidor devolve `REJECTED` com `code=DEPENDENCY_FAILED` para dependentes detetados (ou cliente para e reenvia depois). Recomendação V1: parar processamento do lote no primeiro `REJECTED/CONFLICT` de dependência local.

## 8. Conflitos

| Caso | Deteção | Resolução |
|---|---|---|
| Edição concorrente de cliente/produto/conta | `version` diferente | `CONFLICT`; cliente mostra comparação e pede escolha |
| Garrafão já não está na posse esperada | estado atual != `from_state/from_holder` | `REJECTED INVALID_BOTTLE_STATE` |
| Entrega já concluída/cancelada | estado atual incompatível | `REJECTED DELIVERY_NOT_MUTABLE` ou `DUPLICATE` se mesmo evento |
| Duplicado de cliente offline | telefone já existe no servidor | criar como `DUPLICATE_PENDING_REVIEW` ou associar ao existente conforme política; nunca perder registo |
| Mesmo entregador em 2 dispositivos | `user_devices` ativo diferente | bloquear push com `403 DEVICE_NOT_BOUND` |
| Relógio desviado > 5 min | `abs(receivedAt - occurredAt)` | aceitar mas marcar `clock_skew=true` em auditoria/alerta |

## 9. Device binding

- Cada dispositivo ativo tem registo em `user_devices`.
- Login devolve tokens; primeiro push/pull exige `X-Device-Id` registado.
- Entregador: apenas 1 dispositivo ativo `COURIER`. Troca exige desativação pelo ADMIN/MANAGER.
- Gestão Windows/Android: dispositivos registáveis por utilizador; política de múltiplos dispositivos permitida para gestão (configurável), mas com versão otimista.
- Pedido com dispositivo revogado: `403 DEVICE_NOT_BOUND`.

## 10. Mapeamento evento → efeitos

| eventType | Agregado | Efeito |
|---|---|---|
| `CLIENT_CREATED` | CLIENT | cria cliente, gera código se necessário |
| `CLIENT_UPDATED` | CLIENT | atualiza dados com versão |
| `CLIENT_STATUS_CHANGED` | CLIENT | altera estado |
| `CLIENT_MERGED` | CLIENT | funde duplicados |
| `ORDER_CREATED` | ORDER | cria encomenda+itens |
| `ORDER_CANCELLED` | ORDER | cancela encomenda |
| `DELIVERY_ASSIGNED` | DELIVERY | atribui entregador |
| `DELIVERY_STARTED` | DELIVERY | estado `EM_CURSO` |
| `DELIVERY_COMPLETED` | DELIVERY | conclui/parcial; gera movimentos garrafão; gera ENTRADA se pagamento; cria encomenda remanescente se parcial |
| `DELIVERY_FAILED` | DELIVERY | marca falhada; cria ocorrência/tentativa |
| `DELIVERY_RESCHEDULED` | DELIVERY | remarca |
| `DELIVERY_CANCELLED` | DELIVERY | cancela |
| `BOTTLE_COLLECTED_EMPTY` | BOTTLE/DELIVERY | movimento CLIENTE_VAZIO→ENTREGADOR_VAZIO |
| `BOTTLES_RETURNED_TO_WAREHOUSE` | BOTTLE | movimento ENTREGADOR_*→ARMAZEM_* |
| `STOCK_ENTRY` | BOTTLE | cria/atualiza garrafão e movimento de entrada |
| `STOCK_ADJUSTMENT` | BOTTLE | movimento de ajuste (aprovado) |
| `BOTTLE_REFILLED` | BOTTLE | ARMAZEM_VAZIO→ARMAZEM_CHEIO |
| `BOTTLE_DAMAGED` / `BOTTLE_LOST` | BOTTLE | altera estado com aprovação |
| `FINANCIAL_MOVEMENT_CREATED` | FINANCIAL_MOVEMENT | cria movimento |
| `FINANCIAL_MOVEMENT_REVERSED` | FINANCIAL_MOVEMENT | cria estorno e reabre ocorrência se aplicável |
| `PAYABLE_CREATED/UPDATED/CANCELLED` | PAYABLE | gere conta/ocorrências |
| `PAYABLE_PAID` | PAYABLE_OCCURRENCE | cria SAIDA + marca ocorrência paga/parcial |
| `WHATSAPP_MESSAGE_SENT/RECEIVED` | WHATSAPP | atualiza conversa/mensagem |

## 11. Segurança e limites

- `limit` pull máximo 1000; push máximo 100 eventos por pedido.
- Rate limit por utilizador/dispositivo (ver documento 04).
- Payload máximo por evento: 64 KB; lote: 2 MB.
- Eventos desconhecidos: `REJECTED UNKNOWN_EVENT_TYPE`.
- Schema version desconhecida: `REJECTED UNSUPPORTED_SCHEMA_VERSION`.

## 12. Observabilidade

- Métricas: eventos recebidos/aceites/duplicados/rejeitados/conflitos, latência push/pull, atraso de cursor por dispositivo.
- Logs estruturados com `eventId`, `deviceId`, `actorId`, `aggregateType`, `result`.
- Tabela/relatório de conflitos pendentes para administração.
