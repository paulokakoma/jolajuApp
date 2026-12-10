# Design system Jolaju

**Versão:** 1.0 · **Material 3** · **Flutter 3.27+**
Documento normativo. Qualquer valor usado nas apps deve existir em [tokens.json](tokens.json) ou no tema [flutter-theme.dart](flutter-theme.dart).

---

## 1. Camadas do sistema

```text
Primitivos        →  valores únicos (azul 500, espaço 16, raio 12)
Tokens semânticos →  papéis (primary, surface, textMuted, danger)
Componentes       →  botões, campos, cartões, tabelas
Ecrãs             →  composição segundo ecras.md
```

Os ecrãs nunca usam primitivos. Usam papéis. Um cartão não é “branco”: é `surface`. Um texto secundário não é “cinza”: é `textMuted`.

## 2. Cor

### 2.1 Princípio 60/30/10

- **60%** superfícies neutras (canvas, surface, surfaceContainer).
- **30%** tinta e estrutura (texto, ícones, divisores).
- **10%** azul de marca e estados semânticos.
- O ciano do logo é **acento**, nunca fundo de área grande.

### 2.2 Marca

| Token | Claro | Escuro | Uso |
|---|---|---|---|
| `brand.primary` | `#0B63E5` | `#6EA8FF` | Ação principal, seleção, links, foco |
| `brand.primaryHover` | `#0A57CC` | `#8AB8FF` | Hover de botões e itens |
| `brand.primaryPressed` | `#084BB3` | `#5B96E8` | Pressão |
| `brand.onPrimary` | `#FFFFFF` | `#06122A` | Texto/ícone sobre primário |
| `brand.primaryContainer` | `#E3EDFF` | `#14366E` | Fundo de seleção suave, chips informativos |
| `brand.onPrimaryContainer` | `#08245C` | `#D6E4FF` | Texto sobre o contentor |
| `brand.deep` | `#071C4A` | `#050B16` | Gradiente de marca, chrome escuro |
| `brand.deepAlt` | `#0A2A78` | `#0A1B3D` | Gradiente de marca |
| `brand.aqua` | `#06C0FA` | `#4FD1F0` | Acento gráfico, séries de dados, brilho |
| `brand.aquaInk` | `#0A739C` | `#4FD1F0` | Texto/ícone aqua acessível |
| `brand.aquaContainer` | `#DDF4FC` | `#0B3A48` | Fundo de destaque aqua |
| `brand.onAquaContainer` | `#063B4E` | `#C8F3FF` | Texto sobre contentor aqua |

**Gradiente de marca** (apenas hero de login/dashboard e ilustração de onboarding):

```text
linear-gradient(135deg, #071C4A 0%, #0A2A78 48%, #0B63E5 100%)
```

Nunca usar gradiente em tabelas, formulários, barras de navegação ou cartões de conteúdo.

### 2.3 Superfícies e tinta

| Token | Claro | Escuro | Uso |
|---|---|---|---|
| `surface.canvas` | `#F5F8FC` | `#080D17` | Fundo da aplicação |
| `surface.default` | `#FFFFFF` | `#0E1526` | Cartões, tabelas, barras |
| `surface.subtle` | `#FAFCFF` | `#121B2D` | Linhas alternadas, cabeçalhos de tabela |
| `surface.sunken` | `#EEF3F9` | `#0A1120` | Zonas recuadas, fundo de campos |
| `surface.container` | `#E9F0F8` | `#162238` | Contentores de agrupamento |
| `surface.containerHigh` | `#DFE9F4` | `#1C2A42` | Hover de item, seleção neutra |
| `surface.inverse` | `#0B1B33` | `#E6EDF7` | Snackbar, tooltip |
| `surface.scrim` | `rgba(7,20,40,0.48)` | `rgba(0,0,0,0.64)` | Diálogos e drawers |
| `border.subtle` | `#E1E9F2` | `#24334A` | Divisores |
| `border.default` | `#C9D6E5` | `#34455F` | Contornos de cartões e campos |
| `border.strong` | `#A9BACE` | `#4A5D78` | Ênfase, estado hover |
| `text.strong` | `#0B1B33` | `#E6EDF7` | Títulos, valores, nomes |
| `text.body` | `#334155` | `#C3D0E2` | Corpo de texto |
| `text.muted` | `#5A6B82` | `#93A4BC` | Legendas, metadados |
| `text.disabled` | `#8A99AB` | `#617187` | Apenas desativado |
| `text.link` | `#0A57CC` | `#8AB8FF` | Links em texto corrido |
| `text.onBrand` | `#FFFFFF` | `#06122A` | Sobre primário/estados fortes |

