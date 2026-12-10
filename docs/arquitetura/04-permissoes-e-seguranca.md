# 04 — Permissões e segurança

## 1. Modelo de segurança

- **Autenticação:** JWT Bearer. Access token curto (15 min por omissão), refresh token opaco revogável (30 dias por omissão), hash SHA-256 persistido em `refresh_tokens`.
- **Autorização:** RBAC por perfil (`ROLE_*` no Spring Security). Regras finas no serviço quando dependem do dono do recurso (ex.: entregador só vê/altera as suas entregas).
- **Canal:** HTTPS obrigatório fora de desenvolvimento. Nginx termina TLS no deploy.
- **Fonte de verdade de identidade:** tabela `users` + `user_roles`. Estado `ACTIVE` obrigatório para login/refresh.
- **Dispositivos:** `X-Device-Id` registado em `user_devices`. Operações offline exigem dispositivo ativo vinculado.

## 2. Matriz de permissões

Legenda: **C** criar, **R** ler, **U** atualizar, **A** aprovar/ação sensível, **E** exportar, **—** sem acesso.

| Módulo / operação | ADMIN | MANAGER | FINANCE | WAREHOUSE | COURIER |
|---|:---:|:---:|:---:|:---:|:---:|
| Auth login/refresh/logout | próprio | próprio | próprio | próprio | próprio |
| `/me` | R | R | R | R | R |
| Utilizadores: criar/editar/desativar/reset password | C/R/U/A | R | — | — | — |
| Dispositivos: vincular/desvincular | C/R/U | C/R/U | — | — | R próprio (limitado) |
| Perfis: listar | R | R | — | — | — |
| Clientes: listar/consultar | R | R | R | R | R (escopo operacional) |
| Clientes: criar prospecto/interessado | C | C | — | — | C |
| Clientes: editar dados | U | U | — | — | — |
| Clientes: ativar/inativar/reativar | A | A | — | — | — (transições limitadas já definidas) |
| Clientes: fundir duplicados | A | — | — | — | — |
| Contactos/agregado familiar | C/R/U | C/R/U | — | — | R |
| Produtos/preços | C/R/U | C/R/U | R | R | R |
| Encomendas: criar/editar/cancelar | C/R/U | C/R/U | R | R | R (próprias atribuídas) |
| Entregas: criar/atribuir/cancelar | C/R/U | C/R/U | R | R | R |
| Entregas: iniciar/concluir/falhar/remarcar | C/R/U | C/R/U | — | — | C/R/U (próprias) |
| Ocorrências de entrega | C/R | C/R | R | R | C/R (próprias) |
| Garrafões: criar/consultar | C/R/U | C/R/U | R | C/R/U | R (próprios em posse) |
| Movimentos de garrafão operacionais | C/R | C/R | R | C/R | C (via eventos de entrega/recolha) |
| Ajuste de stock / dano / perda / extravio | A | A | — | C pedido | C pedido |
| Reconciliação de stock | R/A | R/A | R | R | — |
| Categorias financeiras | C/R/U | C/R/U | R | — | — |
| Movimentos financeiros: listar/consultar | R | R | R | — | R (próprios pagamentos) |
| Movimentos financeiros: registar ENTRADA pagamento entrega | C | C | C | — | C (apenas entrega própria) |
| Movimentos financeiros: registar outras entradas/saídas | C | C | C | — | — |
| Estorno/reversão financeira | A | A | — | — | — |
| Contas a pagar: criar/editar/cancelar | C/R/U | C/R/U | R | — | — |
| Pagar ocorrência de conta a pagar | C | C | C | — | — |
| Alertas financeiros: ver/ler/silenciar | R/U | R/U | R/U | — | — |
| Resumo financeiro/relatório financeiro | R/E | R/E | R/E | — | — |
| WhatsApp: conversas/mensagens | R/C/U | R/C/U | — | — | — |
| WhatsApp: templates/configuração | C/R/U/A | C/R/U | — | — | — |
| WhatsApp: campanhas/opt-out | C/R/U/A | C/R/U | — | — | — |
| Webhook WhatsApp | público (assinatura) | público (assinatura) | público (assinatura) | público (assinatura) | público (assinatura) |
| Sync push/pull | C/R próprio dispositivo | C/R próprio dispositivo | C/R próprio dispositivo | C/R próprio dispositivo | C/R próprio dispositivo |
| Dashboard/relatórios/exportações | R/E | R/E | R/E (financeiro) | R (stock/entregas) | R (próprio) |

