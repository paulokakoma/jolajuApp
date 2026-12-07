# Central de Comunicação — WhatsApp Business

**Versão:** 0.1  
**Estado:** proposta para validação  
**Relacionado:** [Arquitetura transversal](00-arquitetura-transversal.md), [Porta-a-porta](02-porta-a-porta.md)

## 1. Objetivo

Centralizar a comunicação com clientes e interessados num único local, usando a WhatsApp Business Platform em modo bidirecional:

- receber mensagens por webhook;
- identificar o cliente pelo número;
- responder manualmente ou com modelos aprovados;
- enviar notificações operacionais automáticas;
- executar campanhas promocionais com consentimento;
- manter histórico, estado de entrega e rastreabilidade;
- ligar cada conversa a clientes, encomendas, entregas, pagamentos e campanhas.

A Central de Comunicação é **transversal**: não substitui os outros módulos, liga-os.

## 2. Âmbito

Incluído:

- integração com a WhatsApp Business Cloud API;
- webhook de receção e API de envio;
- caixa de entrada unificada no Windows;
- histórico de conversas;
- respostas manuais, rápidas e automáticas;
- modelos de mensagem;
- notificações operacionais;
- campanhas promocionais;
- consentimento e opt-out;
- estados de entrega e leitura;
- anexos e media;
- relatórios.

Excluído:

- faturação;
- pagamentos dentro do WhatsApp;
- chamadas de voz/vídeo;
- bots de IA autónomos na V1;
- atendimento por múltiplos números na V1, embora o modelo o permita.

## 3. Arquitetura funcional

```text
Cliente WhatsApp
      │
      ▼
WhatsApp Business Platform
      │  webhook HTTPS
      ▼
API Spring ── persiste mensagem ──► PostgreSQL
      │                                  │
      │                                  ├── conversas
      │                                  ├── mensagens
      │                                  ├── consentimentos
      │                                  └── campanhas
      │
      ├── Redis: contadores, presença, rate limiting
      │
      └── Windows Gestão: Central de Comunicação (tempo real + cache)
```

Regras:

1. A API valida a assinatura do webhook antes de aceitar o pedido.
2. A API responde `200` rapidamente e processa em segundo plano.
3. A mensagem bruta é guardada para auditoria; a mensagem normalizada é usada na UI.
4. O `wa_message_id` é único e garante idempotência.
5. O envio passa sempre pela API; o cliente nunca fala diretamente com a Meta.
6. Falhas de envio são registadas e repetidas com limites.

## 4. Identificação do contacto

### 4.1 Resolução por telefone

Ao receber uma mensagem:

1. Normalizar o número para `+244…`.
2. Procurar cliente ativo com esse telefone.
3. Se existir, associar a conversa ao cliente.
4. Se o telefone estiver associado a um agregado familiar, mostrar o titular e permitir escolher o membro.
5. Se não existir, criar conversa com número não identificado.

### 4.2 Número desconhecido

- A conversa aparece como **Não identificado**.
- O atendente pode:
  - associar a um cliente existente;
  - criar um novo prospecto a partir da conversa;
  - manter sem associação.
- Criar prospecto a partir do WhatsApp não cria encomenda automaticamente.
- O número fica ligado ao cliente após associação, com auditoria.

### 4.3 Vários números por cliente

- O cliente pode ter um número principal e números secundários.
- A conversa é associada ao número que enviou.
- A UI mostra o número e o cliente.
- Números duplicados entre clientes são sinalizados.

## 5. Caixa de entrada

### 5.1 Lista de conversas

Cada conversa mostra:

- nome do cliente ou número;
- última mensagem e hora;
- estado (nova, aberta, pendente, resolvida);
- responsável atribuído;
- etiquetas;
- canal (operacional, marketing, suporte);
- indicador de não lida;
- ligação a encomenda/entrega, se existir.

Filtros:

- não lidas;
- minhas;
- não atribuídas;
- por estado;
- por etiqueta;
- por cliente;
- por data;
- por número;
- por campanha;
- por tipo de mensagem.

Pesquisa por nome, telefone, texto da mensagem e referência de encomenda.

### 5.2 Conversa

A conversa mostra:

- histórico completo, por ordem cronológica;
- mensagens recebidas e enviadas;
- estados de envio, entrega, leitura e falha;
- anexos com pré-visualização;
- notas internas (não enviadas ao cliente);
- eventos do sistema (ex.: encomenda criada, entrega concluída);
- dados do cliente e ligações rápidas;
- responsável e histórico de atribuição.

Ações:

- responder com texto;
- responder com modelo;
- enviar anexo;
- aplicar etiqueta;
- atribuir a outro utilizador;
- marcar como resolvida/reabrir;
- associar a cliente, encomenda, entrega, pagamento ou campanha;
- criar nota interna;
- criar tarefa ou ação pendente;
- bloquear número, com motivo.

### 5.3 Estados da conversa

| Estado | Significado |
|---|---|
| `NOVA` | Chegou mensagem e ainda não foi tratada |
| `ABERTA` | Em atendimento |
| `PENDENTE` | À espera de resposta do cliente ou de outra equipa |
| `RESOLVIDA` | Atendimento concluído |
| `BLOQUEADA` | Número bloqueado por abuso ou pedido do cliente |

### 5.4 Atribuição e filas

- As conversas podem ser atribuídas manualmente ou por regra.
- Regras possíveis: por zona, por idioma, por campanha, por palavra-chave, por disponibilidade.
- O sistema mostra o tempo de espera e o tempo desde a última resposta.
- Escalonamento por SLA é configurável.

## 6. Mensagens

### 6.1 Tipos suportados

- texto;
- imagem;
- áudio;
- documento;
- vídeo;
- localização;
- contactos;
- modelos aprovados;
- respostas rápidas;
- mensagens interativas (botões/listas), quando suportadas.

### 6.2 Estados de entrega

| Estado | Significado |
|---|---|
| `EM_FILA` | Ainda não enviada |
| `ENVIADA` | Aceite pela plataforma |
| `ENTREGUE` | Entregue ao dispositivo |
| `LIDA` | Lida pelo destinatário |
| `FALHOU` | Erro de envio |
| `RECEBIDA` | Mensagem recebida do cliente |

- O estado é atualizado por webhook.
- Uma mensagem nunca “desaparece”; falhas ficam visíveis.
- Reenvio manual é permitido; reenvio automático tem limite e registo.
- Mensagens duplicadas da Meta são ignoradas por `wa_message_id`.

### 6.3 Janela de atendimento

- A WhatsApp permite respostas livres dentro da janela de 24 horas após a última mensagem do cliente.
- Fora da janela, o envio exige **modelo aprovado**.
- A UI indica claramente se a conversa está dentro ou fora da janela.
- O sistema impede envio inválido e sugere um modelo adequado.

### 6.4 Respostas rápidas

- Textos pré-definidos com variáveis (`{{nome}}`, `{{encomenda}}`, `{{data}}`).
- Organizadas por categoria.
- Podem ser usadas pelo atendente, mas não são campanhas.

## 7. Modelos de mensagem

### 7.1 Catálogo

Cada modelo tem:

| Campo | Descrição |
|---|---|
| `template_id` | Identificador interno |
| `wa_template_name` | Nome na plataforma |
| `language` | `pt_AO` ou `pt_PT` |
| `category` | `UTILITY`, `MARKETING`, `AUTHENTICATION` |
| `status` | `RASCUNHO`, `EM_APROVACAO`, `APROVADO`, `REJEITADO`, `PAUSADO` |
| `version` | Versão do conteúdo |
| `header` / `body` / `footer` / `buttons` | Estrutura |
| `variables` | Variáveis e validações |
| `approved_at` | Data de aprovação |
| `rejected_reason` | Motivo, se rejeitado |

### 7.2 Regras

1. Só modelos `APROVADO` podem ser enviados fora da janela de 24 horas.
2. Alterar o conteúdo gera nova versão e nova aprovação.
3. As variáveis são validadas antes do envio.
4. Modelos operacionais e promocionais são separados.
5. O sistema sincroniza o estado dos modelos com a plataforma.
6. Um modelo rejeitado não pode ser usado; o motivo é mostrado.

### 7.3 Modelos operacionais recomendados

- confirmação de encomenda;
- encomenda em preparação;
- saída para entrega;
- entrega concluída;
- entrega falhada;
- remarcação;
- pagamento recebido (sem fatura);
- aviso de conta a pagar ao gestor, se o número for interno;
- pedido de confirmação de endereço.

## 8. Notificações operacionais

### 8.1 Origem

