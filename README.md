# Jolaju

![Jolaju](images/Glossy%20Blue%20Eagle%20JOLAJU%20Logo.png)

Sistema de distribuição de água: gestão administrativa no Windows e Android, operações de rua no Android e uma API central que concentra regras de negócio, sincronização e integrações.

## Componentes

| Componente | Pasta | Estado |
|---|---|---|
| API central — Spring Boot 4.2 / Java 21 | [`jolajuBackend/`](jolajuBackend/) | Clientes, catálogo, encomendas, entregas, garrafões, financeiro, utilizadores e sincronização offline |
| App Android — Entregador (Flutter) | [`JolajuEntregador/`](JolajuEntregador/) | Ligado à API: recebe as entregas atribuídas, conclui (com pagamento), falha e remarca; offline com SQLite |
| App Windows — Gestão (Flutter) | [`jolajuGestaoWin/`](jolajuGestaoWin/) | Completa (exceto WhatsApp): painel, clientes, encomendas, entregas, garrafões, financeiro, utilizadores, sincronização offline-first |
| App Android — Gestão (Flutter) | [`jolajuGestaoAnd/`](jolajuGestaoAnd/) | Completa (exceto WhatsApp): painel, entregas, clientes, encomendas, financeiro, garrafões; escritas em fila offline |
| Especificação funcional | [`docs/especificacao/`](docs/especificacao/) | Rascunho para validação do negócio |

## Arquitetura

```text
Windows Gestão ─┐
Android Gestão ─┼── HTTPS/JSON ──► API Spring ──► PostgreSQL
Android Entregador ─┘                 │
                                      ├──► Redis
                                      └──► WhatsApp Business API
```

- **PostgreSQL** é a fonte de verdade.
- **SQLite** existe apenas nos clientes, para trabalho offline.
- **Redis** apoia cache, sessões, idempotência e coordenação.
- Não existe sincronização direta SQLite ↔ SQLite: tudo passa pela API.
- Não existem módulos de Caixa, faturação, compras/fornecedores nem integração com periféricos.
- O histórico operacional e os movimentos de garrafões são imutáveis; correções são eventos de estorno/ajuste.

## API — o que já funciona

- Login com JWT, *refresh token* rotativo e logout com revogação.
- Perfis `ADMIN`, `MANAGER`, `FINANCE`, `WAREHOUSE` e `COURIER`.
- Clientes/porta-a-porta: criação, pesquisa, consulta, deteção de telefone duplicado e estados `PROSPECTO → INTERESSADO → ATIVO → INATIVO`.
- Telefones normalizados para `+244XXXXXXXXX`; consentimento operacional obrigatório.
- Catálogo de produtos, encomendas com itens e entregas com atribuição, conclusão total/parcial, falha, remarcação e ocorrências.
- Garrafões: stock, movimentos imutáveis, estornos, saldos, ocorrências e contagens.
- Financeiro: categorias, entradas/saídas imutáveis, estornos, contas a pagar recorrentes, pagamentos e resumo.
- Registo imutável de eventos operacionais com ator, dispositivo, data/hora e idempotência.
- Códigos legíveis (`CLI-000001`, `ENC-000001`, `ENT-000001`, `GAR-000001`) e migrações Flyway `V1`–`V7`.
- Utilizadores: listar, criar (ex.: entregadores), alterar perfis, desativar e repor palavra-passe.
- Alertas de contas a pagar: agendador (arranque e de hora a hora) passa prestações a "A vencer"/"Vencida", gera as prestações recorrentes seguintes e mantém alertas persistidos (`/alerts`: listar, marcar como lido, silenciar com justificação; resolvem-se ao pagar).
- Relatórios (`/reports/{deliveries|financial|payables|clients|bottles}`) e exportações CSV/PDF (`/exports/{tipo}.csv|pdf`), auditadas com `REPORT_EXPORTED`.
- Sincronização offline: `/sync/push` idempotente e `/sync/pull` com cursor (entregadores só recebem entregas, encomendas e clientes).
- Entregas devolvem o nome do cliente e do entregador; lista de todas as contas a pagar em aberto.
- OpenAPI/Swagger, healthchecks e stack Docker completa com proxy Nginx.

Detalhes de execução em [`jolajuBackend/README.md`](jolajuBackend/README.md).

## Arranque rápido

```bash
cd jolajuBackend
cp .env.example .env    # alterar segredos
docker compose up -d --build
BASE_URL=http://localhost:8080 ./scripts/smoke.sh
```

- API: `http://localhost:8080`
- Swagger: `http://localhost:8080/swagger-ui.html`
- Health: `http://localhost:8080/actuator/health`

## Testes

```bash
cd jolajuBackend
export JAVA_HOME=/opt/homebrew/opt/openjdk@21
./mvnw test
cd ../JolajuEntregador
flutter test
```

## Documentação

Começar por [`docs/especificacao/README.md`](docs/especificacao/README.md). As especificações estão marcadas como propostas até validação final do negócio; as decisões em aberto estão em [`docs/especificacao/decisoes-abertas.md`](docs/especificacao/decisoes-abertas.md).

## Circuito Gestão ⇄ Entregador

1. A gestão cria a conta do entregador (Windows › Utilizadores, perfil **Entregador**).
2. A gestão atribui a entrega (na encomenda, ou em Entregas › Atribuir/Trocar).
3. O Entregador recebe-a na sincronização seguinte (automática, de minuto a minuto).
4. O Entregador conclui (com o valor recebido), falha ou remarca; a gestão vê o estado,
   a encomenda concluída e a entrada no financeiro na sincronização seguinte.
5. Remarcações, trocas e cancelamentos feitos na gestão chegam ao Entregador da mesma forma.

Arranque das apps contra a API local:

```bash
# Windows/macOS (gestão) — sincronizar pede login quando não há sessão
cd jolajuGestaoWin && flutter run -d macos
# Android (emulador: 10.0.2.2 = computador; telemóvel: IP do computador)
cd JolajuEntregador && flutter run --dart-define=JOLAJU_API_URL=http://10.0.2.2:8080
cd jolajuGestaoAnd && flutter run --dart-define=JOLAJU_API_URL=http://10.0.2.2:8080/api/v1
```

## Próximos passos

1. Central de Comunicação WhatsApp (inbox, templates, campanhas e consentimento).
