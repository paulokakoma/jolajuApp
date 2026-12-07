# Stack tecnológica e implantação

**Versão:** 0.1  
**Estado:** decisões base fornecidas pelo negócio; pontos em aberto no fim  
**Relacionado:** [Arquitetura transversal](00-arquitetura-transversal.md)

## 1. Decisões fornecidas

| Componente | Tecnologia | Papel |
|---|---|---|
| API central | **Spring Boot / Java 21** | Regras de negócio, autenticação, sincronização, integrações |
| Base de dados central | **PostgreSQL** | Fonte de verdade do negócio |
| Base de dados local | **SQLite** | Armazenamento offline/cache dentro dos clientes |
| Cache | **Redis** | Cache, sessões, idempotência, *rate limiting* e coordenação |
| Empacotamento | **Docker** | API, PostgreSQL, Redis e serviços de apoio |
| Gestão desktop | **Windows — Flutter** | Centro administrativo, financeiro, comercial e operacional; offline-first |
| Gestão móvel | **Android — Flutter** | App separada de gestão, com cache local |
| Operações de rua | **Android — Flutter Entregador** | Entregas, recolhas, pagamentos, ocorrências e cadastro porta-a-porta |

> **Decisões fechadas:** existem **três clientes** — Windows Gestão (Flutter), Android Gestão (app separada) e Android Entregador. O Windows funciona offline com SQLite e sincroniza quando há ligação.

> **Âmbito financeiro:** não existe módulo **Caixa** nem **faturação**. O Financeiro registra apenas entradas e saídas efetivas. “Caixa de Entrada” refere-se apenas à Central de Comunicação.

## 2. Visão de componentes

```text
Windows Gestão ─┐
Android Gestão ─┼── HTTPS/JSON ──► API Spring ──► PostgreSQL
Android Entregador ─┘                 │
                                      ├──► Redis
                                      │
                                      └──► WhatsApp Business API
```

Cada cliente tem o seu próprio SQLite local. Não existe sincronização direta SQLite ↔ SQLite; tudo passa pela API e pelo PostgreSQL.

## 3. Responsabilidades

### 3.1 API Spring

Monólito modular, com módulos internos bem separados:

- autenticação e utilizadores;
- clientes e porta-a-porta;
- encomendas;
- entregas e entregadores;
- garrafões e stock;
- financeiro: entradas, saídas, contas a pagar e alertas (sem faturação e sem módulo de caixa);
- central de comunicação;
- relatórios;
- configurações e auditoria.

Recomendações:

- Java 21, Spring Boot 4.x.
- API REST versionada em `/api/v1`.
- OpenAPI como contrato.
- Flyway para migrações.
- Bean Validation para contratos de entrada.
- Spring Security com JWT curto + refresh token.
- Um único deploy inicial; sem microserviços.
- *Transactional outbox* no PostgreSQL para processamento assíncrono fiável.

### 3.2 PostgreSQL

- Fonte de verdade de clientes, encomendas, entregas, eventos, movimentos, pagamentos e conversas.
- Tabelas de eventos e movimentos com permissões de `INSERT`/`SELECT`; sem `UPDATE`/`DELETE` para o utilizador da aplicação.
- Projeções de estado atual atualizadas na mesma transação dos eventos.
- Índices por cliente, entregador, data e estado.
- Backup diário com teste de restauro.
- Migrações versionadas (Flyway).

### 3.3 SQLite

- Base local de cada dispositivo.
- No Android Entregador: dados de trabalho, projeções locais e `outbox`.
- No Windows Gestão: base local de trabalho com projeções, cache e `outbox`, porque a aplicação funciona offline.
- No Android Gestão: cache local; política offline a decidir.
- Não é fonte de verdade.
- Não é sincronizado entre dispositivos.
- Deve ter migrações locais e política de limpeza de dados antigos.
- Encriptação local (SQLCipher ou equivalente) a decidir, sobretudo para dados de clientes.

### 3.4 Redis

Usos recomendados:

- cache de leitura de configurações e catálogos;
- sessões/revogação de tokens;
- *rate limiting* por utilizador, dispositivo e IP;
- chaves de idempotência de curta duração;
- contadores e presença na Central de Comunicação;
- pub/sub para notificações em tempo real na Central de Comunicação.

**Não usar Redis** como única persistência de eventos, pagamentos, conversas ou filas críticas. A outbox transacional no PostgreSQL garante que nada se perde se o Redis falhar.

### 3.5 WhatsApp

- Integração com a WhatsApp Business Platform (Cloud API da Meta ou BSP, a decidir).
- Webhook público em HTTPS recebido pela API Spring.
- Validação de assinatura, resposta rápida `200` e processamento assíncrono.
- Persistência da mensagem bruta e normalizada no PostgreSQL.
- Idempotência por `wa_message_id`.
- Envio de respostas e modelos pela API.
- Armazenamento de media (imagem/áudio/documento) em volume ou *object storage* a decidir.

