# Arquitetura transversal

**Versão:** 0.1  
**Estado:** proposta para validação  
**Relacionado:** [Stack tecnológica](04-stack-tecnologica.md)

## 1. Visão geral

O sistema tem três clientes e um núcleo central:

```text
┌─────────────────────┐   ┌─────────────────────┐   ┌─────────────────────┐
│ Windows — Gestão    │   │ Android — Gestão    │   │ Android — Entregador│
│ Flutter + SQLite    │   │ Flutter + cache     │   │ Flutter + SQLite    │
│ offline-first       │   │                     │   │ offline-first       │
└──────────┬──────────┘   └──────────┬──────────┘   └──────────┬──────────┘
           │ HTTPS/JSON              │ HTTPS/JSON              │ HTTPS/JSON
           └─────────────────────────┼─────────────────────────┘
                                     ▼
                        ┌─────────────────────────┐
                        │ API Central — Spring    │
                        │ Monólito modular        │
                        └───────┬─────────┬───────┘
                                │         │
                     ┌──────────▼──┐   ┌──▼──────────┐
                     │ PostgreSQL  │   │ Redis       │
                     │ fonte de    │   │ cache,      │
                     │ verdade     │   │ sessões,    │
                     └─────────────┘   │ idempotência│
                                       └─────────────┘
                                │
                     ┌──────────▼──────────────┐
                     │ WhatsApp Business API   │
                     │ webhooks + envio        │
                     └─────────────────────────┘

SQLite existe dentro dos clientes que funcionam offline (Windows Gestão e
Android Entregador) e como cache no Android Gestão. Nunca é sincronizado
diretamente entre dispositivos.
```

**PostgreSQL** é a única fonte de verdade do negócio. **SQLite** é armazenamento local/offline. **Redis** é apoio de desempenho e coordenação, nunca fonte de verdade.

## 2. Princípios

1. **A operação é um facto.** Tudo o que o entregador confirma gera um evento imutável.
2. **O saldo é uma consequência.** Saldos de garrafões são projeções dos movimentos, não campos editáveis.
3. **Offline não é exceção.** O Windows Gestão e o Android Entregador funcionam sem rede e sincronizam depois, sem duplicar operações.
4. **O servidor valida, o cliente antecipa.** A app valida localmente para dar feedback rápido; a API valida novamente e é a autoridade final.
5. **Nada desaparece.** Correções são feitas por estorno, ajuste ou novo evento; não por alteração silenciosa.
6. **Cada operação é rastreável.** Quem, em que dispositivo, quando, sobre que entidade e com que resultado.
7. **O núcleo é um monólito modular.** Começamos com um único backend Spring organizado por módulos, não por microserviços. A separação lógica permite extrair serviços mais tarde se necessário.

## 3. Dois registos imutáveis

### 3.1 Registo de eventos operacionais

Representa **o que aconteceu**: entrega, recolha, pagamento, remarcação, cancelamento, ocorrência, acerto de stock, etc.

- Uma operação confirmada = um evento.
- Eventos não são editados nem apagados.
- Cada evento tem `event_id` único e `idempotency_key`.
- O histórico do entregador é a leitura cronológica destes eventos.

### 3.2 Registo de movimentos de garrafões

Representa **o percurso físico de cada garrafão**: de que estado/origem para que estado/destino.

- Um evento pode gerar um ou vários movimentos (um por garrafão).
- Cada movimento tem origem, destino, garrafão, evento, ator e data/hora.
- O estado atual de cada garrafão é uma projeção do último movimento.
- Os saldos por estado e por detentor são contagens da projeção.

Exemplo: uma entrega de 2 garrafões cheios com recolha de 1 vazio gera:

- 1 evento `DELIVERY_COMPLETED`;
- 1 evento `BOTTLE_EMPTY_COLLECTED` (se a recolha for registada separadamente);
- 2 movimentos `ENTREGADOR_CHEIO → CLIENTE_CHEIO`;
- 1 movimento `CLIENTE_VAZIO → ENTREGADOR_VAZIO`.

## 4. Envelope de evento

Todos os eventos usam a mesma estrutura mínima.

