# 05 — Decisões técnicas

## 1. Decisões fechadas

| # | Decisão | Justificação curta |
|---|---|---|
| D1 | Monólito modular Spring Boot 4 / Java 21 | Equipa/produto pequenos; menor complexidade operacional que microserviços; módulos internos preservam separação. |
| D2 | PostgreSQL como fonte de verdade | Transações, constraints, índices, JSONB e maturidade para auditoria/relatórios. |
| D3 | SQLite apenas local/offline | Permite operação sem rede no Windows/Entregador; nunca como fonte central. |
| D4 | Redis para cache, rate limiting, coordenação e idempotência curta | Acelera leituras e protege endpoints; dados críticos permanecem no PostgreSQL. |
| D5 | API REST `/api/v1` com JWT Bearer | Compatível com Flutter/Windows/Android e com a fundação existente. |
| D6 | `ApiError` e `PageResponse` mantidos | Compatibilidade com código já implementado e clientes já iniciados. |
| D7 | Eventos operacionais imutáveis | Auditoria confiável; correções por estorno/ajuste. |
| D8 | Saldos derivados de movimentos | Evita inconsistência por edição manual de contadores. |
| D9 | Garrafões com estado atual + livro de movimentos | Consulta rápida no estado atual e rastreabilidade completa no histórico. |
| D10 | Uma encomenda = uma entrega | Simplifica operação e estados; entrega parcial cria nova encomenda ligada ao remanescente. |
| D11 | Porta-a-porta não cria encomenda | Captação separada de venda; reduz erros operacionais. |
| D12 | Conta a pagar é compromisso; pagamento gera SAIDA | Preserva regra de saldo efetivo (entradas recebidas - saídas pagas). |
| D13 | Sem faturação, sem caixa, sem fornecedores na V1 | Mantém âmbito focado no operacional real pedido. |
| D14 | WhatsApp transacional com confirmação humana | Evita criar/cancelar/remarcar encomendas por interpretação automática incorreta. |
| D15 | Sync por outbox + push/pull com cursor | Suporta offline-first, idempotência e reconciliação determinística. |
| D16 | Idempotência por `eventId` (sync) e `Idempotency-Key` (REST) | Elimina duplicações em retries/reenvios. |
| D17 | Device binding por dispositivo/ator | Reduz conflito de posse (especialmente entregadores) e melhora auditoria. |
| D18 | Versionamento otimista em dados mestres | Conflitos explícitos em vez de sobrescrita silenciosa. |
| D19 | Flyway para migrações incrementais V1–V7 | Evolução controlada e reproduzível do esquema existente. |
| D20 | Dinheiro em `numeric(14,2)` AOA | Evita erros de arredondamento de floating point. |
| D21 | Tempo em UTC na BD/API; UI em `Africa/Luanda` | Consistência entre dispositivos e auditoria temporal correta. |
| D22 | Observabilidade por logs estruturados + métricas + auditoria | Necessário para suportar sync, WhatsApp e reconciliação. |

## 2. Fora da V1

- Faturação, recibos fiscais, integração fiscal, contas correntes.
- Caixa/fecho de caixa.
- Compras, fornecedores, contas a receber complexas.
- Bot/IA autónoma a executar ações de negócio sem confirmação.
- Pagamentos no WhatsApp.
- Multi-empresa/multi-armazém avançado (modelo preparado com campos simples, mas sem UI/processo completo).
- Otimização de rotas/geofencing avançado.
- Integração bancária automática.
- Microserviços e event bus externo (Kafka etc.).

## 3. Riscos e mitigação

| Risco | Impacto | Mitigação |
|---|---|---|
| Conflitos de stock/garrafões em operações offline concorrentes | Rejeições ou inconsistência percebida | Estado atual derivado no servidor, validação de posse na aplicação do evento, conflitos explícitos, reconciliação diária |
| Duplicação de operações por retries | Pagamentos/movimentos duplicados | `eventId` único, `Idempotency-Key`, transações atómicas, resultados reaproveitados |
| Relógio de dispositivo errado | Ordem temporal confusa | `occurredAt` + `receivedAt` + `server_sequence`; alerta de desvio > 5 min |
| Dispositivo partilhado/roubado | Acesso indevido | device binding, refresh token revogável, desativação remota, TTL curto de access token |
| Falha Redis | Perda de cache/rate limit | Redis não é fonte de verdade; fallback configurável; dados críticos no PostgreSQL |
| Webhook WhatsApp duplicado/forjado | Mensagens falsas ou duplicadas | validação HMAC, idempotência por `wa_message_id`, payload bruto guardado |
| Crescimento de `operational_events`/movimentos | Lentidão em consultas | índices por aggregate/data/ator, paginação, projeções, arquivamento futuro |
| Rejeições em lote offline grandes | Frustração do utilizador | resultados por evento, mensagens claras, parar dependentes, ecrã de conflitos |
| Alteração de regras de negócio durante implementação | Retrabalho | contratos e modelo definidos nesta pasta; mudanças via nova versão de evento/migração |
| Dados pessoais (telefone/endereço) | risco legal/privacidade | minimização, RBAC, auditoria, opt-in/opt-out, retenção definida |

## 4. Assunções práticas (a confirmar)

- Um entregador tem apenas um dispositivo ativo na V1.
- Android Gestão pode começar online com cache, mas contratos/sync já ficam preparados para offline-first.
- Pagamentos parciais de contas a pagar são suportados (modelo inclui `paid_amount`), embora a UI possa começar com pagamento total.
- Um número WhatsApp na V1; modelo suporta evolução.
- Media WhatsApp armazenada inicialmente em volume Docker, com abstração para S3/MinIO.
