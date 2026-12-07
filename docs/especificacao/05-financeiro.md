# Financeiro — entradas, saídas e contas a pagar

**Versão:** 0.1  
**Estado:** proposta para validação  
**Relacionado:** [Arquitetura transversal](00-arquitetura-transversal.md)

## 1. Objetivo

Registar o dinheiro que **entra** e que **sai**, de forma simples e auditável, e garantir que as obrigações da empresa são pagas a tempo.

O Financeiro **não é contabilidade formal**, não emite faturas e não gere contas correntes de clientes. É um livro de movimentos efetivos, complementado por **contas a pagar** com alertas.

## 2. Âmbito e limites

Incluído:

- entradas de dinheiro;
- saídas de dinheiro;
- categorias configuráveis;
- contas a pagar, únicas ou recorrentes;
- alertas de vencimento definidos pelo gestor;
- pagamento de contas a pagar, que gera saída;
- saldo acumulado mensal;
- relatórios e exportação.

Excluído:

- faturação e documentos fiscais;
- módulo de caixa e fecho de caixa;
- contas correntes de clientes;
- saldo devedor por cliente;
- gestão de fornecedores;
- compras e aprovisionamento;
- integração bancária automática;
- processamento de salários.

### 2.1 Regra central

**Criar uma conta a pagar não é uma saída.** A despesa só existe no Financeiro quando o pagamento é efetuado e gera um movimento de saída.

Assim, o saldo mensal continua a ser:

```text
saldo acumulado = total de entradas efetivas − total de saídas efetivas
```

As contas a pagar são **compromissos**, não movimentos de dinheiro.

## 3. Movimentos financeiros

### 3.1 Tipos

| Tipo | Efeito | Exemplos |
|---|---|---|
| `ENTRADA` | Aumenta o saldo | venda de água, pagamento de cliente, outros recebimentos |
| `SAIDA` | Diminui o saldo | combustível, manutenção, salários, stock, renda, conta a pagar |

### 3.2 Dados mínimos

| Campo | Obrigatório | Descrição |
|---|---|---|
| `movement_id` | Sim | UUID |
| `movement_type` | Sim | `ENTRADA` ou `SAIDA` |
| `amount` | Sim | Valor em AOA, duas casas decimais, maior que zero |
| `occurred_at` | Sim | Data/hora do movimento |
| `category_id` | Sim | Categoria configurável |
| `description` | Sim | Descrição legível |
| `payment_method` | Sim | `DINHEIRO`, `MULTICAIXA`, `TRANSFERENCIA`, `OUTRO` |
| `reference` | Não | Referência de transferência, comprovativo, etc. |
| `responsible_id` | Sim | Quem registou |
| `client_id` | Não | Ligação opcional ao cliente |
| `order_id` / `delivery_id` | Não | Ligação opcional à encomenda/entrega |
| `payable_id` / `payable_occurrence_id` | Não | Ligação à conta a pagar |
| `attachment` | Não | Comprovativo digitalizado |
| `notes` | Não | Observações |
| `device_id` | Sim | Dispositivo de origem |
| `created_offline` | Sim | Se foi criado sem rede |

### 3.3 Regras

1. O valor tem de ser positivo; o tipo define o sinal.
2. Não se edita nem apaga um movimento confirmado.
3. Correções fazem-se por movimento de estorno com justificação.
4. Cada movimento tem autor, dispositivo e data/hora do dispositivo e do servidor.
5. Movimentos ligados a uma conta a pagar não podem ser estornados sem tratar a ocorrência associada.
6. Uma entrada de cliente não é fatura nem quita dívida; é apenas dinheiro recebido.
7. O sistema não calcula “valores por receber” de clientes.

### 3.4 Categorias

Configuráveis pelo administrador.

Entradas sugeridas:

- venda de água;
- pagamento de cliente;
- venda de garrafões;
- outros recebimentos.

Saídas sugeridas:

- água/stock;
- combustível;
- manutenção de veículos;
- salários;
- renda;
- energia/água;
- comunicações;
- contas a pagar;
- outros pagamentos.

