# Cadastro porta-a-porta

**Versão:** 0.1  
**Estado:** proposta para validação  
**Relacionado:** [Arquitetura transversal](00-arquitetura-transversal.md), [Histórico e garrafões](01-historico-garrafoes.md)

## 1. Objetivo

Permitir que o entregador, durante uma campanha de porta-a-porta, registe novos clientes ou interessados de forma rápida, com poucos campos, sem criar encomendas automaticamente e sem duplicar a carteira existente.

O porta-a-porta é uma **ferramenta de captação**, não de venda imediata. A encomenda só nasce quando houver adesão ou pedido efetivo.

## 2. Âmbito

Incluído:

- ativação e configuração do modo porta-a-porta pelo gestor;
- formulário simplificado no Android Entregador;
- estados do cliente;
- prevenção e resolução de duplicados;
- funcionamento offline;
- conversão de prospecto/interessado em cliente ativo;
- métricas da campanha.

Excluído:

- criação automática de encomenda;
- cobrança no momento do cadastro;
- contrato ou documento fiscal;
- aprovação automática de crédito;
- integração com entidades externas.

## 3. Ativação do modo porta-a-porta

### 3.1 Quem ativa

Apenas **gestor** ou **administrador**, na aplicação Windows.

### 3.2 Configuração

| Campo | Obrigatório | Descrição |
|---|---|---|
| `campaign_id` | Sim | Campanha a que o cadastro pertence |
| `campaign_name` | Sim | Nome legível (ex.: “Porta-a-porta Kilamba — Dezembro”) |
| `starts_at` / `ends_at` | Sim | Janela da campanha, em `Africa/Luanda` |
| `zone_ids` | Sim | Zonas, bairros ou quadras abrangidas |
| `courier_ids` | Sim | Entregadores autorizados |
| `allow_outside_window` | Sim | Se aceita cadastros fora da janela (recomendado: sim, para revisão) |
| `duplicate_policy` | Sim | `BLOQUEAR`, `AVISAR` ou `PERMITIR_COM_JUSTIFICACAO` |
| `require_geolocation` | Não | Se exige localização no momento do registo |
| `consent_text_version` | Sim | Versão do texto de consentimento apresentado |

### 3.3 Comportamento

1. Ao ativar, a configuração é publicada para os dispositivos dos entregadores autorizados.
2. O Android Entregador mostra a opção **Porta-a-porta** apenas quando existe campanha ativa e o utilizador está autorizado.
3. Ao terminar a janela, o modo pode continuar visível para consulta, mas novos cadastros ficam dependentes de `allow_outside_window`.
4. Cadastros feitos fora da janela são aceites, marcados `FORA_DA_JANELA` e enviados para revisão.
5. O gestor pode encerrar a campanha manualmente; isso não apaga cadastros já feitos.

## 4. Formulário simplificado

### 4.1 Campos

| Campo | Obrigatório | Regras |
|---|---|---|
| Nome | Sim | 2 a 120 caracteres; sem apenas números |
| Telefone | Sim | Normalizado para `+244…`; validação de formato angolano |
| Quadra/bairro | Sim | Texto ou seleção da zona da campanha |
| Tipo de residência | Sim | `CASA`, `APARTAMENTO`, `PRÉDIO`, `CONDÓMINO`, `OUTRO` |
| Edifício | Condicional | Obrigatório se `APARTAMENTO` ou `PRÉDIO` |
| Apartamento | Condicional | Obrigatório se `APARTAMENTO` |
| Referência de localização | Sim | Ponto de referência, rua, portão, cor |
| Observações | Não | Até 500 caracteres |
| Consentimento operacional | Sim | Para contacto sobre entregas e serviço |
| Consentimento de marketing | Não | Separado do operacional |
| Geolocalização | Não | Coordenadas, se disponível e autorizada |
| Fotografia do local | Não | Opcional, sujeita a política de privacidade |

### 4.2 Regras de preenchimento

- O formulário deve poder ser concluído em menos de dois minutos.
- Campos condicionais aparecem apenas quando aplicáveis.
- O telefone é o principal identificador de contacto.
- O sistema apresenta sugestões de clientes existentes enquanto o utilizador escreve o telefone ou o nome.
- Não se pede NIF, contrato ou dados financeiros no porta-a-porta.
- Não se cria encomenda, pagamento ou garrafão automaticamente.
- A localização é guardada apenas se o utilizador autorizar.

### 4.3 Normalização do telefone

