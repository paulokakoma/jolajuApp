# Especificação funcional — Jolaju

**Versão:** 0.1 (rascunho para validação)  
**Data:** 2026-12-07  
**Estado:** em revisão  
**Âmbito:** histórico operacional, controlo de garrafões, cadastro porta-a-porta, Central de Comunicação WhatsApp e financeiro (entradas, saídas e contas a pagar).

## Objetivo

Fixar os requisitos funcionais dos novos módulos antes do desenho da base de dados e da API, evitando alterações estruturais durante a implementação.

## Stack tecnológica

| Componente | Tecnologia |
|---|---|
| API central | Spring Boot / Java 21 |
| Base de dados central | PostgreSQL |
| Base de dados local | SQLite |
| Cache/coordenação | Redis |
| Empacotamento | Docker |
| Gestão desktop | Windows — Flutter, offline-first |
| Gestão móvel | Android — Flutter, app separada |
| Operações de rua | Android — Flutter, offline-first |

Detalhe em [04-stack-tecnologica.md](04-stack-tecnologica.md).

## Documentos

| Documento | Conteúdo |
|---|---|
| [00-arquitetura-transversal.md](00-arquitetura-transversal.md) | Princípios, registo de eventos, sincronização, rastreabilidade e impacto no código atual |
| [01-historico-garrafoes.md](01-historico-garrafoes.md) | Histórico integral das operações e controlo de garrafões |
| [02-porta-a-porta.md](02-porta-a-porta.md) | Cadastro de clientes porta-a-porta |
| [03-whatsapp.md](03-whatsapp.md) | Central de Comunicação e integração WhatsApp Business |
| [04-stack-tecnologica.md](04-stack-tecnologica.md) | Componentes, armazenamento, Docker, segurança e empacotamento |
| [05-financeiro.md](05-financeiro.md) | Entradas, saídas, contas a pagar e alertas |
| [decisoes-abertas.md](decisoes-abertas.md) | Decisões que faltam fechar, com recomendação |

## Convenções

- **Deve** = requisito obrigatório.
- **Pode** = funcionalidade opcional ou parametrizável.
- **Proposta** = decisão ainda não validada pelo negócio.
- Terminologia oficial: **garrafão** (não “galão”), **entregador**, **cliente**, **encomenda**, **entrega**, **operação**.
- Datas e horas são registadas em UTC e apresentadas em `Africa/Luanda`.
- Valores monetários em **AOA**, com duas casas decimais.
- Identificadores técnicos em UUID; códigos legíveis para pessoas são separados.

## Regras transversais já assumidas

1. **Histórico imutável.** Operações confirmadas não são apagadas nem alteradas. Correções geram eventos ou movimentos de estorno/ajuste auditáveis.
2. **Sincronização centralizada.** Toda a operação dos clientes (Windows, Android Gestão e Android Entregador) é enviada ao sistema central com chave de idempotência, evitando duplicações.
3. **Rastreabilidade.** Cada operação identifica utilizador, dispositivo, data/hora, resultado e entidade afetada.
4. **Offline primeiro.** Windows Gestão e Android Entregador podem trabalhar sem rede; as operações ficam numa fila local e sincronizam quando houver ligação.
5. **Saldos derivados.** Os saldos de garrafões resultam dos movimentos, nunca de um contador substituído manualmente.
6. **Uma encomenda, uma entrega.** A entrega parcial terá regra explícita para não violar este modelo.
7. **Porta-a-porta não cria encomenda.** O cadastro cria um cliente/prospecto; a encomenda só nasce de adesão ou pedido efetivo.
8. **WhatsApp é transversal.** A Central de Comunicação liga-se a clientes, encomendas, entregas, pagamentos e campanhas.
9. **PostgreSQL é a fonte de verdade.** SQLite é local/offline; Redis é cache e coordenação, nunca depósito único de dados críticos.
10. **Os clientes não acedem diretamente à base de dados.** Toda a comunicação passa pela API Spring.
11. **Sem sincronização direta entre dispositivos.** SQLite ↔ SQLite não existe; o percurso é sempre cliente → API → PostgreSQL.
12. **Sem módulo de Caixa.** Não existe tesouraria/fecho de caixa.
13. **Sem faturação.** O Financeiro registra apenas entradas e saídas efetivas, sem faturas nem contas correntes de clientes.
14. **Contas a pagar são compromissos, não despesas.** São registadas uma vez e podem ser recorrentes; o alerta é definido pelo gestor; só o pagamento gera uma saída.
15. **O saldo acumulado é efetivo.** Resulta de entradas recebidas menos saídas pagas; não inclui valores previstos nem dívidas de clientes.

## Como validar

Para cada decisão em [decisoes-abertas.md](decisoes-abertas.md), indicar **FECHADA** ou apresentar a alternativa. As decisões marcadas como **proposta** são a recomendação técnica para acelerar o desenho.