São geradas por eventos do sistema:

- encomenda criada/confirmada;
- entrega atribuída;
- entrega em rota;
- entrega concluída;
- entrega parcial;
- entrega falhada;
- remarcação;
- pagamento recebido;
- recolha de garrafões;
- ocorrência.

### 8.2 Regras

1. Cada notificação usa um modelo aprovado.
2. O envio é idempotente por `event_id` + `template_id`.
3. Se o cliente não tem WhatsApp, a notificação fica registada como não enviada e pode ser vista na ficha.
4. O cliente pode responder; a resposta aparece na conversa associada.
5. Notificações operacionais não exigem consentimento de marketing, mas respeitam o serviço e a privacidade.
6. O sistema não envia fatura nem documento fiscal.
7. O utilizador pode desativar notificações por tipo, se o negócio o permitir.

### 8.3 Atrasos e falhas

- Se a entrega for concluída sem rede, a notificação é enviada quando a API receber o evento.
- Falhas ficam numa fila com tentativas e motivo.
- Notificações antigas não são enviadas fora de contexto; expiram segundo regra configurável.

## 9. Campanhas promocionais

### 9.1 Criação

Uma campanha tem:

- nome;
- modelo aprovado de marketing;
- público (clientes ativos, interessados, zona, etiqueta, consentimento);
- variáveis;
- data/hora de início;
- ritmo de envio;
- critérios de exclusão;
- objetivo e métricas.

### 9.2 Público

- Só inclui contactos com **consentimento de marketing** válido.
- Exclui opt-out, números inválidos e bloqueados.
- Mostra a contagem estimada antes do envio.
- Permite testar com um número interno.
- A lista é recalculada no momento do envio.

### 9.3 Envio

- Envio em lotes, com limite de ritmo.
- Registo por destinatário e por mensagem.
- Falhas não bloqueiam o resto da campanha.
- O gestor pode pausar, retomar ou cancelar.
- Cancelar não apaga o que já foi enviado.

### 9.4 Resultados

- enviados, entregues, lidos, falhados;
- respostas recebidas;
- opt-outs;
- conversões, se ligadas a encomendas;
- custo estimado, se disponível.

### 9.5 Consentimento e opt-out

- O consentimento é recolhido no porta-a-porta ou noutro canal.
- Guarda-se data, origem, texto e versão.
- Palavras como `PARAR`, `STOP`, `CANCELAR` retiram o consentimento de marketing.
- O opt-out é imediato e fica auditado.
- O consentimento operacional não é afetado pelo opt-out de marketing.
- Não se envia marketing a quem retirou consentimento.

## 10. Automação e atendimento assistido

### 10.1 V1 — respostas informativas

Automático:

- saudação inicial;
- horário de funcionamento;
- informação de zonas e prazos;
- pedido de localização;
- confirmação de receção de mensagem;
- respostas a perguntas frequentes aprovadas.

### 10.2 Ações que exigem humano

Pedidos, cancelamentos, remarcações, reclamações e alterações de dados geram:

- uma **ação pendente**;
- um **rascunho de resposta**;
- uma tarefa para o atendente.

O sistema **não confirma** encomendas, cancelamentos ou remarcações sem validação humana na V1.

### 10.3 Transferência para humano

- O bot pode transferir a conversa com resumo e etiqueta.
- O atendente vê o histórico e as entidades ligadas.
- O cliente é informado da transferência.
- Fora do horário, o bot informa o prazo de resposta.

### 10.4 Limites

- Sem promessas de stock ou preço não confirmados.
- Sem acesso a dados sensíveis além do necessário.
- Sem envio de ficheiros não aprovados.
- Sem criação automática de encomenda a partir de texto livre na V1.

## 11. Interface Windows

### 11.1 Layout

- barra de filtros;
- lista de conversas;
- área de mensagens;
- painel lateral do cliente;
- ações rápidas;
- indicador de ligação e de fila.

### 11.2 Funcionalidades

- notificações em tempo real;
- contadores por estado;
- atribuição e transferência;
- respostas rápidas e modelos;
- anexos;
- notas internas;
- ligação a cliente/encomenda/entrega/pagamento;
- criação de prospecto;
- bloqueio de número;
- pesquisa global;
- exportação de conversa em PDF, com auditoria.

### 11.3 Offline

