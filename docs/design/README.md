# Sistema de design Jolaju

**Versão:** 1.0
**Data:** 2026-12-07
**Estado:** base para implementação Flutter
**Âmbito:** Windows Gestão, Android Gestão e Android Entregador
**Fonte funcional:** [`docs/especificacao/`](../especificacao/README.md)

Este diretório é a referência visual única das três aplicações. Os programadores Flutter devem consumir os tokens e o tema daqui, em vez de criar cores, espaçamentos ou componentes locais.

| Ficheiro | Conteúdo |
|---|---|
| [README.md](README.md) | Princípios, marca, logo, tom de voz |
| [design-system.md](design-system.md) | Cores, tipografia, espaçamento, grid, acessibilidade |
| [tokens.json](tokens.json) | Tokens prontos para consumo |
| [flutter-theme.dart](flutter-theme.dart) | `ThemeData` Material 3, claro e escuro |
| [componentes.md](componentes.md) | Catálogo de componentes e estados |
| [ecras.md](ecras.md) | Wireframes textuais e hierarquia por ecrã |
| [microcopy.md](microcopy.md) | Terminologia e textos de interface |

---

## 1. Princípios

1. **A operação primeiro.** O ecrã abre no trabalho do dia: entregas por efetuar, alertas de contas a pagar, conversas novas. Indicadores são o resumo; a ação está a um toque.
2. **Offline é normal, não é exceção.** O estado de ligação e de sincronização é sempre visível, mas nunca bloqueia o trabalho. Guardar localmente é sucesso, não aviso.
3. **Uma fonte de verdade por ecrã.** Cada número tem um rótulo, uma data de referência e, quando aplicável, a indicação de que é uma projeção local.
4. **Rasto visível.** Ações irreversíveis explicam consequências. Movimentos financeiros, fusões de clientes e estornos mostram autor, data e motivo.
5. **Densidade com respiração.** O Windows mostra mais informação por ecrã; o Android mostra menos por ecrã e maiores alvos de toque. A mesma linguagem, ritmos diferentes.
6. **Sem ruído.** Sem ilustrações decorativas, sem gradientes fora do hero de marca, sem sombras fortes. O azul da marca marca ação e seleção, não decora.
7. **Português europeu, sempre.** Terminologia fixa em [microcopy.md](microcopy.md). “Garrafão”, não “galão”; “ecrã”, não “tela”; “ficheiro”, não “arquivo”.

## 2. Personalidade da marca

A Jolaju distribui água. A marca deve transmitir **frescura, confiança e proximidade operacional** — não tecnologia pela tecnologia.

| Atributo | O que significa na interface | O que evitar |
|---|---|---|
| **Clara** | Frases curtas, um objetivo por ecrã, números legíveis | Jargão técnico, siglas sem expansão |
| **Confiável** | Estados explícitos, histórico visível, confirmações ponderadas | Ações destrutivas fáceis de tocar |
| **Ágil** | Poucos passos, valores pré-preenchidos, teclado numérico | Formulários longos sem progresso |
| **Próxima** | Tratamento direto e respeitoso, linguagem de rua angolana sem gíria forçada | Informalidade excessiva, emojis na UI |
| **Fresca** | Azul vivo, branco limpo, acentos aqua comedidos | Superfícies cinzentas pesadas, azul em tudo |

**Metáfora visual:** água em movimento sob luz — o logo tem brilho vítreo, azul profundo nas penas e um highlight ciano. A UI usa o azul profundo para estrutura, o azul vivo para ação e o ciano apenas como acento de estado ou dado.

## 3. O logo

Ficheiro oficial: [`images/Glossy Blue Eagle JOLAJU Logo.png`](../../images/Glossy%20Blue%20Eagle%20JOLAJU%20Logo.png)

- PNG com transparência, 1535 × 1025 px, águia azul com wordmark **JOLAJU**.
- É o único original. Não recolorir, não redesenhar, não recortar as asas para criar um “ícone” sem aprovação do designer.
- Quando for necessário um símbolo compacto (favicon, ícone de app, avatar), usar um recorte da **cabeça da águia** feito a partir do original, mantendo proporções e transparência. Guardar o derivado em `docs/design/assets/` com o nome `jolaju-mark.png`.

