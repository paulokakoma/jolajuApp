# Decisões em aberto

**Versão:** 0.1  
**Estado:** para validação do negócio  
**Legenda:** **Proposta** = recomendação técnica; **Fechada** = validada.

## 1. Decisões já fechadas

| ID | Decisão | Estado |
|---|---|---|
| S1 | Backend em Spring Boot / Java 21 | Fechada |
| S2 | PostgreSQL como base central | Fechada |
| S3 | SQLite como base local dos clientes | Fechada |
| S4 | Redis para cache/coordenação | Fechada |
| S5 | Empacotamento com Docker | Fechada |
| S6 | Clientes: Windows Gestão, Android Gestão e Android Entregador, como aplicações separadas | Fechada |
| S7 | Histórico imutável por eventos | Fechada |
| S8 | Garrafões controlados por movimentos, com saldos derivados | Fechada |
| S9 | Porta-a-porta não cria encomenda automaticamente | Fechada |
| S10 | WhatsApp com receção e envio, não apenas notificações | Fechada |
| S11 | Windows Gestão em Flutter Windows | Fechada |
| S12 | Android Gestão é app separada do Android Entregador | Fechada |
| S13 | Windows Gestão funciona offline com SQLite e sincroniza quando há ligação | Fechada |
| S14 | Não existe módulo de Caixa | Fechada |
| S15 | Não existe faturação | Fechada |
| S16 | Financeiro regista apenas entradas e saídas | Fechada |
| S17 | Sem saldo devedor nem contas correntes de clientes | Fechada |
| S18 | Contas a pagar registadas uma única vez, com alerta num dia definido pelo gestor | Fechada |
| S19 | Contas fixas podem ser recorrentes; cada pagamento gera uma saída | Fechada |
| S20 | Contas a pagar são obrigações da empresa, não dívidas de clientes | Fechada |
| S21 | O saldo acumulado usa apenas entradas e saídas efetivas | Fechada |
| S22 | Criar uma conta a pagar não altera o saldo; só o pagamento gera saída | Fechada |

> **Nota de terminologia:** “Caixa de Entrada” é a inbox da Central de Comunicação; **não** é o módulo financeiro de caixa, que não existe.

## 2. Decisões prioritárias

### 2.1 Âmbito e contradições

| ID | Questão | Proposta | Impacto |
|---|---|---|---|
| A2 | Sem módulo de compras, como entram garrafões/água no stock? | Registar **entradas de stock** com origem manual: produção própria, aquisição, devolução, ajuste. Sem gestão de fornecedores. | Modelo de stock e eventos de entrada. |
| A4 | A entrega parcial mantém “uma encomenda, uma entrega”? | A entrega parcial fecha a encomenda como **parcial** e gera uma **nova encomenda ligada** para o remanescente. | Modelo de encomenda/entrega e histórico. |
| A5 | A empresa reenche garrafões ou compra já cheios? | Suportar ambos: evento `BOTTLE_REFILLED` (vazio → cheio) e entrada de stock de cheios. | Estado dos garrafões e stock. |

### 2.2 Clientes e aplicações

| ID | Questão | Proposta | Impacto |
|---|---|---|---|
| B4 | Onde corre a produção? | VPS/cloud com Docker; PostgreSQL gerido ou contentor com backup externo. | Custo, operação, TLS, WhatsApp webhook. |
| B5 | Encriptar o SQLite local? | **Sim**, sobretudo por conter dados de clientes e pagamentos. | SQLCipher, gestão de chaves, desempenho. |
| B6 | O Android Gestão também funciona offline? | **Sim, offline-first**, usando o mesmo modelo de outbox do Windows e do Entregador. | Consistência e complexidade de sincronização. |
| B7 | Como resolver conflitos de edição entre gestores? | Versão otimista no servidor; em conflito, mostrar comparação e exigir revisão manual. | Evita perda silenciosa de dados. |

### 2.3 Sincronização e segurança

| ID | Questão | Proposta | Impacto |
|---|---|---|---|
| C1 | Login offline no Windows e Android Entregador? | Permitir login por biometria/PIN para sessão previamente autenticada, com validade limitada. | Segurança e operação sem rede. |
| C2 | Um entregador pode usar vários dispositivos? | **Não** por omissão; troca de dispositivo exige desvinculação pelo administrador. | Evita conflitos de posse de garrafões. |
| C3 | Tolerância ao desvio de relógio | Sinalizar desvios acima de 5 minutos; usar sempre a hora do servidor para auditoria. | Qualidade do histórico. |
| C4 | Retenção de eventos e conversas | Eventos e movimentos: mínimo 5 anos. Conversas: definir prazo e política de privacidade. | Armazenamento e conformidade. |

### 2.4 Garrafões

| ID | Questão | Proposta | Impacto |
|---|---|---|---|
| D1 | O código individual do garrafão é obrigatório? | **Sim** para garrafões da empresa. Garrafão sem código gera código provisório e ocorrência. | Rastreabilidade real. |
| D2 | Os garrafões são da empresa ou do cliente? | Garrafões **retornáveis da empresa**; o cliente tem a sua guarda, mas a propriedade mantém-se. | Modelo de posse e devolução. |
| D3 | Quem aprova dano/perda? | Entregador reporta; administrador confirma o ajuste. O garrafão fica em `DANIFICADO`/`EXTRAVIADO` com auditoria. | Saldos e responsabilização. |
| D4 | Existem vários tipos/tamanhos? | Suportar tipo/tamanho desde o modelo, mesmo que só exista um no início. | Produto, stock e preços. |