Cada categoria pode ser marcada como ativa/inativa. Categorias inativas não aparecem em novos movimentos, mas o histórico mantém-se.

## 4. Contas a pagar

### 4.1 Conceito

Uma conta a pagar representa uma obrigação da empresa:

- registada **uma única vez**;
- pode ser pontual ou recorrente;
- tem um dia de alerta definido pelo gestor;
- tem um vencimento;
- enquanto não for paga, fica pendente ou vencida;
- o pagamento gera uma saída no Financeiro.

Não há módulo de fornecedores. O beneficiário é um campo de texto e, opcionalmente, um contacto.

### 4.2 Tipos de conta

| Tipo | Descrição | Recorrência |
|---|---|---|
| `PONTUAL` | Paga uma vez | Nenhuma |
| `FIXA` | Valor e periodicidade constantes | Mensal, trimestral, semestral ou anual |
| `VARIAVEL` | Valor estimado ou variável | Recorrente, com valor confirmado em cada ocorrência |

### 4.3 Dados da conta

| Campo | Obrigatório | Descrição |
|---|---|---|
| `payable_id` | Sim | UUID |
| `name` | Sim | Nome da conta (ex.: “Renda do armazém”) |
| `payee` | Sim | Beneficiário |
| `category_id` | Sim | Categoria de saída |
| `payable_type` | Sim | `PONTUAL`, `FIXA`, `VARIAVEL` |
| `estimated_amount` | Sim | Valor previsto |
| `amount` | Condicional | Valor fixo, se `FIXA` |
| `due_day` | Sim | Dia de vencimento (1–31) |
| `alert_day` | Sim | Dia do alerta definido pelo gestor (1–31) |
| `alert_days_before` | Não | Alternativa: dias antes do vencimento |
| `recurrence` | Condicional | `MENSAL`, `TRIMESTRAL`, `SEMESTRAL`, `ANUAL`, `NENHUMA` |
| `start_date` | Sim | Primeira ocorrência |
| `end_date` | Não | Limite da recorrência |
| `responsible_id` | Sim | Gestor responsável |
| `notes` | Não | Observações |
| `active` | Sim | Se gera novas ocorrências |

Regras:

- Se `due_day` for 29, 30 ou 31 e o mês não tiver esse dia, usa-se o último dia do mês.
- O gestor pode definir o alerta por **dia do mês** ou por **dias antes do vencimento**; se ambos existirem, prevalece `alert_days_before`.
- O alerta nunca é anterior à criação da conta.
- Uma conta `FIXA` exige valor e recorrência.
- Uma conta `VARIAVEL` pode ter valor estimado e valor confirmado por ocorrência.

### 4.4 Ocorrências

Cada conta recorrente gera **ocorrências** (instâncias) automaticamente:

| Campo | Descrição |
|---|---|
| `occurrence_id` | UUID |
| `payable_id` | Conta de origem |
| `period` | Período (ex.: 2026-12) |
| `due_date` | Data de vencimento |
| `alert_date` | Data do alerta |
| `expected_amount` | Valor previsto |
| `confirmed_amount` | Valor confirmado, se aplicável |
| `status` | Estado da ocorrência |
| `paid_amount` | Valor pago |
| `paid_at` | Data do pagamento |

Estados:

| Estado | Significado |
|---|---|
| `PENDENTE` | Ainda não venceu |
| `A_VENCER` | Alerta ativo; aproxima-se o vencimento |
| `VENCIDA` | Passou o vencimento sem pagamento |
| `PAGA` | Paga total ou parcialmente aceite como concluída |
| `CANCELADA` | Ocorrência cancelada com justificação |

Regras:

1. As ocorrências são geradas pelo servidor, não pelo cliente offline.
2. A edição de uma conta aplica-se às ocorrências futuras, não às passadas nem às pagas.
3. Cancelar uma conta impede novas ocorrências; as existentes mantêm-se.
4. Uma ocorrência vencida continua visível até ser paga ou cancelada.
5. O pagamento pode ser total ou parcial, conforme decisão do negócio.
6. Uma ocorrência paga não é apagada; o histórico permanece.

