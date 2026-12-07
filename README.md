# Jolaju

![Jolaju](images/Glossy%20Blue%20Eagle%20JOLAJU%20Logo.png)

Sistema de distribuição de água: gestão administrativa no Windows e Android, operações de rua no Android e uma API central que concentra regras de negócio, sincronização e integrações.

## Componentes

| Componente | Pasta | Estado |
|---|---|---|
| API central — Spring Boot 4.2 / Java 21 | [`jolajuBackend/`](jolajuBackend/) | Fundação e módulo de clientes implementados |
| App Android — Entregador (Flutter) | [`JolajuEntregador/`](JolajuEntregador/) | Interface offline com SQLite; integração com a API real pendente |
| App Windows — Gestão (Flutter) | [`jolajuGestaoWin/`](jolajuGestaoWin/) | Por iniciar |
| App Android — Gestão (Flutter) | [`jolajuGestaoAnd/`](jolajuGestaoAnd/) | Por iniciar |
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
- Registo imutável de eventos operacionais com ator, dispositivo, data/hora e idempotência.
- Códigos legíveis (`CLI-000001`) e migrações Flyway.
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

## Próximos passos

1. Encomendas, entregas e recolhas com histórico imutável.
2. Movimentos de garrafões e saldos derivados.
3. Financeiro: entradas, saídas e contas a pagar recorrentes.
4. Central de Comunicação WhatsApp (inbox, templates, campanhas e consentimento).
5. Integração real do Android Entregador com a API e início das apps de gestão.