### 2.4 Semântica

Cada estado tem quatro peças: `ink` (texto/ícone), `container` (fundo suave), `border` e `strong` (texto sobre contentor).

| Estado | `ink` claro | `container` | `border` | `strong` | Equivalente escuro |
|---|---|---|---|---|---|
| Sucesso | `#15803D` | `#DCFCE7` | `#A7E3BC` | `#14532D` | ink `#4ADE80`, container `#0F3320` |
| Aviso | `#B45309` | `#FEF3C7` | `#F5D48A` | `#78350F` | ink `#FBBF24`, container `#3A2A08` |
| Perigo | `#B91C1C` | `#FEE2E2` | `#F5B5B5` | `#7F1D1D` | ink `#F87171`, container `#3B1215` |
| Informação | `#0369A1` | `#E0F2FE` | `#A8D8F5` | `#0C4A6E` | ink `#60A5FA`, container `#102A4C` |
| Neutro | `#475569` | `#EEF2F7` | `#CBD5E1` | `#1E293B` | ink `#A9BACF`, container `#1C2A42` |

Contrastes medidos (texto sobre fundo):

| Par | Rácio | AA normal | AA grande |
|---|---|---|---|
| `text.strong` / branco | 17,23:1 | Sim | Sim |
| `text.body` / branco | 10,35:1 | Sim | Sim |
| `text.muted` / canvas | 5,11:1 | Sim | Sim |
| `primary` / branco | 5,34:1 | Sim | Sim |
| branco / `primary` | 5,34:1 | Sim | Sim |
| `aquaInk` / branco | 5,32:1 | Sim | Sim |
| Sucesso / branco | 5,02:1 | Sim | Sim |
| Aviso / branco | 5,02:1 | Sim | Sim |
| Perigo / branco | 6,47:1 | Sim | Sim |
| Informação / branco | 5,93:1 | Sim | Sim |
| `onPrimaryContainer` / `primaryContainer` | 12,58:1 | Sim | Sim |
| Escuro: `text.strong` / surface | 15,44:1 | Sim | Sim |
| Escuro: `text.muted` / surface | 7,17:1 | Sim | Sim |
| Escuro: `primary` / surface | 7,55:1 | Sim | Sim |

O ciano puro `#06C0FA` **não passa AA** com texto pequeno sobre branco (2,1:1). Só pode ser usado em:
- traços de gráficos ≥ 3 px;
- ícones decorativos ≥ 24 px sem texto associado;
- brilho/realce sem informação;
- fundos com texto escuro `#063B4E` (8,9:1).

### 2.5 Mapa de estados de domínio

| Domínio | Estado | Componente | Cores |
|---|---|---|---|
| Entrega | Por efetuar / Pendente | Chip aviso | `warning` |
| Entrega | Entregue | Chip sucesso | `success` |
| Entrega | Não realizada | Chip perigo | `danger` |
| Entrega | Reagendada | Chip informação | `info` |
| Encomenda | Rascunho | Chip neutro | `neutral` |
| Encomenda | Confirmada | Chip informação | `info` |
| Encomenda | Em preparação | Chip marca | `primary` |
| Encomenda | Em rota | Chip aqua | `aquaInk` / `aquaContainer` |
| Encomenda | Concluída | Chip sucesso | `success` |
| Encomenda | Cancelada | Chip neutro | `neutral` |
| Cliente | Prospecto | Chip neutro | `neutral` |
| Cliente | Interessado | Chip informação | `info` |
| Cliente | Ativo | Chip sucesso | `success` |
| Cliente | Inativo | Chip neutro | `neutral` |
| Conta a pagar | Pendente | Chip neutro | `neutral` |
| Conta a pagar | A vencer | Chip aviso | `warning` |
| Conta a pagar | Vencida | Chip perigo | `danger` |
| Conta a pagar | Paga | Chip sucesso | `success` |
| Conta a pagar | Cancelada | Chip neutro | `neutral` |
| Conversa | Nova | Chip informação | `info` |
| Conversa | Aberta | Chip marca | `primary` |
| Conversa | Pendente | Chip aviso | `warning` |
| Conversa | Resolvida | Chip sucesso | `success` |
| Conversa | Bloqueada | Chip perigo | `danger` |
| Sync | Local / por sincronizar | Badge aviso | `warning` |
| Sync | A sincronizar | Badge informação + spinner | `info` |
| Sync | Sincronizado | Badge sucesso | `success` |
| Sync | Falha | Badge perigo | `danger` |
| Sync | Conflito | Badge perigo + ícone | `danger` |
| Ligação | Online | Ponto sucesso | `success` |
| Ligação | Offline | Ponto neutro | `neutral` |