### 4.5 Alertas

No dia definido, o sistema gera um alerta para o gestor responsável:

- notificação na aplicação Windows;
- destaque no dashboard;
- lista “Contas a pagar — alerta de hoje”;
- indicação de vencimento, valor e beneficiário;
- ação rápida “Registar pagamento”.

Regras:

1. O alerta principal é gerado uma vez no dia definido pelo gestor.
2. Se a ocorrência não for paga, há repetições no vencimento e enquanto estiver vencida, com frequência configurável.
3. O alerta não cria saída financeira.
4. O alerta é visível mesmo depois de lido; “lido” não significa “pago”.
5. O gestor pode silenciar um alerta específico com justificação, sem o apagar.
6. Alertas de contas vencidas têm prioridade sobre contas a vencer.
7. O envio de alertas por WhatsApp interno é opcional e separado do atendimento a clientes.

### 4.6 Pagamento

Ao registar o pagamento:

1. O gestor escolhe a ocorrência.
2. Confirma o valor pago e a data.
3. Escolhe a forma de pagamento e a referência.
4. O sistema cria um movimento `SAIDA` ligado à ocorrência.
5. A ocorrência passa a `PAGA` ou mantém-se `VENCIDA` com valor parcial, conforme regra.
6. O comprovativo pode ser anexado.
7. Tudo fica auditado.

Regras:

- Um pagamento gera sempre uma saída; não existe pagamento “só de registo”.
- Um pagamento não gera fatura.
- O valor pago pode diferir do previsto; a diferença fica registada.
- O estorno de um pagamento reabre a ocorrência e exige justificação.
- Pagamentos parciais são permitidos apenas se o negócio o autorizar (ver decisões).

## 5. Saldos e indicadores

### 5.1 Saldo mensal

```text
entradas do mês − saídas do mês = saldo do mês
saldo acumulado = soma dos saldos mensais
```

- Considera apenas movimentos efetivos.
- Não inclui contas a pagar pendentes.
- É calculado no servidor e apresentado no dashboard.
- Pode ser filtrado por categoria, forma de pagamento e responsável.

### 5.2 Indicadores

- entradas do mês;
- saídas do mês;
- saldo do mês;
- saldo acumulado;
- contas a pagar pendentes;
- contas vencidas;
- total previsto para os próximos 7/30 dias;
- pagamentos por categoria;
- evolução mensal.

### 5.3 Distinção importante

| Conceito | É dinheiro? | Entra no saldo? |
|---|---|---|
| Conta a pagar criada | Não | Não |
| Conta a pagar paga | Sim, saída | Sim |
| Entrada de cliente | Sim | Sim |
| Valor por receber de cliente | Não é gerido | Não |
| Fatura | Não existe | Não |

## 6. Interface

### 6.1 Windows Gestão

- Dashboard financeiro.
- Livro de entradas e saídas com filtros.
- Registo rápido de entrada/saída.
- Lista de contas a pagar.
- Calendário de vencimentos e alertas.
- Ecrã de pagamento.
- Categorias.
- Relatórios e exportação.
- Histórico de alterações e estornos.

### 6.2 Android Gestão

- Consulta de saldos e movimentos.
- Registo de entradas/saídas, se autorizado.
- Consulta de contas a pagar e alertas.
- Sem configuração de recorrências.

### 6.3 Android Entregador

- Registo de pagamentos recebidos, que gera entrada.
- Consulta dos seus recebimentos do dia.
- Sem acesso a despesas, salários ou contas a pagar.
- Sem acesso ao saldo global.

## 7. Offline e sincronização