| Campo | Obrigatório | Descrição |
|---|---|---|
| `event_id` | Sim | UUID gerado no cliente; chave de idempotência |
| `event_type` | Sim | Ex.: `DELIVERY_COMPLETED` |
| `schema_version` | Sim | Versão do contrato do evento |
| `occurred_at` | Sim | Data/hora do dispositivo, em UTC |
| `received_at` | Servidor | Data/hora de receção no servidor |
| `server_sequence` | Servidor | Sequência global monotónica |
| `actor_id` | Sim | Utilizador que executou a operação |
| `actor_role` | Sim | Perfil no momento da operação |
| `device_id` | Sim | Dispositivo físico |
| `app_version` | Sim | Versão da app |
| `courier_id` | Quando aplicável | Entregador responsável |
| `aggregate_type` | Sim | Cliente, encomenda, entrega, garrafão, stock, pagamento… |
| `aggregate_id` | Sim | Identificador da entidade principal |
| `correlation_id` | Recomendado | Liga operações da mesma ação (ex.: entrega + recolha + pagamento) |
| `causation_id` | Opcional | Evento que originou este |
| `idempotency_key` | Sim | Evita duplicação em retransmissões |
| `payload` | Sim | Dados específicos do tipo de evento |
| `sync_status` | Cliente | `PENDENTE`, `ENVIADO`, `ACEITE`, `DUPLICADO`, `REJEITADO` |

O evento representa uma operação **aceite**. Tentativas falhadas ficam num registo separado de tentativas/auditoria, para não contaminar o livro de negócio.

## 5. Sincronização

### 5.1 Fila local (outbox)

Cada cliente com modo offline (Windows Gestão e Android Entregador; Android Gestão se adotar o mesmo modelo) mantém uma tabela `outbox` em SQLite:

- `local_sequence` — ordem local das operações;
- `event_id` — UUID;
- `payload` — evento completo;
- `status` — pendente, enviado, aceite, duplicado, rejeitado;
- `attempts` e `last_error`;
- `created_at`.

A operação é gravada primeiro no SQLite e na outbox, na mesma transação. A UI só considera a operação confirmada localmente depois disso.

### 5.2 Protocolo

1. `POST /api/v1/sync/push` — envia um lote de eventos por ordem de `local_sequence`.
2. A API valida, aplica e devolve o resultado de **cada** evento.
3. `GET /api/v1/sync/pull?cursor=…` — obtém alterações de dados mestres, configurações e estado das operações.
4. O cursor é guardado localmente; não se usa a hora do dispositivo como cursor.

Resultados possíveis por evento:

| Resultado | Significado |
|---|---|
| `ACCEPTED` | Evento aplicado |
| `DUPLICATE` | Já existia; devolver o resultado original |
| `REJECTED` | Inválido; devolver código e motivo |
| `CONFLICT` | Necessita resolução (ex.: duplicado de cliente) |

### 5.3 Idempotência e duplicação

- `event_id` e `idempotency_key` têm restrição de unicidade no PostgreSQL.
- Reenviar o mesmo evento devolve o resultado anterior, sem criar novo movimento.
- O cliente não apaga a outbox enquanto não receber `ACCEPTED` ou `DUPLICATE`.
- Webhooks do WhatsApp usam o mesmo princípio com o `wa_message_id`.

### 5.4 Ordem e conflitos

- Eventos do mesmo dispositivo são aplicados pela ordem de `local_sequence`.
- Eventos de garrafões são validados contra o estado atual: não se entrega um garrafão que não está em posse do entregador.
- Se um evento dependente falhar, os seguintes que dependam dele são rejeitados com erro explícito.
- Dois dispositivos para o mesmo entregador são evitados por *device binding*; se acontecer, o servidor sinaliza para revisão.
- Dados mestres (ex.: cliente) usam versão otimista. Edições concorrentes são sinalizadas, não sobrescritas em silêncio.
- Cadastros porta-a-porta duplicados não são rejeitados: são marcados e fundidos com revisão.
- No Windows Gestão, operações feitas offline são sincronizadas pela ordem de receção e validadas contra o estado central.
- Se dois gestores alterarem o mesmo cliente, o conflito é apresentado para revisão com comparação de valores; nenhuma alteração é perdida em silêncio.
- Operações que dependem de saldo global (stock, pagamentos, posse de garrafões) podem ser rejeitadas; o cliente mostra o motivo e permite corrigir ou compensar.
- A sincronização é incremental; nunca se substitui uma lista completa de dados por uma cópia remota.

### 5.5 Relógio

- `occurred_at` vem do dispositivo e pode ter desvio.
- `received_at` e `server_sequence` são sempre do servidor.
- Desvios superiores a um limite configurável são sinalizados na auditoria.

## 6. Rastreabilidade

Para cada operação, o sistema deve conseguir responder:

- **Quem** executou (utilizador e perfil).
- **Em que dispositivo** e versão da app.
- **Quando** (hora do dispositivo e hora do servidor).
- **Sobre o quê** (cliente, encomenda, entrega, garrafão, stock).
- **Qual foi o resultado** (aceite, duplicado, rejeitado, conflito).
- **Qual foi a correção**, se houve (evento de estorno/ajuste relacionado).

## 7. Correções e estornos