**Regra:** a cor nunca é o único portador do estado. Todo o chip tem ícone e texto; todo o badge tem `semanticsLabel`.

### 2.6 Cores de dados

Para gráficos e barras. Máximo 5 séries visíveis; acima disso agrupar em “Outros”.

| Série | Claro | Escuro |
|---|---|---|
| 1 | `#0B63E5` | `#6EA8FF` |
| 2 | `#0A739C` | `#4FD1F0` |
| 3 | `#4F46E5` | `#A5B4FC` |
| 4 | `#0F766E` | `#5EEAD4` |
| 5 | `#B45309` | `#FBBF24` |
| 6 | `#B91C1C` | `#F87171` |
| 7 | `#6D28D9` | `#C4B5FD` |
| 8 | `#64748B` | `#94A3B8` |

- Entradas: sucesso (`#15803D` / `#4ADE80`).
- Saídas: perigo (`#B91C1C` / `#F87171`).
- Saldo: primário (`#0B63E5` / `#6EA8FF`).
- Previsão / pendente: aviso tracejado (`#B45309` / `#FBBF24`).

---

## 3. Tipografia

### 3.1 Família

Estratégia **system UI**, sem dependências externas:

| Plataforma | Família |
|---|---|
| Windows | Segoe UI Variable / Segoe UI |
| Android | Roboto |
| Fallback | Noto Sans, Arial, sans-serif |

O `ThemeData` não fixa `fontFamily`, para herdar a fonte nativa. Se no futuro for aprovada uma fonte de marca (ex.: Inter), aplica-se globalmente num único ponto e mantém-se a escala abaixo.

**Números:** usar `FontFeature.tabularFigures()` em tabelas, valores monetários, contadores, códigos de garrafão e datas alinhadas. Nunca usar fonte condensada.

### 3.2 Escala

Base 4 px. Line-height sempre múltiplo de 4.

| Token | Peso | Tamanho / linha | Uso | Desktop | Mobile |
|---|---|---|---|---|---|
| `display` | 800 | 40 / 48 | Número hero de saldo (raro) | 40 | 36 |
| `headline.lg` | 700 | 32 / 40 | Título de página | 32 | 28 |
| `headline.md` | 700 | 28 / 36 | Título de secção grande | 28 | 24 |
| `headline.sm` | 700 | 24 / 32 | Título de diálogo, login | 24 | 22 |
| `title.lg` | 600 | 20 / 28 | Título de cartão, AppBar | 20 | 20 |
| `title.md` | 600 | 18 / 26 | Subtítulo de secção | 18 | 18 |
| `title.sm` | 600 | 16 / 24 | Nome em lista, cabeçalho de tabela | 16 | 16 |
| `body.lg` | 400 | 16 / 24 | Corpo principal, formulários | 15–16 | 16 |
| `body.md` | 400 | 14 / 22 | Corpo secundário, tabelas | 14 | 14 |
| `body.sm` | 400 | 13 / 20 | Metadados densos | 13 | 13 |
| `label.lg` | 600 | 14 / 20 | Botões, tabs | 14 | 14 |
| `label.md` | 600 | 13 / 18 | Chips, legendas de campo | 13 | 13 |
| `label.sm` | 600 | 12 / 16 | Cabeçalho de tabela, badges | 12 | 12 |
| `caption` | 400 | 12 / 16 | Texto auxiliar, timestamps | 12 | 12 |
| `micro` | 600 | 11 / 14 | Contadores, overline | 11 | 11 |
| `mono` | 500 | 13 / 20 | Códigos de garrafão, referências | 13 | 13 |