### 3.6 Clientes

| Cliente | Modo principal | Offline | Observações |
|---|---|---|---|
| Windows Gestão | Offline-first | Obrigatório | SQLite local, outbox, sincronização, tabelas, relatórios, Central de Comunicação |
| Android Gestão | Online com cache | Parcial | App separada; consulta e operações de gestão; offline a decidir |
| Android Entregador | Offline-first | Obrigatório | Outbox, SQLite, sincronização, biometria |

### 3.7 Sincronização offline da gestão

O Windows Gestão não é apenas um leitor de dados: pode criar e alterar clientes, encomendas, entregas, stock, pagamentos e despesas sem rede.

Regras:

- Toda a operação de escrita é gravada no SQLite local e na `outbox` na mesma transação.
- A operação só é considerada confirmada para o utilizador depois de `ACCEPTED` ou `DUPLICATE` pelo servidor.
- O servidor mantém a autoridade final e valida contra o estado atual.
- O login offline usa credencial previamente validada, guardada de forma segura, com expiração e permissões em cache.
- Operações que dependem de estado global (ex.: stock, posse de garrafões, pagamentos) podem ser rejeitadas se o estado central já não o permitir.
- Edições concorrentes de dados mestres usam versão otimista e podem gerar conflito para revisão.
- A Central de Comunicação exige ligação para enviar/receber WhatsApp em tempo real; offline mostra histórico em cache e coloca envios em fila.
- Relatórios que precisam de dados globais são calculados no servidor; offline mostram a última cópia sincronizada, claramente identificada como desatualizada.

## 4. Implantação com Docker

Serviços mínimos:

```text
docker compose
├── api            (Spring Boot)
├── postgres       (PostgreSQL + volume)
├── redis          (Redis + volume opcional)
└── proxy          (TLS / reverse proxy)
```

Requisitos:

- `healthcheck` em todos os serviços.
- Volumes persistentes para PostgreSQL e para media do WhatsApp.
- Rede interna; apenas o proxy expõe portas públicas.
- Segredos por variáveis de ambiente ou *secrets*, nunca no repositório.
- Migrações executadas no arranque controlado ou em passo próprio.
- Logs estruturados e retenção definida.
- Backups fora do contentor.
- Ambiente de desenvolvimento com `docker compose`; produção a decidir (VPS, cloud ou on-premise).

## 5. Ambientes

| Ambiente | Objetivo | Dados |
|---|---|---|
| Desenvolvimento | Programação local | Dados fictícios |
| Teste/Staging | Validação e integração WhatsApp | Dados anonimizados |
| Produção | Operação real | Dados reais, backups e auditoria |

## 6. Segurança

- HTTPS obrigatório em todos os clientes.
- JWT de acesso curto + refresh token revogável.
- Perfis e permissões (RBAC): administrador, gestor, financeiro, armazém, entregador.
- Hash de passwords com Argon2id ou bcrypt.
- *Device binding* por entregador.
- Auditoria de acessos e operações sensíveis.
- Minimização de dados pessoais e consentimento para marketing.
- Segredos fora do código.
- Backups encriptados.

## 7. Migrações e dados

- PostgreSQL: Flyway.
- SQLite: migrações locais versionadas.
- Dados iniciais: utilizadores, produtos/preços, zonas/quadras, configurações.
- Dados de teste: *seed* separado, nunca em produção.
- Política de retenção de eventos, conversas e media a definir.

## 8. Empacotamento dos clientes

- **Android Entregador:** APK para testes e AAB para distribuição.
- **Android Gestão:** app separada; APK/AAB.
- **Windows:** instalador (MSIX ou Inno Setup) e atualizações versionadas.
- **API:** imagem Docker publicada com tag de versão e *digest*.

## 9. Comunicação em tempo real

Para a Central de Comunicação e avisos de gestão:

- WebSocket/SSE entre API e clientes de gestão;
- Redis pub/sub para distribuir eventos entre instâncias da API;
- *fallback* por polling se a ligação em tempo real falhar.

## 10. Pontos em aberto desta stack

1. **Android Gestão offline:** mantém-se online com cache ou passa a offline-first como o Windows? (Recomendado: offline-first.)
2. **Conflitos de gestão:** quando dois gestores editam o mesmo cliente/stock, prevalece a última escrita, a versão do servidor ou revisão manual? (Recomendado: versão otimista + revisão manual em conflito.)
3. **Destino de produção:** VPS, cloud ou servidor próprio?
4. **Media WhatsApp:** volume Docker, MinIO/S3 ou outro *object storage*?
5. **Encriptação SQLite:** necessária desde o início ou fase posterior?
6. **Redis:** apenas cache ou também sessões, *rate limiting* e pub/sub? (Recomendado: todos.)
7. **WhatsApp:** Cloud API direta da Meta ou BSP?
8. **Contas a pagar:** pagamentos parciais são permitidos? (Recomendado: sim, com saldo em falta visível.)