- Não se faz `UPDATE` nem `DELETE` em eventos ou movimentos confirmados.
- Uma correção gera um novo evento, por exemplo:
  - `BOTTLE_MOVEMENT_REVERSED`;
  - `STOCK_ADJUSTMENT`;
  - `DELIVERY_CORRECTED`;
  - `CLIENT_MERGED`.
- O evento de correção referencia o evento original (`causation_id`) e exige justificação.
- Permissões de correção são restritas a administradores/gestores.
- Dados mestres podem ser desativados (soft delete) com auditoria, mas o histórico permanece.

## 8. Projeções e reconciliação

- As tabelas de estado atual (saldos, estado dos garrafões, estado das entregas) são **projeções**.
- A projeção é atualizada na mesma transação do evento.
- Um processo de reconciliação compara periodicamente:
  - contagens por estado e detentor;
  - soma dos movimentos;
  - saldos das projeções.
- Divergências geram alerta e relatório; não são corrigidas automaticamente sem justificação.

## 9. Responsabilidades de armazenamento

| Dados | PostgreSQL | SQLite local | Redis |
|---|---|---|---|
| Clientes, encomendas, entregas | Fonte de verdade | Cópia de trabalho/offline (Windows e Entregador); cache (Android Gestão) | Cache de leitura |
| Eventos operacionais | Fonte de verdade | Outbox + cópia local | Não |
| Movimentos de garrafões | Fonte de verdade | Projeção local | Não |
| Movimentos financeiros e contas a pagar | Fonte de verdade | Cópia de trabalho/offline | Cache curto |
| Saldos e estados atuais | Projeção central | Projeção local | Cache curto |
| Sessões e tokens | Metadados | Token local seguro | Sessões/revogação |
| Configurações | Fonte de verdade | Cópia local | Cache |
| Conversas WhatsApp | Fonte de verdade | Cache no Windows; não no Entregador | Cache/contadores |
| Idempotência de pedidos | Chave persistida | — | Cache rápida |
| Filas de processamento | Outbox transacional | Outbox local | Pub/sub e rate limiting |
| Relatórios | Cálculo central | Última cópia sincronizada | Cache |

**Regra:** Redis pode perder dados sem perda de negócio. Tudo o que é crítico fica no PostgreSQL.

## 10. Impacto no código atual

O projeto Android atual foi desenhado como protótipo offline com um `Delivery` que junta cliente, encomenda e entrega. Para os novos requisitos, é necessário refatorar:

| Atual | Novo |
|---|---|
| `Delivery` único | `Cliente`, `Encomenda`, `Entrega`, `EventoOperacional` |
| `isSynced` booleano | Outbox com estado por operação |
| `saveDeliveries` substitui a lista | Projeções + eventos incrementais |
| `syncWithServer` funde listas | Push/pull com idempotência e cursor |
| `galaoAtual` / `galaoReceber` | Registo de garrafões + movimentos |
| Sem cliente autónomo | Cadastro de cliente e estados |
| Sem pagamentos | Evento de entrada/saída financeira |
| Sem contas a pagar | Obrigações recorrentes com alerta e pagamento auditável |
| Sem entrega parcial | Evento e regra de remanescente |
| Sem ocorrências | Registo de ocorrência |
| `MockRemoteApiService` | Cliente HTTP da API Spring |

Além do Android, o **Windows Gestão** é uma aplicação nova em Flutter, também offline-first, com SQLite, outbox e sincronização. O backend Spring atual é apenas um esqueleto e será desenvolvido por módulos.

A migração do SQLite local deve subir a versão da base e preservar os dados existentes ou fazer uma migração explícita.

## 11. Requisitos não funcionais

- **Disponibilidade:** Windows Gestão e Android Entregador continuam a operar sem API; Android Gestão opera com cache.
- **Segurança:** HTTPS obrigatório, JWT curto + refresh, RBAC, hash de passwords, *device binding*.
- **Auditoria:** retenção mínima a definir; eventos e movimentos não podem ser alterados pela aplicação.
- **Desempenho:** sincronização de um dia típico em poucos segundos; listas locais instantâneas.
- **Conflitos:** edições concorrentes em dados mestres são apresentadas para revisão; nunca há perda silenciosa.
- **Observabilidade:** logs estruturados, métricas, *health checks*, correlação por `event_id`.
- **Backups:** PostgreSQL com backup diário e teste de restauro; Redis não é backup.
- **Privacidade:** minimização de dados, acesso por perfil, consentimento para marketing.
- **Internacionalização:** português de Angola, moeda AOA, fuso `Africa/Luanda`.
- **Versionamento:** API `/api/v1`, eventos com `schema_version`.

## 12. Decisões relacionadas

Ver [decisoes-abertas.md](decisoes-abertas.md).
