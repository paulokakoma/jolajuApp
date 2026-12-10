# Arquitetura técnica — backend Jolaju

**Versão:** 1.0  
**Data:** 2026-12-07  
**Estado:** proposta implementável (base para desenvolvimento do backend)  
**Âmbito:** API central Spring Boot, PostgreSQL, Redis, sincronização offline e integrações.

## 1. Objetivo

Esta pasta define a arquitetura técnica definitiva para completar o backend do Jolaju a partir da fundação já existente. O objetivo é permitir implementação por módulos, sem ambiguidade de contratos, dados, sincronização ou permissões.

Documentos:

| Documento | Conteúdo |
|---|---|
| [01-contratos-api.md](01-contratos-api.md) | Contrato REST completo (`/api/v1`), pedidos/respostas, erros e autorização |
| [02-modelo-dados.md](02-modelo-dados.md) | Modelo PostgreSQL, invariantes e plano de migrações V3–V7 |
| [03-sincronizacao-offline.md](03-sincronizacao-offline.md) | Outbox, push/pull, idempotência, conflitos e mapeamento de eventos |
| [04-permissoes-e-seguranca.md](04-permissoes-e-seguranca.md) | RBAC, aprovações, webhook, segredos, rate limiting e auditoria |
| [05-decisoes-tecnicas.md](05-decisoes-tecnicas.md) | Decisões fechadas, fora de V1 e riscos |

## 2. Estado atual (base existente)

O backend já implementa:

- Spring Boot 4 / Java 21, PostgreSQL, Flyway, Redis configurado no Docker Compose.
- JWT com *access token* + *refresh token* revogável (`/api/v1/auth/login|refresh|logout`).
- Perfis `ADMIN`, `MANAGER`, `FINANCE`, `WAREHOUSE`, `COURIER`.
- Clientes/porta-a-porta com normalização de telefone angolano (`+244XXXXXXXXX`), verificação de duplicado, estados e auditoria por evento.
- Eventos operacionais imutáveis (`operational_events`) e sequências legíveis (`code_sequences`).
- Formato de erro comum `ApiError` (`timestamp`, `status`, `code`, `message`, `path`).
- Paginação `PageResponse` (`content`, `page`, `size`, `totalElements`, `totalPages`).
- Migrações `V1__foundation.sql` e `V2__clients_and_events.sql`.

Além desta base, o repositório já inclui as fases 2 a 5 do plano: catálogo de produtos, encomendas, entregas e ocorrências, garrafões/stock e financeiro (categorias, movimentos, contas a pagar, ocorrências, pagamentos e resumo). As migrações `V3__bottles.sql`, `V4__orders_deliveries.sql` e `V5__finance.sql` acompanham estes módulos. Sincronização offline, WhatsApp, alertas persistidos e relatórios continuam pendentes.

Esta arquitetura **não substitui** o que já existe: estende-o. Os contratos e tabelas novos devem ser compatíveis com as entidades JPA atuais (`users`, `roles`, `refresh_tokens`, `clients`, `operational_events`, `code_sequences`).

## 3. Princípios arquiteturais

1. **Monólito modular.** Um único deploy Spring Boot, com pacotes por domínio. Sem microserviços na V1.
2. **PostgreSQL é a fonte de verdade.** SQLite é apenas cópia local/offline nos clientes; Redis é cache/coordenação.
3. **API é a única porta de escrita.** Clientes nunca acedem diretamente à base de dados.
4. **Eventos e movimentos imutáveis.** Correções por estorno/ajuste com `causation_id` e justificação.
5. **Saldos derivados.** Stock de garrafões, posse e saldo financeiro são projeções calculadas a partir de movimentos aceites.
6. **Sincronização por outbox.** Toda a operação offline gera evento local com UUID; o servidor aplica com idempotência.
7. **Uma encomenda, uma entrega.** Entrega parcial fecha a entrega como parcial e cria nova encomenda ligada ao remanescente.
8. **Porta-a-porta não cria encomenda.** Cria/atualiza cliente ou prospecto.
9. **Conta a pagar não é despesa.** A obrigação é registada separadamente; só o pagamento cria movimento `SAIDA`.
10. **WhatsApp transacional com confirmação humana na V1.** Mensagens recebidas podem gerar rascunho/ação pendente; não executam operações de negócio sem confirmação.
11. **Sem faturação, sem caixa, sem fornecedores.** O financeiro registra apenas entradas/saídas efetivas e contas a pagar.

## 4. Mapa de módulos