- Entradas e saídas podem ser registadas offline no Windows e no Android Entregador.
- O movimento é guardado no SQLite e na `outbox` na mesma transação.
- O servidor valida e devolve `ACCEPTED`, `DUPLICATE`, `REJECTED` ou `CONFLICT`.
- O saldo local é uma projeção; o saldo oficial é o do servidor.
- Ocorrências de contas a pagar são geradas no servidor.
- Alertas exigem ligação para serem recebidos; offline mostra os alertas já sincronizados.
- Dois pagamentos da mesma ocorrência em dispositivos diferentes geram conflito; o segundo é rejeitado ou marcado para revisão.
- Nenhum movimento é apagado por conflito; é estornado ou corrigido com auditoria.

## 8. Permissões

| Ação | Entregador | Financeiro | Gestor | Administrador |
|---|---|---|---|---|
| Registar entrada de pagamento | Sim | Sim | Sim | Sim |
| Registar saída | Não | Sim | Sim | Sim |
| Criar conta a pagar | Não | Sim | Sim | Sim |
| Alterar conta a pagar | Não | Sim | Sim | Sim |
| Pagar conta a pagar | Não | Sim | Sim | Sim |
| Cancelar ocorrência | Não | Sim | Sim | Sim |
| Estornar movimento | Não | Sim, com aprovação | Sim | Sim |
| Ver saldo global | Não | Sim | Sim | Sim |
| Configurar categorias | Não | Não | Sim | Sim |

## 9. Relatórios

- extrato de entradas e saídas por período;
- saldo mensal e acumulado;
- movimentos por categoria;
- movimentos por responsável;
- contas a pagar por estado;
- contas vencidas e idade da dívida;
- calendário de vencimentos;
- previsão de pagamentos;
- comparação mês a mês;
- exportação PDF/CSV.

Todos os relatórios indicam filtros, data de extração e autor.

## 10. Critérios de aceitação

1. **Entrada** — registar uma entrada aumenta o saldo do mês e o acumulado.
2. **Saída** — registar uma saída diminui o saldo do mês e o acumulado.
3. **Conta única** — uma conta pontual é criada uma vez e gera uma ocorrência.
4. **Conta fixa** — uma conta mensal gera ocorrências nos meses definidos, com vencimento no dia correto.
5. **Dia 31** — numa conta com vencimento a 31, fevereiro usa o último dia do mês.
6. **Alerta** — no dia definido pelo gestor, o alerta aparece na aplicação e no dashboard.
7. **Alerta não é despesa** — criar ou receber alerta não altera o saldo.
8. **Pagamento** — pagar uma ocorrência cria uma saída e marca a ocorrência como paga.
9. **Atraso** — uma ocorrência não paga após o vencimento fica `VENCIDA` e continua a alertar.
10. **Edição** — alterar uma conta não muda ocorrências passadas nem pagas.
11. **Estorno** — estornar um pagamento reabre a ocorrência e mantém o histórico.
12. **Offline** — uma saída registada offline é sincronizada sem duplicar.
13. **Conflito** — dois pagamentos da mesma ocorrência não são ambos aceites em silêncio.
14. **Sem fatura** — nenhum movimento ou pagamento gera fatura.
15. **Sem caixa** — não existe fecho de caixa nem tesouraria.
16. **Saldo** — o saldo acumulado é sempre entradas efetivas menos saídas efetivas.

## 11. Decisões em aberto deste módulo

| ID | Questão | Proposta |
|---|---|---|
| F1 | Pagamentos parciais de contas a pagar? | Permitir, com múltiplas saídas ligadas à mesma ocorrência e saldo em falta visível. |
| F2 | Alertas por WhatsApp interno? | Opcional na V2; V1 apenas na aplicação e dashboard. |
| F3 | Quem recebe o alerta? | Gestor responsável da conta; administrador como cópia. |
| F4 | Contas variáveis: valor confirmado quando? | No momento do pagamento, com valor previsto separado. |
| F5 | Anexos de comprovativos? | Sim, opcionais, com retenção definida. |
| F6 | Reembolso de entregador? | Registar como saída normal com categoria própria; sem módulo de despesas avançadas. |
| F7 | Multa por atraso? | Registar como saída separada, ligada à ocorrência. |
| F8 | Moeda estrangeira? | Não na V1; apenas AOA. |