- Remover espaços, hífenes e parênteses.
- Converter prefixos locais para `+244`.
- Rejeitar números com comprimento inválido.
- Guardar o número normalizado e o número tal como foi escrito.
- A comparação de duplicados usa o número normalizado.

## 5. Estados do cliente

| Estado | Significado | Quem pode definir |
|---|---|---|
| `PROSPECTO` | Contacto recolhido, sem manifestação clara de interesse | Entregador, gestor, administrador |
| `INTERESSADO` | Manifestou interesse, ainda sem adesão | Entregador, gestor, administrador |
| `ATIVO` | Cliente com adesão; pode receber encomendas | Gestor, administrador |
| `INATIVO` | Sem atividade; mantém histórico | Gestor, administrador |

### 5.1 Transições

```text
PROSPECTO ──interesse──► INTERESSADO ──adesão──► ATIVO ──inativação──► INATIVO
    ▲                        │                    ▲                      │
    └──────desinteresse──────┘                    └────reativação────────┘
```

Regras:

1. O entregador pode criar `PROSPECTO` ou `INTERESSADO`.
2. A passagem para `ATIVO` exige **gestor ou administrador**.
3. Um cliente `INATIVO` pode ser reativado; o histórico mantém-se.
4. A mudança de estado gera evento `CLIENT_STATUS_CHANGED` com autor, motivo e data.
5. Um cliente `ATIVO` recebe código legível de cliente; os restantes podem ter apenas UUID.
6. O estado não é apagado; é sempre histórico.

### 5.2 Critérios de ativação

Antes de ativar, o gestor confirma:

- telefone validado;
- endereço completo;
- zona de entrega compatível;
- ausência de duplicado relevante;
- consentimento operacional;
- condições comerciais aplicáveis (preço, frequência), se existirem.

## 6. Prevenção de duplicados

### 6.1 Verificações no dispositivo

Ao introduzir o telefone:

1. Procurar cliente com o mesmo telefone normalizado.
2. Se existir, mostrar o cliente e impedir novo cadastro, salvo política de agregado familiar.
3. Se o telefone for inválido ou já estiver em uso, explicar o motivo.

Ao introduzir o nome e a quadra:

1. Procurar nomes semelhantes na mesma zona.
2. Mostrar resultados com telefone mascarado.
3. Permitir selecionar o cliente existente em vez de criar outro.

### 6.2 Verificações no servidor

No momento da sincronização, o servidor volta a validar:

- telefone normalizado;
- nome + zona + referência;
- proximidade de endereço, se houver geolocalização;
- cliente já fundido anteriormente.

Resultados possíveis:

| Resultado | Ação |
|---|---|
| Sem duplicado | Cadastro aceite |
| Duplicado exato | Não cria novo cliente; liga o registo ao existente e devolve `DUPLICATE` |
| Duplicado provável | Marca para revisão do gestor |
| Telefone partilhado autorizado | Cria agregado familiar com justificação |
| Telefone partilhado não autorizado | Bloqueia ou pede justificação, conforme política |

### 6.3 Política de duplicados

- **BLOQUEAR:** impede o cadastro quando o telefone já existe. Recomendado por omissão.
- **AVISAR:** permite continuar, mas marca para revisão.
- **PERMITIR_COM_JUSTIFICACAO:** exige motivo escrito e aprovação posterior.

### 6.4 Fusão de clientes

1. O gestor escolhe o cliente principal.
2. Os registos duplicados são ligados ao principal.
3. Encomendas, entregas, garrafões, pagamentos e conversas são reapontados.
4. O histórico dos registos fundidos permanece consultável.
5. É gerado evento `CLIENT_MERGED` com autor, motivos e lista de registos.
6. A fusão não apaga dados; apenas consolida a identidade.
7. O telefone duplicado fica associado ao cliente principal; os restantes ficam como contactos secundários, se aplicável.

### 6.5 Agregado familiar

Quando várias pessoas partilham o mesmo telefone:

- o cliente principal é o titular do contacto;
- os restantes são registados como membros do agregado;
- cada membro tem nome e endereço;
- a identificação no WhatsApp é feita pelo telefone e pelo nome indicado na conversa;
- a política de marketing aplica-se ao titular do consentimento.

## 7. Fluxo no Android Entregador

1. O entregador inicia sessão e vê a campanha ativa.
2. Abre **Porta-a-porta**.
3. Preenche o formulário simplificado.
4. O sistema procura duplicados e sugere clientes existentes.
5. O entregador confirma o estado (`PROSPECTO` ou `INTERESSADO`).
6. O cadastro é guardado localmente e entra na `outbox`.
7. A UI mostra “guardado localmente” e, depois, “sincronizado”.
8. Se o servidor detetar duplicado, o registo é ligado ao existente e o entregador é informado.
9. O gestor revê, ativa ou funde no Windows.

