# Histórico operacional e controlo de garrafões

**Versão:** 0.1  
**Estado:** proposta para validação  
**Relacionado:** [Arquitetura transversal](00-arquitetura-transversal.md)

## 1. Objetivo

Garantir que o sistema sabe, a qualquer momento:

- **o que aconteceu** — todas as operações realizadas pelos clientes, sem exceção;
- **quem fez** — utilizador, perfil, dispositivo e versão da app;
- **quando fez** — hora do dispositivo e hora do servidor;
- **sobre o quê** — cliente, encomenda, entrega, garrafão, stock ou movimento financeiro;
- **com que resultado** — aceite, duplicado, rejeitado ou em conflito;
- **onde está cada garrafão** — cheio ou vazio, no armazém, no entregador ou no cliente;
- **como corrigir sem apagar** — por estorno ou ajuste auditável.

O histórico não é um ecrã de conveniência. É a **fonte de auditoria** do negócio.

## 2. Âmbito

Incluído:

- registo imutável de operações;
- livro de movimentos de garrafões;
- saldos derivados por estado e detentor;
- correções por estorno/ajuste;
- consulta, filtros e exportação;
- sincronização offline sem duplicação;
- reconciliação e contagens físicas.

Excluído:

- faturação;
- módulo de caixa;
- contas correntes de clientes;
- gestão de fornecedores e compras;
- integração com periféricos.

## 3. Conceitos

### 3.1 Evento operacional

Representa **o que aconteceu**. Exemplos: entrega concluída, recolha de vazios, pagamento recebido, entrega falhada, remarcação, ajuste de stock.

- Um evento confirmado é **imutável**.
- Um evento pode gerar zero, um ou vários movimentos de garrafões.
- O evento guarda o contexto completo da operação.
- O histórico do entregador é a leitura cronológica dos seus eventos.

### 3.2 Movimento de garrafão

Representa **o percurso físico de um garrafão**. Cada movimento liga:

- um garrafão;
- uma origem (estado + detentor);
- um destino (estado + detentor);
- o evento que o originou;
- o ator, o dispositivo e a data/hora.

O estado atual de um garrafão é sempre o destino do seu último movimento aceite. Os saldos são contagens sobre essa projeção.

### 3.3 Ator

Quem executa a operação:

- utilizador autenticado;
- perfil no momento (`ENTREGADOR`, `GESTOR`, `ADMINISTRADOR`, `FINANCEIRO`, `ARMAZEM`);
- dispositivo;
- versão da app.

### 3.4 Correção

Nunca se altera nem apaga um evento ou movimento confirmado. Uma correção é um **novo registo** que referencia o original:

- `EVENT_REVERSED` — estorno total de um evento;
- `BOTTLE_MOVEMENT_REVERSED` — estorno de um movimento;
- `STOCK_ADJUSTMENT` — ajuste de stock;
- `DELIVERY_CORRECTED` — correção de entrega;
- `CLIENT_MERGED` — fusão de clientes duplicados.

A correção exige justificação, permissão elevada e fica visível no histórico.

## 4. Histórico operacional

### 4.1 Tipos de operação

| Tipo | Origem típica | Gera movimentos de garrafão |
|---|---|---|
| `CLIENT_CREATED` | Porta-a-porta / gestão | Não |
| `CLIENT_STATUS_CHANGED` | Gestão | Não |
| `ORDER_CREATED` | Gestão / WhatsApp | Não |
| `ORDER_CANCELLED` | Gestão / WhatsApp | Não |
| `DELIVERY_STARTED` | Entregador | Não |
| `DELIVERY_COMPLETED` | Entregador | Sim |
| `DELIVERY_PARTIALLY_COMPLETED` | Entregador | Sim |
| `DELIVERY_FAILED` | Entregador | Não |
| `DELIVERY_RESCHEDULED` | Entregador / gestão | Não |
| `DELIVERY_CANCELLED` | Entregador / gestão | Não |
| `EMPTY_BOTTLES_COLLECTED` | Entregador | Sim |
| `BOTTLES_RETURNED_TO_WAREHOUSE` | Entregador / armazém | Sim |
| `PAYMENT_RECEIVED` | Entregador / financeiro | Não |
| `EXPENSE_RECORDED` | Financeiro | Não |
| `OCCURRENCE_REPORTED` | Entregador | Pode |
| `STOCK_ENTRY` | Armazém | Sim |
| `STOCK_ADJUSTMENT` | Armazém / administração | Sim |
| `BOTTLE_REFILLED` | Armazém | Sim |
| `BOTTLE_DAMAGED` | Entregador reporta; admin aprova | Sim |
| `BOTTLE_LOST` | Entregador reporta; admin aprova | Sim |
| `BOTTLE_REPAIRED` | Armazém | Sim |
| `EVENT_REVERSED` | Administração | Sim, compensatório |