`mono` usa `Roboto Mono`/`Consolas` com fallback; apenas para códigos, nunca para texto corrido.

### 3.3 Regras

1. **Máximo 3 níveis tipográficos por ecrã** (ex.: headline + title + body).
2. **Nunca menos de 12 px** em texto de interface. 11 px apenas em overline/micro com peso 600 e maiúsculas, nunca em parágrafos.
3. **Comprimento de linha:** 60–75 caracteres em texto corrido; máximo 680 px de largura.
4. **Negrito** para hierarquia, não para ênfase aleatória no meio de parágrafos.
5. **MAIÚSCULAS** apenas em overline/`label.sm` (cabeçalhos de tabela), com `letterSpacing: 0.4`.
6. **Não justificar texto.** Alinhamento à esquerda.
7. **Números negativos** sempre com sinal `−` (menos tipográfico) e cor semântica; nunca só parênteses.
8. **Valores monetários:** `12 500,00 AOA` com espaço fino como separador de milhares e vírgula decimal. Em tabelas estreitas, `12 500,00` com `AOA` no cabeçalho da coluna.
9. **Escala de texto do sistema:** suportar 200% sem corte; usar `TextScaler` e layouts que quebram linha.
10. **Truncagem:** proibida em nomes de cliente e valores; permitida em descrições com `maxLines: 2` e tooltip com o texto completo.

---

## 4. Espaçamento

Base **4 px**. A escala substitui valores arbitrários.

| Token | px | Uso típico |
|---|---|---|
| `space.0` | 0 | — |
| `space.1` | 4 | Ícone ↔ texto, ajuste ótico |
| `space.2` | 8 | Gaps internos, entre chip e label |
| `space.3` | 12 | Padding de célula, gap entre campos |
| `space.4` | 16 | Padding padrão de cartão, margem mobile |
| `space.5` | 20 | Padding de cartão grande |
| `space.6` | 24 | Secções, margem desktop |
| `space.8` | 32 | Entre blocos, topo de página |
| `space.10` | 40 | Separadores de secção grandes |
| `space.12` | 48 | Espaço antes de ação principal |
| `space.16` | 64 | Hero, ecrãs vazios |
| `space.20` | 80 | Respiro de login |

**Regras:**
- Conteúdo de cartão: 16 px (mobile) / 20 px (desktop).
- Entre cartões: 12 px (mobile) / 16 px (desktop).
- Entre secções: 24 px (mobile) / 32 px (desktop).
- Margem lateral: 16 px mobile, 24 px tablet, 32 px desktop.
- Nunca usar 5, 7, 10, 14, 18, 22 px.

---

## 5. Raios

| Token | px | Uso |
|---|---|---|
| `radius.xs` | 4 | Badge, tag minúscula |
| `radius.sm` | 8 | Chip, input pequeno |
| `radius.md` | 12 | Campos, botões, células destacadas |
| `radius.lg` | 16 | Cartões, listas, painéis |
| `radius.xl` | 20 | Hero, bottom sheet, diálogo |
| `radius.2xl` | 24 | Contentor de login, modal grande |
| `radius.pill` | 999 | Chips de estado, avatares, badges |

**Regras:** raio de cartão 16; raio interno de imagem = raio externo − padding. Não misturar 8 e 20 no mesmo grupo. Botões usam 12; botões pill apenas em ações compactas de filtro.

---

## 6. Elevação e sombras

Sombras com tinta azul-escura, nunca preto puro. No escuro, a elevação é comunicada por **superfície mais clara**, não por sombra.

| Nível | Claro | Escuro | Uso |
|---|---|---|---|
| `elevation.0` | nenhuma | nenhuma | Tabelas, cartões sobre canvas |
| `elevation.1` | `0 1px 2px rgba(11,27,51,0.06), 0 1px 3px rgba(11,27,51,0.04)` | `surface.container` | Cartão interativo |
| `elevation.2` | `0 2px 4px rgba(11,27,51,0.08), 0 4px 12px rgba(11,27,51,0.06)` | `surface.containerHigh` | Dropdown, popover, AppBar sticky |
| `elevation.3` | `0 8px 24px rgba(11,27,51,0.12), 0 2px 6px rgba(11,27,51,0.08)` | `surface.containerHighest` | Diálogo, bottom sheet, drawer |
| `elevation.4` | `0 16px 48px rgba(11,27,51,0.18)` | igual | Modal de ecrã inteiro, comando |