### 2.5 Porta-a-porta

| ID | Questão | Proposta | Impacto |
|---|---|---|---|
| E1 | Quem ativa um cliente (prospecto → ativo)? | Entregador pode criar prospecto/interessado; **administrador** ativa o cliente. | Permissões e qualidade de dados. |
| E2 | Cadastros feitos offline fora da janela do modo porta-a-porta | Aceitar e marcar para revisão; não perder o trabalho de campo. | Sincronização e auditoria. |
| E3 | Duplicados detetados no sync | Fundir no cliente existente, preservando evidências e notificando o administrador. | Evita carteira duplicada. |
| E4 | Telefone partilhado por várias pessoas | Telefone único por omissão; permitir “agregado familiar” com justificação. | Identificação no WhatsApp. |
| E5 | Consentimento para WhatsApp no cadastro | Recolher opt-in operacional e opt-in de marketing separadamente. | Conformidade e campanhas. |

### 2.6 WhatsApp

| ID | Questão | Proposta | Impacto |
|---|---|---|---|
| F1 | Cloud API direta da Meta ou BSP? | **Cloud API direta** para controlo e custo; BSP se for necessário suporte/onboarding. | Integração, contratos, custos. |
| F2 | Um ou vários números de WhatsApp? | Começar com **um número**; modelo preparado para vários. | Atendimento e campanhas. |
| F3 | Nível de automação das mensagens recebidas | V1: respostas automáticas apenas informativas; pedidos, cancelamentos e remarcações geram **rascunho/ação pendente** para confirmação humana. | Evita encomendas erradas. |
| F4 | Onde guardar media do WhatsApp? | Volume Docker com backup; migrar para S3/MinIO se o volume crescer. | Armazenamento e custos. |
| F5 | Quem atende a Central de Comunicação? | Perfis de atendimento com fila, atribuição e SLA a definir. | Processo operacional. |
| F6 | Modelos de mensagem | Catálogo versionado, com estado de aprovação da Meta e variáveis validadas. | Notificações e campanhas. |

### 2.7 Financeiro

| ID | Questão | Proposta | Impacto |
|---|---|---|---|
| G1 | Que dados mínimos tem um movimento financeiro? | Data, tipo (entrada/saída), valor, categoria, descrição, responsável e forma de pagamento/referência opcional. | Ecrã simples de entradas e saídas. |
| G2 | Que categorias existem? | Entradas: venda de água, pagamento de cliente, outros. Saídas: combustível, manutenção, salários, água/stock, rendas, outros. Parametrizável. | Relatórios e dashboard. |
| G3 | Quem registra entradas e saídas? | Entregador registra pagamentos recebidos; financeiro/gestor registra o resto. Tudo com auditoria. | Permissões. |
| G4 | O movimento financeiro fica ligado à encomenda/cliente? | Ligação **opcional** para rastreabilidade; não é fatura nem conta corrente. | Histórico e relatórios. |
| G5 | Pagamentos parciais de contas a pagar? | **Sim**, com múltiplas saídas ligadas à mesma ocorrência e saldo em falta visível. | Estados da ocorrência e reconciliação. |
| G6 | Que recorrências são suportadas? | Mensal, trimestral, semestral e anual; contas pontuais separadas. | Geração de ocorrências. |
| G7 | Onde aparece o alerta? | V1: aplicação Windows e dashboard. WhatsApp interno fica para fase posterior. | Implementação dos alertas. |
| G8 | Quem recebe e quem paga? | O gestor responsável recebe; financeiro/gestor paga; administrador vê tudo. | Permissões. |
| G9 | Anexar comprovativos? | Sim, opcional, com retenção definida. | Armazenamento e auditoria. |
| G10 | Contas variáveis? | Valor previsto separado do valor confirmado no pagamento; a diferença fica registada. | Modelo da ocorrência. |
| G11 | Contas vencidas continuam a alertar? | Sim, com prioridade e frequência configurável, até pagamento ou cancelamento justificado. | Dashboard e notificações. |

### 2.8 Modelação

| ID | Questão | Proposta | Impacto |
|---|---|---|---|
| H1 | Identificadores | UUID para entidades; códigos legíveis separados (cliente, encomenda, garrafão). | API e sincronização. |
| H2 | Terminologia na UI | Uniformizar **garrafão**; remover “galão” da interface. | Consistência. |
| H3 | Entrega parcial e remanescente | Nova encomenda ligada à original, com motivo e rastreabilidade. | Histórico e relatórios. |
| H4 | Fuso horário | Guardar UTC; apresentar `Africa/Luanda`. | Relatórios e auditoria. |

## 3. Ordem de fecho recomendada

1. A2, A4–A5 (âmbito restante).
2. B4–B7 (implantação, offline e conflitos).
3. D1–D4 (garrafões).
4. E1–E5 (porta-a-porta).
5. F1–F6 (WhatsApp).
6. G1–G11 (financeiro e contas a pagar).
7. C1–C4 e H1–H4 (técnicas).

Depois destas decisões, avançamos para o modelo de domínio, esquema PostgreSQL, contratos OpenAPI e plano de migração do Android.