- O Windows funciona offline.
- Mostra o histórico sincronizado, marcado com a última atualização.
- Permite escrever respostas e colocá-las em fila.
- Envios ficam `EM_FILA` até haver ligação.
- Mensagens recebidas durante o offline chegam no próximo sync.
- A janela de 24 horas é reavaliada no momento do envio; uma resposta em fila pode exigir modelo.
- Campanhas não arrancam offline.

## 12. Segurança e privacidade

- Webhook com validação de assinatura.
- Segredos e tokens fora do repositório.
- HTTPS obrigatório.
- Acesso por perfil: atendimento, gestão, administração.
- Registo de quem leu, respondeu, atribuiu, exportou e bloqueou.
- Minimização de dados pessoais.
- Retenção de conversas e media definida por política.
- Direito de acesso, correção e eliminação lógica, conforme regras aplicáveis.
- Media guardada em volume seguro com backup.
- Números e conteúdos não são usados para fins diferentes dos autorizados.

## 13. Falhas e observabilidade

- Fila de mensagens falhadas com motivo.
- Repetição com limites e *backoff*.
- Alerta quando o webhook falha ou a plataforma está indisponível.
- Métricas: mensagens recebidas/enviadas, tempo de resposta, falhas, opt-outs.
- Correlação por `wa_message_id`, `conversation_id` e `event_id`.
- Nenhuma mensagem é perdida por falha de Redis; o PostgreSQL é a fonte de verdade.

## 14. Relatórios

- volume por período;
- conversas novas/resolvidas;
- tempo médio de primeira resposta;
- tempo médio de resolução;
- mensagens por atendente;
- notificações operacionais enviadas/falhadas;
- campanhas: envio, entrega, leitura, resposta, opt-out;
- motivos de contacto;
- conversão de conversa em cliente/encomenda;
- exportação PDF/CSV.

## 15. Critérios de aceitação

1. **Receção** — uma mensagem enviada por um cliente aparece na caixa de entrada em tempo real e fica associada ao cliente pelo telefone.
2. **Desconhecido** — um número não registado cria conversa “Não identificado” e pode ser associado ou convertido em prospecto.
3. **Resposta** — o atendente responde dentro da janela de 24 horas e o estado passa a `ENVIADA`, `ENTREGUE` e `LIDA`.
4. **Fora da janela** — o sistema impede texto livre e exige modelo aprovado.
5. **Modelo** — um modelo rejeitado não pode ser enviado.
6. **Notificação** — concluir uma entrega gera uma notificação operacional uma única vez.
7. **Campanha** — só são incluídos contactos com consentimento de marketing; o opt-out é imediato.
8. **Duplicado** — o mesmo webhook reenviado não duplica a mensagem.
9. **Offline** — uma resposta escrita offline fica em fila e é enviada quando a ligação regressa.
10. **Ligação** — a conversa permite abrir o cliente, a encomenda, a entrega e o pagamento associados.
11. **Auditoria** — cada ação mostra autor, data/hora e resultado.
12. **Privacidade** — o acesso é limitado por perfil e as exportações são auditadas.
13. **Falha** — uma mensagem falhada fica visível com motivo e pode ser reenviada.
14. **Sem fatura** — nenhuma notificação ou conversa gera fatura.

## 16. Decisões em aberto deste módulo

| ID | Questão | Proposta |
|---|---|---|
| W1 | Cloud API direta da Meta ou BSP? | Cloud API direta; BSP apenas se necessário para onboarding/suporte. |
| W2 | Um ou vários números? | Um na V1; modelo preparado para vários. |
| W3 | Quem atende? | Perfis de atendimento com fila; SLA configurável. |
| W4 | Automação na V1? | Apenas informativa; ações transacionais exigem humano. |
| W5 | Onde guardar media? | Volume Docker com backup; S3/MinIO se crescer. |
| W6 | Retenção de conversas? | Definir prazo; recomendação inicial de 2 anos, com possibilidade de arquivo. |
| W7 | Enviar notificações operacionais automaticamente? | Sim, com modelos aprovados e idempotência. |
| W8 | Permitir marketing para clientes inativos? | Só com consentimento válido e regra de frequência. |
| W9 | Idioma dos modelos? | `pt_AO` por omissão; `pt_PT` como alternativa. |
| W10 | Número interno para alertas de gestão? | Sim, como contacto interno separado do atendimento a clientes. |