Proibido: sombra em botões, chips, inputs, texto ou ícones. Proibido `BoxShadow` preto com opacidade > 0.12.

---

## 7. Iconografia

- **Conjunto:** Material Symbols Rounded (incluído no Flutter via `Icons`), estilo *outlined* por omissão; *filled* para seleção e estados.
- **Tamanhos:** 16 (inline denso), 20 (padrão em listas), 24 (ações e navegação), 28 (destaque), 32–48 (empty state/ilustração funcional).
- **Espessura ótica:** 20–24 px; não misturar 18 e 22 no mesmo grupo.
- **Cor:** herda `text.body` ou `text.muted`; ativo em `primary`; estados usam a cor semântica.
- **Ícones funcionais têm sempre tooltip** no Windows e `semanticsLabel` no Android.
- **Nunca usar emoji** como ícone.

Mapa de ícones (Material):

| Conceito | Ícone |
|---|---|
| Dashboard | `space_dashboard_outlined` / `space_dashboard` |
| Clientes | `groups_outlined` / `groups` |
| Encomendas | `receipt_long_outlined` / `receipt_long` |
| Entregas | `local_shipping_outlined` / `local_shipping` |
| Garrafões | `water_drop_outlined` / `water_drop` |
| Financeiro | `account_balance_wallet_outlined` / `account_balance_wallet` |
| Contas a pagar | `event_note_outlined` / `event_note` |
| WhatsApp | `chat_outlined` / `chat` |
| Histórico / sync | `sync_outlined` / `sync` |
| Configurações | `settings_outlined` / `settings` |
| Offline | `cloud_off_outlined` |
| Online | `cloud_done_outlined` |
| Sincronizado | `check_circle_outline` / `check_circle` |
| Falha de sync | `error_outline` |
| Conflito | `sync_problem_outlined` |
| Porta-a-porta | `door_front_door_outlined` |
| Telefone | `phone_outlined` |
| Localização | `place_outlined` |
| Adicionar | `add_rounded` |
| Pesquisar | `search_rounded` |
| Filtrar | `filter_list_rounded` |
| Exportar | `file_download_outlined` |
| Anexo | `attach_file_rounded` |
| Nota interna | `sticky_note_2_outlined` |
| Modelo de mensagem | `quickreply_outlined` |
| Alerta | `notifications_active_outlined` |

---

## 8. Grid e layout

### 8.1 Breakpoints

| Token | Largura | Nome | Navegação | Colunas | Margem | Gutter |
|---|---|---|---|---|---|---|
| `bp.compact` | < 600 px | Compacto | Bottom nav | 4 | 16 | 12 |
| `bp.medium` | 600–1023 px | Médio | Rail 80 px | 8 | 24 | 16 |
| `bp.expanded` | 1024–1439 px | Expandido | Sidebar 248 px | 12 | 32 | 20 |
| `bp.large` | ≥ 1440 px | Grande | Sidebar 248 px | 12 | 32 | 24 |