### 3.1 Área de proteção

Definir **X = altura da letra “J” do wordmark** (aprox. 12% da altura total do ficheiro).

- Mínimo de proteção: **1X** em todos os lados.
- Nenhum texto, ícone, botão ou limite de cartão entra nessa área.
- Em cabeçalhos com sidebar, a proteção conta a partir da borda do contentor, não do ecrã.

### 3.2 Tamanhos mínimos

| Aplicação | Largura mínima | Nota |
|---|---|---|
| Lockup completo em ecrã | 120 px | Abaixo disso o wordmark perde legibilidade |
| Lockup completo em impressão | 30 mm | — |
| Marca (cabeça) em barra de topo | 28 px | Altura; usar derivado aprovado |
| Ícone de app Android | 512 × 512 px | Fundo branco ou azul profundo; sem cantos aplicados no ficheiro |
| Favicon / atalho Windows | 64 × 64 px | Usar marca, nunca o lockup |
| Login / splash | 160–220 px de largura | Centrado, com respiração de 32 px |

### 3.3 Fundos permitidos

| Fundo | Permitido | Nota |
|---|---|---|
| Branco `#FFFFFF` | Sim | Preferido |
| Canvas `#F5F8FC` | Sim | Contraste suficiente |
| Azul profundo `#071C4A` | Sim | Usar versão original; o azul claro do logo continua legível |
| Fotografia | Não | Sem versão monocromática aprovada |
| Azul vivo `#0B63E5` | Não | O logo perde contraste |
| Ciano / aqua | Não | Conflito cromático |
| Padrões ou gradientes fortes | Não | Reduz legibilidade |

### 3.4 Usos proibidos

- Esticar, comprimir, rodar ou inclinar o logo.
- Aplicar sombra, contorno, brilho ou opacidade inferior a 100%.
- Alterar a ordem ou o espaçamento entre águia e wordmark.
- Colocar o logo dentro de formas, círculos ou ícones recortados sem autorização.
- Usar o logo como textura de fundo.
- Substituir o logo por um ícone de gota de água. A gota pode ser um ícone funcional (categoria “água”), nunca a identidade.

### 3.5 Aplicação por app

| App | Onde aparece | Tratamento |
|---|---|---|
| Windows Gestão | Topo da sidebar, ecrã de login | Lockup a 140–160 px; sidebar branca; nunca sobre a tabela |
| Android Gestão | Login, “Acerca de” | Lockup a 160 px; barra de topo usa apenas a marca de 28 px |
| Android Entregador | Login, perfil, “Acerca de” | Lockup a 160 px; barra de topo usa marca + nome da app |
| Notificações / ícone | Sistema operativo | Marca sobre fundo branco ou azul profundo |

## 4. Paleta extraída do logo

Extração feita com Python/Pillow sobre os píxeis opacos: quantização, filtro de saturação e *k-means* (7 grupos cromáticos + 5 neutros). Resultados dominantes:

| Hex | Ocorrência | Papel no logo | Uso na UI |
|---|---|---|---|
| `#080E42` | 15,8% cromático | Azul-tinta das penas escuras | Texto forte, fundos escuros, gradiente profundo |
| `#001791` | 20,4% cromático | Azul real profundo | Referência de marca, estados pressionados |
| `#0030D7` | 20,5% cromático | Azul royal | Referência do primário |
| `#036FF6` | 18,5% cromático | Azul vivo | Primário de interface ajustado para contraste |
| `#06C0FA` | 15,0% cromático | Ciano brilhante | Acento decorativo, dados, foco luminoso |
| `#71D2F2` | 6,1% cromático | Ciano gelo | Fundos de destaque muito suaves |
| `#E7E9ED` | 32,8% neutro | Branco com sombra | Superfícies claras |
| `#AAACB4` | 18,9% neutro | Cinza metálico | Ícones desativados, bordas fortes |

O primário final **`#0B63E5`** foi ajustado a partir de `#036FF6` / `#0030D7`: mantém o azul vivo do logo, mas garante **5,34:1** com texto branco (AA para texto normal) e **5,02:1** sobre o canvas. O ciano `#06C0FA` não é usado em texto pequeno; para tinta aqua acessível usa-se `#0A739C` (5,32:1 sobre branco e 5,00:1 sobre o canvas).