Regras de implementação:
- `@PreAuthorize` para regra de perfil; verificação de propriedade no serviço (`courierId == actor.id`).
- Respostas 403 não devem revelar existência de recursos sensíveis quando apropriado; para IDs opacos, `404` pode ser usado em recursos fora do escopo.
- `FINANCE` não gere utilizadores, clientes, stock nem WhatsApp.
- `WAREHOUSE` não acede a financeiro nem WhatsApp.

## 3. Regras de aprovação

| Ação | Quem pode pedir | Quem aprova | Regra |
|---|---|---|---|
| Dano de garrafão (`DANIFICADO`) | COURIER, WAREHOUSE, MANAGER | MANAGER ou ADMIN | Pedido cria evento `BOTTLE_DAMAGE_REPORTED`; aprovação cria movimento de ajuste/estado. Sem aprovação não altera saldo operacional. |
| Perda/extravio (`EXTRAVIADO`) | COURIER, WAREHOUSE, MANAGER | ADMIN ou MANAGER | Evento `BOTTLE_LOSS_REPORTED` + aprovação `BOTTLE_LOST_CONFIRMED`; exige motivo e responsável. |
| Ajuste de stock | WAREHOUSE, MANAGER | ADMIN ou MANAGER (pode ser o próprio MANAGER com motivo obrigatório) | `POST /bottles/adjustments` exige `reason`; gera `STOCK_ADJUSTMENT`. |
| Estorno financeiro | FINANCE/MANAGER podem solicitar | ADMIN ou MANAGER | `POST /finance/movements/{id}/reverse` exige `reason`; cria movimento inverso; nunca apaga original. |
| Estorno de pagamento de conta a pagar | FINANCE/MANAGER | ADMIN ou MANAGER | Estorno reabre ocorrência (`PAGA`/parcial → `VENCIDA` ou `PENDENTE` conforme datas) e regista auditoria. |
| Cancelamento de conta a pagar/ocorrência | MANAGER | MANAGER ou ADMIN | Exige motivo; não apaga histórico. |
| Fusão de clientes | — | ADMIN | Obrigatório motivo e lista de duplicados; evento `CLIENT_MERGED`. |
| Ativação de cliente | MANAGER/ADMIN | MANAGER ou ADMIN | Entregador não ativa. |
| Troca de dispositivo de entregador | COURIER solicita | ADMIN ou MANAGER | Desvincula anterior, vincula novo; registo em `auth_audit`. |
| Envio de campanha WhatsApp | MANAGER cria | ADMIN confirma envio final | Campanha só envia a opt-in marketing válido. |

Todas as aprovações geram evento operacional com `actor_id`, `reason`, `causation_id` (quando aplicável) e `occurred_at/received_at`.

## 4. Validação de webhook WhatsApp

Endpoint: `POST /api/v1/whatsapp/webhook` (público).

Controlos obrigatórios:
1. **Verificação de desafio (GET):** validar `hub.verify_token` contra segredo configurado; responder apenas o `hub.challenge` como texto quando válido.
2. **Assinatura (POST):** validar `X-Hub-Signature-256` com HMAC SHA-256 do corpo bruto usando `WHATSAPP_APP_SECRET`. Comparação em tempo constante.
3. **Idempotência:** ignorar `wa_message_id` já processado (unique/index).
4. **Resposta rápida:** devolver `200` após validação/persistência mínima; processamento assíncrono interno.
5. **Payload bruto:** guardar JSON bruto para auditoria/reprocessamento.
6. **Tamanho:** limitar corpo (ex. 1 MB) e rejeitar tipos inesperados.
7. **Origem:** não confiar em IP como única prova; assinatura é o controlo principal. IP allowlist opcional.
8. **Segredos:** `verify_token` e `app_secret` em variáveis de ambiente/secret store.