- Conteúdo máximo: **1440 px** (Windows), centrado se o ecrã for maior.
- Formulários: largura máxima **640 px**; formulários de duas colunas até 960 px.
- Tabelas: ocupam toda a largura disponível; nunca centrar.
- Inbox WhatsApp: três painéis com larguras fixas (ver [ecras.md](ecras.md#9-whatsapp-inbox)).
- Sidebar colapsável: 248 px ↔ 80 px; o estado é memorizado por utilizador.

### 8.2 Estrutura Windows

```text
┌──────────────┬──────────────────────────────────────────────┐
│ Sidebar 248  │ Topbar 64: título · pesquisa · sync · perfil │
│              ├──────────────────────────────────────────────┤
│ Logo 140     │ Conteúdo: padding 32, gap 24                 │
│ Nav          │ ┌──────────────────────────────────────────┐ │
│ ...          │ │ Tabela / painéis                         │ │
│              │ └──────────────────────────────────────────┘ │
│ Perfil       │                                              │
└──────────────┴──────────────────────────────────────────────┘
```

- Topbar fixa; sidebar fixa; apenas o conteúdo faz scroll.
- Ações de página alinhadas à direita do título, na topbar ou numa barra de ação de 56 px.
- Filtros em barra própria de 56 px, imediatamente acima da tabela.
- Nunca duplicar a mesma ação na topbar e na barra de filtros.

### 8.3 Estrutura Android

```text
┌──────────────────────────────┐
│ AppBar 56: título · sync · ⋮ │
├──────────────────────────────┤
│ Banner ligação (se offline)  │
│ Conteúdo: padding 16, gap 12 │
│                              │
│                              │
├──────────────────────────────┤
│ Bottom nav 80 (3–5 itens)    │
└──────────────────────────────┘
```

- AppBar 56 + status bar nativa; nunca 64.
- Ações destrutivas ficam no fundo do conteúdo, não na AppBar.
- Formulários longos usam *sticky footer* com ação principal de 52 px de altura.
- O teclado nunca cobre o campo em foco; usar `resizeToAvoidBottomInset: true` e scroll.
- `SafeArea` obrigatória em notch e gestos.

### 8.4 Alinhamento

- Rótulos e valores de tabela alinhados à esquerda; números à direita; chips e ações centrados.
- Cabeçalho de tabela alinhado com o conteúdo da coluna.
- Um único eixo de alinhamento por cartão.
- Gaps sempre da escala; nunca `spaceBetween` para simular colunas.

---

## 9. Densidade: Windows vs Android

| Elemento | Windows (rato/teclado) | Android (toque) |
|---|---|---|
| Altura de botão | 36 px (sm), 40 px (md), 44 px (lg) | 48 px (md), 52 px (lg) |
| Altura de campo | 40 px | 52 px |
| Altura de linha de tabela | 44 px (densa), 48 px (padrão) | — |
| Item de lista | 48–56 px | 64–72 px |
| Ícone de navegação | 20–22 px | 24 px |
| Alvo mínimo | 32 × 32 px (40 recomendado) | 48 × 48 dp |
| Padding de cartão | 20 px | 16 px |
| Gap entre cartões | 16 px | 12 px |
| Fonte base | 14 px | 16 px |
| Tooltip | Sim, em todos os controlos | Apenas `longPress`/`semantics` |
| Hover | Obrigatório | Inexistente |
| Foco por teclado | Obrigatório, 2 px + offset 2 | N/A (D-pad opcional) |
| Menu contextual | Clique direito | `longPress` |
| Scrollbar | Visível, 8 px | Ocasional, 4 px |
| Máximo de ações primárias visíveis | 3 | 1 |

No Windows, usar `VisualDensity.compact`; no Android, `VisualDensity.standard` e `MaterialTapTargetSize.padded`.

---

## 10. Movimento

| Token | Duração | Curva | Uso |
|---|---|---|---|
| `motion.instant` | 100 ms | ease-out | Hover, mudança de cor |
| `motion.fast` | 150 ms | ease-out | Chips, checkbox, tooltip |
| `motion.normal` | 200 ms | cubic-bezier(0.2, 0, 0, 1) | Expansão, bottom sheet pequeno |
| `motion.slow` | 300 ms | cubic-bezier(0.2, 0, 0, 1) | Transição de página, drawer |
| `motion.emphasis` | 400 ms | cubic-bezier(0.2, 0, 0, 1) | Entrada de painel, skeleton → conteúdo |

- Respeitar `MediaQuery.disableAnimations` / `reduce motion`: substituir por cortes instantâneos.
- Sem animações em loop, exceto spinner de sync e shimmer de skeleton.
- Sem parallax, sem bounce, sem confetti.

---

## 11. Acessibilidade

### 11.1 Contraste

- Texto normal: **≥ 4,5:1**.
- Texto grande (≥ 18,66 px bold ou ≥ 24 px): **≥ 3:1**.
- Componentes de UI, ícones informativos e limites de foco: **≥ 3:1** contra o fundo adjacente.
- Texto sobre imagem: proibido sem camada de proteção com contraste medido.
- Verificações automáticas no CI com `flutter_test` + `meetsGuideline(textContrastGuideline)`.

### 11.2 Foco e teclado (Windows)

- Anel de foco: **2 px `#0B63E5`** com **offset 2 px** (no escuro `#6EA8FF`).
- Foco nunca depende apenas de mudança de cor de fundo.
- Ordem de tabulação segue a ordem visual; `FocusTraversalGroup` explícito em formulários e tabelas.
- `Enter` submete; `Esc` fecha diálogo; `Ctrl+S` guarda; `Ctrl+F` pesquisa; `Ctrl+N` novo registo.
- Atalhos documentados num menu “Ajuda → Atalhos”.
- Tabelas navegáveis com setas; `Home`/`End`; `Page Up`/`Page Down`.
- `Semantics` obrigatório em botões de ícone, badges, gráficos e estados.

### 11.3 Toque (Android)

- Alvo mínimo **48 × 48 dp**, mesmo que o ícone tenha 24 dp.
- Espaçamento mínimo entre alvos: 8 dp.
- Ações destrutivas não ficam encostadas a ações frequentes.
- Diálogos têm botões empilhados quando o texto é longo; largura total em ecrãs compactos.
- Swipe só como atalho; toda a ação tem alternativa visível.
- Não usar hover como única pista de interação.

### 11.4 Conteúdo

- `textScaler` até 200% sem perda de conteúdo.
- Não transmitir estado só por cor; usar ícone + texto.
- `semanticsLabel` em português europeu, ex.: “3 alterações por sincronizar”.
- Ordem de leitura lógica; `ExcludeSemantics` para ícones decorativos.
- Vídeos/áudio (futuro): legendas. Gráficos: tabela de dados alternativa.

---

## 12. Mapeamento para Flutter

| Token | API Material 3 |
|---|---|
| `brand.primary` | `ColorScheme.primary` |
| `brand.onPrimary` | `ColorScheme.onPrimary` |
| `brand.primaryContainer` | `ColorScheme.primaryContainer` |
| `surface.canvas` | `Scaffold.backgroundColor` |
| `surface.default` | `ColorScheme.surface` |
| `surface.subtle` | `ColorScheme.surfaceContainerLowest` |
| `surface.sunken` | `ColorScheme.surfaceContainerLow` |
| `surface.container` | `ColorScheme.surfaceContainer` |
| `surface.containerHigh` | `ColorScheme.surfaceContainerHigh` |
| `border.subtle` | `DividerTheme.color` |
| `border.default` | `ColorScheme.outlineVariant` |
| `border.strong` | `ColorScheme.outline` |
| `text.strong` | `ColorScheme.onSurface` |
| `text.body` | `ColorScheme.onSurfaceVariant` |
| `text.muted` | `ColorScheme.onSurfaceVariant` com 80% ou token próprio |
| `radius.md` | `InputDecorationTheme.border` |
| `radius.lg` | `CardTheme.shape` |
| `space.4` | `EdgeInsets.all(16)` |
| `elevation.1` | `CardTheme.elevation` = 0 + `BoxShadow` manual, se necessário |

**Regra de ouro:** se um widget precisa de uma cor que não está no `ColorScheme`, a cor deve ser adicionada aos tokens e ao tema — não escrita no widget.

---

## 13. Anti-padrões

| Não fazer | Fazer |
|---|---|
| Azul em todos os botões, incluindo “Cancelar” | Primário para a ação principal; texto/outline para secundária |
| Vermelho em “Eliminar” e também em erros de validação de campo | Vermelho reservado a erro/perigo; validação usa `danger` apenas no campo afetado |
| Cartões com sombra e borda e gradiente | Borda subtil ou sombra nível 1, nunca as três |
| Tabela com 12 colunas no Android | Cartões com 3–4 campos prioritários |
| Números sem unidade | `12 500,00 AOA` ou cabeçalho “Valor (AOA)” |
| “Sync” como texto visível | “Sincronizar” / “Sincronizado” |
| Ícone de gota como logo | Logo oficial; gota só como ícone de garrafão/água |
| Fundo cinzento `#CCCCCC` | `surface.sunken` com tinta azulada |
| Texto cinzento claro em cartão branco | `text.muted` ≥ 4,5:1 |
| Diálogo de erro com um único “OK” | Explicar causa e próximo passo; ação concreta |