O catálogo é versionado. Novos tipos exigem `schema_version` e contrato definido.

### 4.2 Dados mínimos de cada evento

| Campo | Obrigatório | Descrição |
|---|---|---|
| `event_id` | Sim | UUID gerado no cliente; chave de idempotência |
| `event_type` | Sim | Tipo do catálogo |
| `schema_version` | Sim | Versão do contrato |
| `occurred_at` | Sim | Hora do dispositivo, UTC |
| `received_at` | Servidor | Hora de receção, UTC |
| `server_sequence` | Servidor | Ordem global |
| `actor_id` / `actor_role` | Sim | Quem executou |
| `device_id` / `app_version` | Sim | Dispositivo e versão |
| `courier_id` | Quando aplicável | Entregador responsável |
| `aggregate_type` / `aggregate_id` | Sim | Entidade principal |
| `client_id` | Quando aplicável | Cliente afetado |
| `order_id` / `delivery_id` | Quando aplicável | Encomenda/entrega |
| `correlation_id` | Recomendado | Liga operações da mesma ação |
| `causation_id` | Opcional | Evento que originou este |
| `payload` | Sim | Dados específicos |
| `result` | Servidor | `ACCEPTED`, `DUPLICATE`, `REJECTED`, `CONFLICT` |
| `rejection_code` | Quando rejeitado | Código legível |
| `sync_status` | Cliente | Estado local de envio |

### 4.3 Regras de imutabilidade

1. Eventos e movimentos confirmados não são editados nem apagados pela aplicação.
2. O utilizador da base de dados só tem `INSERT` e `SELECT` nas tabelas de eventos e movimentos.
3. Nenhuma operação de UI pode “corrigir” um valor diretamente; só pode gerar um novo evento.
4. O histórico mostra o evento original e as correções ligadas.
5. A remoção de um cliente, encomenda ou garrafão é lógica; o histórico permanece.
6. Exportações identificam a versão dos dados e a data de extração.

### 4.4 Consulta e filtros

O histórico deve permitir filtrar por:

- intervalo de datas (hora local e UTC);
- tipo de operação;
- cliente;
- entregador;
- encomenda/entrega;
- garrafão;
- dispositivo;
- resultado;
- existência de correção;
- origem (`Windows`, `Android Gestão`, `Android Entregador`).

Cada registo mostra:

- resumo legível;
- data/hora do dispositivo e do servidor;
- autor e dispositivo;
- entidade afetada;
- resultado;
- ligações para cliente, encomenda, entrega e movimentos;
- correções associadas;
- payload técnico (perfil administrador).

### 4.5 Exportação

- PDF para auditoria e arquivo.
- CSV/XLSX para análise.
- A exportação regista quem exportou, quando e com que filtros.
- Dados pessoais são minimizados conforme o perfil.

## 5. Controlo de garrafões

### 5.1 Garrafão

Cada garrafão da empresa tem:

| Campo | Descrição |
|---|---|
| `bottle_id` | UUID interno |
| `bottle_code` | Código legível, único |
| `bottle_type` | Tipo/tamanho (ex.: 20 L) |
| `physical_state` | `CHEIO`, `VAZIO`, `DANIFICADO`, `EXTRAVIADO` |
| `holder_type` | `ARMAZEM`, `ENTREGADOR`, `CLIENTE`, `NENHUM` |
| `holder_id` | Identificador do armazém, entregador ou cliente |
| `condition` | `BOM`, `DANIFICADO`, `INUTILIZAVEL` |
| `acquired_at` | Entrada inicial no património |
| `active` | Se ainda faz parte do parque ativo |