| Módulo (pacote) | Responsabilidade | Depende de | Tabelas principais |
|---|---|---|---|
| `auth` / `user` / `security` | Login, refresh, logout, utilizadores, perfis, device binding | base | `users`, `roles`, `user_roles`, `refresh_tokens`, `user_devices` |
| `client` | Clientes, porta-a-porta, duplicados, consentimentos, estados | auth, event, sequence | `clients`, `client_contacts` |
| `catalog` | Produtos/tipos de garrafão e preços ativos | auth | `products`, `product_prices` |
| `order` | Encomendas, itens, cancelamento, remanescente | client, catalog, event, sequence | `orders`, `order_items` |
| `delivery` | Entregas, ocorrências, prova operacional, conclusão/falha/remarcação | order, user, event | `deliveries`, `delivery_attempts`, `delivery_occurrences` |
| `bottle` | Garrafões, movimentos, projeção de posse/estado, stock, reconciliação | delivery, client, event | `bottles`, `bottle_movements`, `bottle_stock_balances` |
| `finance` | Categorias, entradas/saídas, contas a pagar, ocorrências, pagamentos, alertas, saldo/relatórios | auth, client, order, delivery, event | `finance_categories`, `financial_movements`, `payables`, `payable_occurrences`, `alerts` |
| `whatsapp` | Webhook, conversas, mensagens, templates, respostas rápidas, campanhas, consentimento/opt-out | client, order, delivery, finance, event | `wa_conversations`, `wa_messages`, `wa_templates`, `wa_quick_replies`, `wa_campaigns`, `wa_campaign_recipients` |
| `sync` | Push/pull, idempotência, resultados por evento, cursores por dispositivo | todos os módulos de escrita | `sync_devices`, `sync_idempotency`, `sync_outbox_results`, `operational_events` |
| `reporting` | Dashboard, relatórios e exportações | projeções/tabelas de leitura | vistas/projeções |
| `common` / `event` / `sequence` | Erros, paginação, utilitários, eventos, códigos legíveis | — | `operational_events`, `code_sequences` |

Dependências de sentido único:

```text
common/event/sequence
        ↑
auth/user/security
        ↑
client + catalog
        ↑
order → delivery → bottle
        ↑
finance (lê cliente/encomenda/entrega; escreve movimentos)
        ↑
whatsapp (lê/escreve contexto de negócio; não executa sem confirmação)
        ↑
sync (orquestra eventos de todos os módulos)
reporting (leitura)
```

## 5. Convenções transversais de API

- Base: `/api/v1`.
- JSON UTF-8. Datas/hora em UTC (`Instant`, ISO-8601). Apresentação `Africa/Luanda` é responsabilidade do cliente.
- Dinheiro: `BigDecimal` com 2 casas decimais, moeda implícita AOA na V1.
- Identificadores técnicos: UUID. Códigos legíveis: `CLI-000001`, `ORD-000001`, `DEL-000001`, `BOT-000001`, `FIN-000001`, `CAP-000001`.
- Autenticação: `Authorization: Bearer <accessToken>` (exceto login/refresh/logout e webhooks WhatsApp).
- Dispositivo: `X-Device-Id` obrigatório em endpoints de escrita operacional e em `/sync/*`.
- Idempotência: `Idempotency-Key` obrigatório em endpoints de escrita que possam ser repetidos por clientes offline (criações/confirmações/pagamentos/mensagens). Para `POST /sync/push` a idempotência é por evento (`eventId`/`idempotencyKey`).
- Paginação: `page` (0-based), `size`, `sort=campo,asc|desc` (Spring Pageable). Resposta no formato `PageResponse`.
- Erros: formato `ApiError` existente. Validação usa `code=VALIDATION_ERROR` ou `INVALID_BODY`.
- Concorrência otimista: entidades editáveis expõem `version`; atualizações enviam `version` e recebem `409 CONFLICT` em divergência.
- Listagens: filtros por *query params*; exportações usam os mesmos filtros.

## 6. Ordem de implementação recomendada

| Fase | Entrega | Critério de pronto |
|---|---:|---|
| 0 | Fundação (já existe) | Auth, clientes, eventos, Docker, Flyway V1/V2 |
| 1 | Utilizadores/dispositivos | CRUD de utilizadores, perfis, *device binding*, `/me` completo |
| 2 | Catálogo + encomendas | Produtos/preços, criar/cancelar encomenda, código `ORD-` |
| 3 | Entregas | Criar/atribuir/iniciar/concluir/falhar/remarcar entrega; regra 1 encomenda = 1 entrega |
| 4 | Garrafões e stock | Registo de garrafões, movimentos, projeções, reconciliação, entrada/ajuste |
| 5 | Financeiro | Categorias, movimentos, saldo derivado, contas a pagar/ocorrências/pagamento/alertas |
| 6 | Sync offline | `sync/push` e `sync/pull`, idempotência, cursores, conflitos |
| 7 | WhatsApp | Webhook, persistência, inbox, templates, envio, campanhas, opt-out |
| 8 | Relatórios/exportação | Dashboard e exportações PDF/CSV com auditoria |

Ordem técnica dentro de cada fase: migração Flyway → domínio/DTO → repositório → serviço transacional → controller/OpenAPI → testes de integração.

## 7. Definições de pronto (DoD) por módulo

- Migração Flyway compatível com V1/V2; sem `UPDATE/DELETE` em tabelas imutáveis.
- Endpoints documentados no OpenAPI e com validação Bean Validation.
- Regras de autorização por perfil cobertas por testes.
- Operações de escrita geram `operational_event` com `aggregate`, `actor`, `deviceId`, `correlationId` quando aplicável.
- Operações repetíveis aceitam `Idempotency-Key` ou `eventId`.
- Erros de negócio usam `ApiException` com código estável.
- Sem lógica de saldo/estado escrita manualmente fora da projeção derivada.

## 8. Fora de âmbito (V1)

- Faturação, recibos fiscais, contas correntes de clientes.
- Módulo de caixa/fecho de caixa.
- Fornecedores, compras e aprovisionamento completo.
- Pagamentos dentro do WhatsApp.
- Bot autónomo que cria/cancela/remarca encomendas sem confirmação humana.
- Sincronização direta entre dispositivos.
- Microserviços.