## 5. Tom de voz

**Idioma:** português europeu. Registos: operacional e direto.

### 5.1 Regras

1. **Dizer o que aconteceu e o que fazer a seguir.** “Não foi possível sincronizar. Os registos continuam guardados neste dispositivo. Tentar novamente.”
2. **Tratar por “você” implícito, sem o escrever.** “Confirme o número do garrafão.” Em vez de “Você deve confirmar…”.
3. **Voz ativa.** “O gestor ativou o cliente.” Em vez de “O cliente foi ativado pelo gestor.” quando o autor importa.
4. **Números com contexto.** “3 entregas por efetuar”, não “3”.
5. **Nunca culpar o utilizador.** “O telefone já está associado a outro cliente”, não “Telefone inválido”.
6. **Sem humor em erro, dinheiro ou perda de dados.**
7. **Sem emojis** na interface, em notificações ou em mensagens transacionais. O WhatsApp usa texto simples e modelos aprovados.
8. **Capitalização:** frase normal em títulos e botões (“Registar pagamento”). Não usar Title Case Inglês.
9. **Siglas:** expandir na primeira utilização. “IVA” não se aplica; “AOA” aparece sempre junto ao valor.
10. **Datas:** `07/12/2026`; horas `14:30`; datas relativas só quando úteis (“Hoje, 14:30”).

### 5.2 Exemplos

| Contexto | Escrever | Não escrever |
|---|---|---|
| Botão principal | `Guardar cliente` | `Submeter` |
| Ação destrutiva | `Eliminar definitivamente` | `OK` |
| Sucesso offline | `Guardado neste dispositivo. Será sincronizado quando houver ligação.` | `Erro de rede` |
| Estado vazio | `Ainda não há contas a pagar este mês.` | `Nenhum resultado encontrado.` |
| Permissão | `Não tem permissão para registar saídas. Peça ao gestor para lhe dar acesso.` | `Acesso negado.` |

### 5.3 Terminologia obrigatória

Ver tabela completa em [microcopy.md](microcopy.md#1-glossário). Resumo:

| Usar | Evitar |
|---|---|
| garrafão | galão, garrafa |
| entregador | motorista, driver, estafeta |
| encomenda | pedido, ordem |
| entrega | distribuição, rota |
| cliente ativo | cliente válido |
| conta a pagar | dívida, despesa prevista |
| movimento | transação |
| estorno | reversão, cancelamento |
| sincronização | sync |
| palavra-passe | senha |
| ecrã | tela |
| ficheiro | arquivo |
| utilizador | usuário |
| telemóvel | celular |
| registar | cadastrar (preferir “registar”; “cadastro” só no módulo porta-a-porta) |

## 6. Como aplicar

1. Copiar `tokens.json` para o repositório de cada app (ou gerar constantes Dart a partir dele).
2. Colar `flutter-theme.dart` em `lib/core/theme/jolaju_theme.dart`.
3. Envolver `MaterialApp` com `theme: JolajuTheme.light()` e `darkTheme: JolajuTheme.dark()`.
4. No Windows, aplicar `JolajuTheme.desktopDensity(...)` ao tema para reduzir alturas de controlo.
5. Proibir cores literais nos ecrãs: usar `Theme.of(context).colorScheme` ou as constantes `JolajuColors`.
6. Revisão de UI: comparar com [componentes.md](componentes.md) e [ecras.md](ecras.md); nenhum ecrã novo entra sem passar por esta checklist.

### 6.1 Checklist de revisão

- [ ] Usa apenas tokens e componentes documentados.
- [ ] Contraste AA em texto normal e elementos interativos.
- [ ] Alvos de toque ≥ 48 × 48 dp no Android; ≥ 32 × 32 px no Windows.
- [ ] Estado de foco visível em todos os controlos.
- [ ] Estados offline, a sincronizar, sincronizado e falha implementados.
- [ ] Terminologia conforme [microcopy.md](microcopy.md).
- [ ] Nenhum texto cortado a 200% de escala.
- [ ] Datas em `Africa/Luanda`, valores em AOA com duas casas.
- [ ] Logo com área de proteção e tamanho mínimo.