O código do garrafão é obrigatório para garrafões da empresa. Um garrafão sem código identificável gera um **registo provisório** e uma ocorrência para regularização.

### 5.2 Estados e detentores

O estado relevante é o par **estado físico + detentor**:

| Estado | Detentor | Significado |
|---|---|---|
| `CHEIO` | `ARMAZEM` | Pronto para carregar |
| `VAZIO` | `ARMAZEM` | Vazio à espera de reenchimento |
| `CHEIO` | `ENTREGADOR` | Carregado no entregador |
| `VAZIO` | `ENTREGADOR` | Recolhido na rua |
| `CHEIO` | `CLIENTE` | Entregue ao cliente |
| `VAZIO` | `CLIENTE` | Vazio em casa do cliente |
| `DANIFICADO` | `ARMAZEM` / `ENTREGADOR` / `CLIENTE` | Avariado, à espera de decisão |
| `EXTRAVIADO` | `NENHUM` | Perdido; fora do parque operacional |

Regras:

- Um garrafão tem **um e um só** estado/detentor em cada momento.
- O detentor `CLIENTE` exige `client_id`.
- O detentor `ENTREGADOR` exige `courier_id`.
- `EXTRAVIADO` não tem detentor.
- Um garrafão `DANIFICADO` pode continuar em poder de quem o detetou até ser recolhido.
- Um garrafão `EXTRAVIADO` só regressa por ajuste aprovado com justificação.

### 5.3 Movimentos

Cada movimento tem:

| Campo | Obrigatório | Descrição |
|---|---|---|
| `movement_id` | Sim | UUID |
| `event_id` | Sim | Evento que o originou |
| `bottle_id` | Sim | Garrafão |
| `from_state` / `from_holder_type` / `from_holder_id` | Sim | Origem |
| `to_state` / `to_holder_type` / `to_holder_id` | Sim | Destino |
| `occurred_at` | Sim | Hora do dispositivo |
| `received_at` | Servidor | Hora de receção |
| `actor_id` | Sim | Quem movimentou |
| `device_id` | Sim | Dispositivo |
| `reason` | Quando aplicável | Motivo, obrigatório em ajustes |
| `condition` | Opcional | Estado físico observado |
| `notes` | Opcional | Observações |

Regras:

1. A origem do movimento tem de coincidir com o estado atual do garrafão.
2. Origem e destino não podem ser iguais.
3. Um movimento confirmado é imutável.
4. Vários movimentos do mesmo evento são aplicados **atomicamente**.
5. Se um movimento do evento for inválido, o evento inteiro é rejeitado.
6. O mesmo `event_id` reenviado não cria novos movimentos.

### 5.4 Transições permitidas

```text
ARMAZEM CHEIO ──carregar──► ENTREGADOR CHEIO
ENTREGADOR CHEIO ──entregar──► CLIENTE CHEIO
CLIENTE VAZIO ──recolher──► ENTREGADOR VAZIO
ENTREGADOR VAZIO ──devolver──► ARMAZEM VAZIO
ARMAZEM VAZIO ──reencher──► ARMAZEM CHEIO
CLIENTE CHEIO ──recolher cheio (troca)──► ENTREGADOR CHEIO
ENTREGADOR CHEIO ──devolver──► ARMAZEM CHEIO
QUALQUER ──avariar (aprovado)──► DANIFICADO
QUALQUER ──perder (aprovado)──► EXTRAVIADO
DANIFICADO ──reparar──► ARMAZEM VAZIO/CHEIO
```

Transições adicionais, como troca de cheio por cheio ou recolha de cheio, são permitidas desde que respeitem a origem real e o motivo.

### 5.5 Entrega com garrafões

Uma entrega de 2 garrafões cheios com recolha de 1 vazio:

- evento `DELIVERY_COMPLETED`;
- 2 movimentos `ENTREGADOR/CHEIO → CLIENTE/CHEIO`;
- evento `EMPTY_BOTTLES_COLLECTED` (se registado em separado);
- 1 movimento `CLIENTE/VAZIO → ENTREGADOR/VAZIO`.

O evento de entrega e a recolha podem partilhar `correlation_id`. Se forem registados juntos, a API aplica ambos na mesma transação lógica; se um falhar, nada é aplicado.

### 5.6 Garrafão não identificado

Se o cliente devolver um vazio sem código legível:

1. O entregador regista a recolha como `BOTTLE_UNIDENTIFIED`.
2. O sistema cria um garrafão provisório com código `TMP-…`.
3. É aberta uma ocorrência para o armazém.
4. O administrador associa o provisório a um garrafão real ou mantém-no como provisório.
5. A associação gera evento de correção, sem apagar o movimento original.

O objetivo é **não bloquear a operação na rua** sem perder rastreabilidade.

### 5.7 Danos e perdas

1. O entregador reporta dano ou perda com observação e, se possível, fotografia.
2. O garrafão fica pendente de aprovação.
3. O administrador aprova ou rejeita.
4. Aprovado: gera movimento para `DANIFICADO` ou `EXTRAVIADO`.
5. Rejeitado: mantém o estado anterior e regista a decisão.
6. O histórico mostra quem reportou, quem aprovou e quando.
7. Perdas recorrentes por entregador são visíveis em relatório.

### 5.8 Saldos

O sistema deve mostrar, em tempo real:

- **armazém:** cheios, vazios, danificados;
- **por entregador:** cheios e vazios em posse;
- **por cliente:** cheios e vazios em guarda;
- **global:** total de garrafões, extraviados e danificados;
- **em trânsito:** não existe estado separado; o movimento é imediato.

Regras:

- Os saldos são **contagens de projeções**, não campos editáveis.
- Qualquer ajuste manual é um evento com motivo e aprovação.
- O saldo do cliente não é dívida financeira; é guarda de garrafões da empresa.
- Não há faturação de garrafões nem depósito obrigatório, salvo decisão futura.

### 5.9 Reconciliação

- Contagem física periódica por local (armazém, entregador, cliente).
- O sistema compara contagem física com a projeção.
- A diferença gera uma **proposta de ajuste**, não uma alteração automática.
- O ajuste exige aprovação e justificação.
- A reconciliação é registada como evento e fica auditável.
- Divergências não resolvidas ficam visíveis no dashboard.

## 6. Offline e sincronização

### 6.1 Registo local

- Toda a operação é gravada no SQLite local e na `outbox` na mesma transação.
- A projeção local é atualizada de imediato para o utilizador continuar a trabalhar.
- A UI distingue **confirmado localmente** de **aceite pelo servidor**.

### 6.2 Envio

- Os eventos são enviados por ordem de `local_sequence`.
- Cada evento tem `event_id` e `idempotency_key` únicos.
- A API devolve o resultado individual.
- `ACCEPTED` e `DUPLICATE` permitem retirar da fila.
- `REJECTED` e `CONFLICT` exigem ação do utilizador ou do gestor.

### 6.3 Conflitos

- Se o servidor rejeitar um movimento porque o garrafão já não está no estado esperado, a projeção local é recalculada a partir dos eventos aceites.
- O efeito local rejeitado é revertido visualmente.
- O utilizador vê o motivo e a operação afetada.
- Nenhum evento é reaplicado automaticamente sem confirmação.
- O gestor pode resolver por estorno, ajuste ou correção.

### 6.4 Ordem e dependências

- Eventos do mesmo dispositivo são aplicados pela ordem local.
- Eventos de dispositivos diferentes não têm ordem global garantida; o servidor decide pela validade do estado.
- Uma operação dependente de outra rejeitada é rejeitada com código explícito.
- O sistema nunca “adivinha” a intenção; rejeita e pede correção.

## 7. Interface por cliente

### 7.1 Windows Gestão

- Histórico global com filtros e exportação.
- Ficha do cliente com separadores: dados, encomendas, entregas, garrafões, pagamentos, conversas.
- Ficha do entregador com saldo de garrafões e ocorrências.
- Mapa de garrafões por estado e detentor.
- Ecrã de reconciliação e aprovação de danos/perdas.
- Alertas de divergência e de movimentos rejeitados.