### 7.1 Cadastro offline

- O formulário funciona sem rede.
- A data/hora do dispositivo é registada como `occurred_at`.
- A data/hora do servidor é registada na receção.
- O cadastro é marcado como feito offline.
- Se a campanha terminar entretanto, o registo é aceite e marcado `FORA_DA_JANELA`.
- Nunca se perde trabalho de campo por falta de rede.

### 7.2 Limites

- O formulário não permite copiar listas de contactos do telemóvel.
- Não há importação em massa pelo entregador.
- O acesso é limitado às zonas e à campanha atribuída.
- O histórico de cadastros do entregador fica visível para auditoria.

## 8. Interface de gestão

### 8.1 Windows Gestão

- Lista de campanhas e respetiva configuração.
- Lista de cadastros por campanha, entregador, zona e estado.
- Fila de revisão de duplicados e cadastros fora da janela.
- Ficha do cliente com origem do cadastro e evidências.
- Ações: ativar, inativar, fundir, corrigir dados, registar consentimento.
- Mapa por zona, se houver geolocalização.
- Exportação PDF/CSV.

### 8.2 Android Gestão

- Consulta e ativação de clientes, se o perfil tiver permissão.
- Revisão de duplicados.
- Sem configuração de campanhas.

## 9. Consentimento e privacidade

- O consentimento operacional é necessário para contacto sobre entregas.
- O consentimento de marketing é separado e opcional.
- O texto apresentado é versionado; guarda-se a versão aceite.
- O cliente pode retirar o consentimento de marketing a qualquer momento.
- A retirada não apaga o histórico; impede novas campanhas.
- Dados de localização e fotografia são opcionais e têm prazo de retenção.
- O acesso aos dados é limitado por perfil.

## 10. Métricas

- Cadastros por campanha, entregador e zona.
- Cadastros por dia e hora.
- Duplicados detetados e resolvidos.
- Conversão `PROSPECTO → INTERESSADO → ATIVO`.
- Tempo médio até ativação.
- Cadastros fora da janela.
- Cobertura por zona.
- Qualidade dos dados (telefone inválido, endereço incompleto).

## 11. Critérios de aceitação

1. **Ativação** — o gestor ativa uma campanha; o entregador autorizado vê o modo porta-a-porta após sincronizar.
2. **Formulário** — o cadastro exige nome, telefone, quadra, tipo de residência e referência; campos condicionais aparecem corretamente.
3. **Sem encomenda** — após o cadastro, não existe encomenda criada automaticamente.
4. **Duplicado por telefone** — ao introduzir um telefone existente, o sistema mostra o cliente e impede o duplicado.
5. **Offline** — o cadastro é guardado sem rede e sincronizado depois, sem duplicação.
6. **Fora da janela** — um cadastro feito após o fim da campanha é aceite e marcado para revisão.
7. **Ativação** — o entregador não consegue ativar um cliente; o gestor consegue.
8. **Fusão** — ao fundir dois clientes, os registos operacionais são reapontados e o histórico mantém-se.
9. **Consentimento** — marketing só é enviado com consentimento específico.
10. **Rastreabilidade** — cada cadastro identifica campanha, entregador, dispositivo, hora do dispositivo e hora do servidor.
11. **Revisão** — duplicados prováveis aparecem na fila de revisão do Windows.
12. **Privacidade** — a lista de contactos do telemóvel não é acedida.

## 12. Decisões em aberto deste módulo

| ID | Questão | Proposta |
|---|---|---|
| P1 | Código de cliente automático ou manual? | Automático e sequencial na ativação; UUID interno. |
| P2 | NIF é obrigatório? | Não no porta-a-porta; opcional na ficha completa. |
| P3 | Um cliente pode ter vários endereços? | Sim, mas o porta-a-porta captura o principal. |
| P4 | Cliente inativo mantém histórico e garrafões? | Sim; o histórico nunca é apagado. |
| P5 | Eliminação de cliente? | Apenas lógica, com auditoria; nunca física. |
| P6 | Tabela de preços por cliente ou global? | Global com exceções por cliente, validada pelo gestor. |
| P7 | Subscrições geram encomendas automaticamente? | Sim: cada ciclo gera entregas sem entregador na data correspondente; o job diário atribui as já devidas ao entregador padrão. |
| P8 | Telefone partilhado é permitido por omissão? | Não; exige agregado familiar com justificação. |