## 5. Segredos e configuração

| Segredo | Onde | Regra |
|---|---|---|
| `JOLAJU_JWT_SECRET` | env/secret | mínimo 32 chars; rotação com janela de refresh tokens ativos |
| `JOLAJU_DB_PASSWORD` | env/secret | nunca no código/repo |
| `JOLAJU_REDIS_PASSWORD` | env/secret | obrigatório em produção |
| `JOLAJU_ADMIN_PASSWORD` | env/secret | apenas bootstrap inicial |
| `WHATSAPP_APP_SECRET` | env/secret | valida assinatura webhook |
| `WHATSAPP_VERIFY_TOKEN` | env/secret | verificação webhook |
| `WHATSAPP_ACCESS_TOKEN` | env/secret | envio API Meta; nunca expor a clientes |
| Chaves de encriptação SQLite | dispositivo/MDM/config segura | não hardcoded |

Regras:
- `.env` nunca comitado (já ignorado).
- Logs não podem conter passwords, tokens, segredos, payloads brutos com dados sensíveis desnecessários.
- `Authorization` e `X-Hub-Signature-256` não são logados.
- Rotação de segredo JWT invalida access tokens no máximo após TTL; refresh tokens podem ser revogados em massa.

## 6. Rate limiting com Redis

Implementar com filtro/interceptor Spring + Redis (token bucket ou contador com janela).

| Escopo | Chave Redis | Limite sugerido | Resposta |
|---|---|---:|---|
| Login por IP | `rl:login:ip:{ip}` | 10 / 5 min | `429 RATE_LIMITED` |
| Login por username | `rl:login:user:{username}` | 5 / 5 min | `429 RATE_LIMITED` |
| Refresh por IP | `rl:refresh:ip:{ip}` | 30 / 5 min | 429 |
| Sync push por dispositivo | `rl:sync:push:{deviceId}` | 60 / min | 429 |
| Sync pull por dispositivo | `rl:sync:pull:{deviceId}` | 120 / min | 429 |
| Escritas API por utilizador | `rl:write:user:{userId}` | 300 / min | 429 |
| WhatsApp webhook | `rl:wa:webhook:{ip}` | 300 / min | 429/200 conforme caso |
| Exportações por utilizador | `rl:export:user:{userId}` | 20 / 10 min | 429 |

Cabeçalhos de resposta: `Retry-After` quando aplicável. Falha do Redis em rate limit: modo degradado configurável (fail-closed para login, fail-open com log para leituras não sensíveis).

## 7. Auditoria

### O que auditar
- Autenticação: sucesso/falha, refresh, logout, reset password.
- Escritas de negócio: criar/editar/cancelar/estado em clientes, encomendas, entregas, garrafões, movimentos financeiros, contas a pagar.
- Ações sensíveis: estornos, ajustes, danos/perdas, fusões, desvinculação de dispositivo, exportações, envio de campanhas, opt-in/opt-out.
- Sync: lotes recebidos, eventos rejeitados/conflitos, device mismatch.
- WhatsApp: mensagens recebidas/enviadas/falhadas, alterações de template/campanha.

### Onde auditar
- `operational_events`: fonte principal de auditoria de negócio (imutável).
- `auth_audit`: eventos de autenticação.
- `sync_event_results`/logs: resultados técnicos de sincronização.
- Logs estruturados da aplicação: contexto técnico (`requestId`, `eventId`, `actorId`, `deviceId`).

### Requisitos
- Sem UPDATE/DELETE aplicacional em tabelas imutáveis.
- Consultas de auditoria por período, ator, entidade, tipo e resultado.
- Exportações registam ator, filtros e timestamp.
- Retenção mínima conforme decisão de negócio (recomendação: eventos/movimentos 5 anos).