### 7.2 Android Gestão

- Consulta por cliente, entregador e garrafão.
- Aprovação de danos/perdas, se o perfil tiver permissão.
- Sem edição direta de eventos.

### 7.3 Android Entregador

- Histórico pessoal por dia.
- Estado de sincronização por operação.
- Saldo de garrafões em posse.
- Registo de recolhas, devoluções, danos e perdas.
- Alertas de operações rejeitadas ou em conflito.
- Sem acesso ao histórico global nem a correções.

## 8. Permissões

| Ação | Entregador | Gestor | Administrador | Armazém | Financeiro |
|---|---|---|---|---|---|
| Registar operação de entrega | Sim | Sim | Sim | Não | Não |
| Consultar histórico global | Não | Sim | Sim | Parcial | Parcial |
| Aprovar dano/perda | Não | Sim | Sim | Não | Não |
| Ajustar stock | Não | Não | Sim | Sim, com aprovação | Não |
| Estornar evento | Não | Não | Sim | Não | Não |
| Exportar histórico | Não | Sim | Sim | Parcial | Parcial |
| Reconciliar contagem | Não | Sim | Sim | Sim | Não |

## 9. Relatórios

- Movimentos por período, tipo, cliente, entregador e garrafão.
- Saldos por local e detentor.
- Garrafões extraviados/danificados por responsável.
- Entregas vs recolhas de vazios.
- Tempo entre entrega e recolha.
- Operações rejeitadas/conflitos por dispositivo.
- Reconciliações pendentes.
- Exportação PDF/CSV.

## 10. Critérios de aceitação

1. **Entrega com recolha** — ao confirmar 2 cheios entregues e 1 vazio recolhido, o histórico mostra um evento de entrega, um de recolha e três movimentos; os saldos do cliente e do entregador atualizam corretamente.
2. **Imutabilidade** — não existe ação na UI para editar ou apagar um evento/movimento confirmado.
3. **Estorno** — um administrador estorna uma entrega; o saldo regressa ao estado anterior e o histórico mostra o original e o estorno ligados.
4. **Reenvio** — o mesmo evento enviado duas vezes não duplica movimentos e devolve `DUPLICATE`.
5. **Offline** — uma operação registada sem rede aparece como pendente e é aceite quando a ligação regressa.
6. **Conflito** — um garrafão movimentado por outro dispositivo é rejeitado com motivo e a projeção local é corrigida.
7. **Sem código** — um vazio sem código é registado como provisório e gera ocorrência, sem bloquear a entrega.
8. **Dano** — o entregador reporta dano; o garrafão não muda para `DANIFICADO` antes da aprovação; após aprovação, o movimento fica registado.
9. **Reconciliação** — uma contagem física diferente da projeção gera proposta de ajuste, não alteração silenciosa.
10. **Rastreabilidade** — qualquer movimento permite identificar evento, ator, dispositivo, hora do dispositivo e hora do servidor.
11. **Saldo derivado** — apagar a projeção e recalculá-la a partir dos movimentos produz o mesmo resultado.
12. **Exportação** — o PDF de histórico inclui filtros aplicados, data de extração e autor.

## 11. Decisões em aberto deste módulo

| ID | Questão | Proposta |
|---|---|---|
| H-G1 | O cliente paga depósito por garrafão? | Não por omissão; controlar apenas guarda e devolução. |
| H-G2 | Um cliente pode ter garrafões de tipos diferentes? | Sim; o saldo é sempre por tipo. |
| H-G3 | O entregador pode recolher um cheio e entregar um vazio? | Sim, como troca, com motivo e movimentos corretos. |
| H-G4 | Prazo para devolver vazios? | Configurável; alerta informativo, sem dívida financeira. |
| H-G5 | O que acontece a garrafões danificados? | Ficam `DANIFICADO` até reparação ou abate aprovado. |
| H-G6 | Quem pode abater definitivamente um garrafão? | Administrador, com justificação e relatório. |
