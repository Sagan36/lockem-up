# Plano de Evolução de Mecânicas, HUD e Game Design · Lock’em Up

> **Documento vivo de arquitetura e design** (baseado na branch `feat/level1-puzzles-npcs-guards`, `map_version: 6` → rumo à `map_version: 7+`).
> **Inspiração principal:** *The Escapists 2* (análise das 7 capturas de referência enviadas) adaptada para a identidade central do **Lock’em Up** — furtividade e fuga **cooperativa online para 2 jogadores assimétricos** (`Navigator` + `Smuggler`) com simulação autoritativa em Python e cliente 2D em Godot 4.8.

---

## 1. Auditoria das Imagens de Inspiração vs. Estado Atual do Lock’em Up

Abaixo está o mapeamento exato de cada elemento observado nas 7 telas de referência comparado ao que já existe hoje em [server/cell_block.py](../server/cell_block.py), [prison_hud.gd](../game/scripts/ui/prison_hud.gd) e [cell_block.json](../game/maps/cell_block.json).

### 1.1 Leitura tela a tela (O que as imagens mostram)

| Ref. | O que aparece na tela de referência | Mecânicas e elementos de UI identificados | Já temos no Lock’em Up? |
| --- | --- | --- | --- |
| **Img 1** *(Jardim / Trabalho)* | Preso trabalhando numa horta cercada (`Fill Hole`), vitais no canto inferior esquerdo (`♥ 100`, `⚡ 100`, `🔦 0`), slot de ferramenta equipada (**Pá/Colher de pedreiro `100%`**), NPC com ícone verde `!` no canto inferior direito, banheiro com vaso/ralo e armário. | • **Emprego/Trabalho prisional** interativo<br>• **Vida (`HP`)**, **Energia (`Stamina`)** e **Heat individual (`0–100`)**<br>• **Durabilidade percentual (`100%`)** visível no ícone da ferramenta equipada<br>• **Marcador de Favor/Missão (`!`)** acima de NPCs<br>• Banheiro/armários utilizáveis (descarte de terra / esconderijo) | **Não.** Temos apenas buff temporário de força (`+STR`), sem HP, sem energia, sem durabilidade, sem empregos e sem ícones `!` sobre NPCs. |
| **Img 2** *(Loja / Refeitório)* | Modal **SHOP** à esquerda com 3 abas superiores (`Perfil`, `Presente`, `Loja`), saldo em moedas (`000`), grade de 6 itens à venda com preço (`065` Martelo, `080` Lingote/Cobre, `110` Suporte metálico, `080` Pé de cabra), aviso *"Cassidy won't sell to you as they have a low opinion of you"*, hotbar de **6 slots** embaixo, **Minimapa** no topo direito com relógio (`19:30`), camada (`1`), fase (`Dinner Time`) e **5 estrelas**. | • **Economia com Dinheiro (`$`)**<br>• **Loja de presos (Mercado Negro)** com estoque e preços<br>• **Opinião/Reputação de NPCs** que bloqueia ou libera comércio<br>• **Sistema de Presentes** para melhorar opinião<br>• **Inventário de 6 slots** + modal com abas não-bloqueante<br>• **Minimapa tático ao vivo** + relógio digital + indicador de andar + 5 estrelas | **Parcial (mínimo).** Temos apenas `Favors` (sinuca → briga), inventário fixo de `2 bolsos + 1 carga pesada`, heat `1–5` em barras e rotina de 3 fases. **Não** temos dinheiro, loja, opinião, presentes, 6 slots nem minimapa. |
| **Img 3** *(Fuga / Tensão)* | Jogador escondido com `♥ 59`, `⚡ 100`, **Heat individual `98` em vermelho**, guarda buscando com balão (*"Oh I'll find 'em..."*), minimapa com **barra de contagem regressiva (`04:37 · TIME LEFT`)**. | • **Heat individual (`0–100`)** com destaque visual crítico (vermelho) separado do alerta global<br>• **Dano real** reduzindo HP<br>• **Temporizador de janela/evento** integrado ao minimapa | **Parcial.** Temos suspeita no guarda (barra acima dele) e captura instantânea; não temos HP nem heat individual persistente por jogador. |
| **Img 4** *(Subsolo / Mineração)* | Mapa **subterrâneo** escuro iluminado por tochas, carrinho de minério sobre trilhos, escoras de madeira, jogador segurando **Picareta `100%`** (`⚡ 97`), minimapa com badge **`-1`** (subsolo) e **5 estrelas douradas acesas** com ícones de escalonamento abaixo (guardas extras, cães, tropa de choque). | • **Camada Subterrânea jogável (`Layer -1`)** ao entrar no buraco<br>• **Mineração bloco-a-bloco** com picareta/pá consumindo energia e durabilidade<br>• **Escoras de madeira** e **entulho/terra** no túnel<br>• **Escalonamento visual das 5 estrelas** (reforços reais: cães, guardas extras, shakedown) | **Não.** Hoje o túnel (`server/cell_block.py`) é uma barra abstrata de 3 estágios (`DIG_FAST`/`DIG_QUIET`) na cela que teleporta os jogadores para a costa. |
| **Img 5** *(Crafting)* | Modal **CRAFTING** com abas de perfil/crafting/diário, sub-abas de **Intelecto (`30+`, `40+`, `50+`, `60+`)**, grade de receitas (bloqueadas esmaecidas, disponíveis destacadas), tooltip do `Guard Outfit` mostrando 2 ingredientes + categoria (`Outfit, Component`), barra inferior de 3 slots + botão `Craft`, NPC com **moeda dourada** sobre a cabeça. | • **Sistema de Crafting completo** (2–3 ingredientes)<br>• **Atributo Intelecto (`INT`)** desbloqueando tiers de receitas<br>• **Disfarce vestível** (`Guard Outfit`)<br>• **Ícone de moeda** flutuando sobre NPCs comerciantes no mundo | **Não.** Hoje existem apenas 4 itens fixos no mapa (`copper_wire`, `metal_spoon`, `service_key`, `boat_timber`), sem crafting, sem receitas, sem atributos permanentes e sem disfarces vestíveis. |
| **Img 6** *(Combate / Co-op)* | Jogador usando **Martelo** contra preso `Parker` com colchetes de mira amarelos, barra de HP verde, faíscas de impacto, `⚡ 84`, minimapa com **2 jogadores (setas vermelha e azul)** e andar **`2`**, pintura no chão **`GUARDS ONLY`**. | • **Combate corpo-a-corpo com armas**, alvo travado, HP e gasto de energia<br>• **Co-op no minimapa** (posição dos 2 jogadores diferenciada por cor)<br>• **Sinalização diegética no chão** (`GUARDS ONLY`) | **Parcial.** Temos stencil de nome de sala no chão, mas não temos combate, armas, HP, minimapa co-op nem avisos pintados de acesso restrito. |
| **Img 7** *(Segurança / Cães)* | Recepção com guarda, **2 cães de guarda**, linhas e textos pintados no chão (`DO NOT CROSS`, `NO ENTRY`, `STOP!`), balão de fala em estilo HQ de alto contraste. | • **Cães de guarda** (farejam contrabando e perseguem em alto Heat)<br>• **Sinalização de perímetro no piso** (linhas de fluxo e zonas proibidas)<br>• **Balões de fala legíveis** com contorno forte | **Parcial.** Já temos balões de fala em `speech_layer` (`cell_block_map.gd`), mas não temos cães farejadores nem marcações de limite/fluxo pintadas no piso. |

---

### 1.2 Matriz de Lacunas (O que precisamos construir)

| Pilar | Estado atual (`v6`) | Estado alvo (`v7+`, nível profissional) | Impacto no Co-op (Navigator + Smuggler) |
| --- | --- | --- | --- |
| **Vitais & Atributos** | Buffs temporários (`+STR 90s`, `ALIBI 45s`) | `HP (100)`, `Energia (100)`, `Heat Pessoal (0–100)`, `FOR`, `INT`, `VEL` evoluíveis na partida | Um foca em `INT` (Biblioteca → receitas avançadas) enquanto o outro foca em `FOR`/Trabalho (Pátio/Oficina → dinheiro e força de escavação). |
| **Inventário & Durabilidade** | 2 bolsos + 1 carga pesada; itens eternos | **6 slots ativos** + 1 slot de **Uniforme/Disfarce** + 1 **Bolso Falso** (Smuggler); ferramentas/armas com **durabilidade (`0–100%`)** e quebra real | Exige planejar peças reservas, fita para reparo e revezamento de ferramentas entre os dois. |
| **Trabalho, Dinheiro & Loja** | Apenas `Favor` na sinuca → briga | **3 Empregos prisionais** remunerados em `$` + **Favores (`!`)** + **Opinião de NPC (`0–100`)** + **Loja de Mercado Negro** | Um trabalha e acumula `$` de forma legal; o outro faz favores/presentes para destravar comerciantes de itens raros. |
| **Crafting** | Inexistente | **Modal com Tiers de `INT` (`0+`, `30+`, `40+`, `50+`, `60+`)**, 18–25 receitas conectadas às rotas (ferramentas, escoras, disfarces, chaves falsas, armas) | Troca de ingredientes pelas grades/encontros; divisão entre coletor e artesão. |
| **Túnel / Mineração** | 3 estágios abstratos na cela → teleporte | **Camada Subterrânea jogável (`Layer -1`)**: descer no buraco, minerar terra/rocha tile-a-tile, instalar **Escoras de Madeira**, gerenciar **Sacos de Terra**, cavar até fora do perímetro | Um minera no subsolo (`-1`) enquanto o parceiro vigia guardas na superfície (`1`), desce escoras e descarta terra no banheiro/jardim. |
| **Combate & Recuperação** | Captura instantânea reseta ambos no spawn | **Combate tático leve** com armas e durabilidade; nocaute leva à **Enfermaria/Solitária** sem destruir progresso permanente do túnel | Permite criar caos calculado, roubar chaves/uniformes ou salvar o parceiro durante uma abordagem. |
| **HUD & Leitura Visual** | Cards escuros funcionais, mas sem minimapa nem vitais/durabilidade | **HUD inspirado no Escapists 2** (Vitais + Ferramenta `%` à esq., Minimapa + Relógio + Layer + 5★ à dir., Hotbar 6 slots embaixo, Modais com abas à esq.) | Leitura instantânea em <0,5s de onde está o parceiro, qual andar ele ocupa, quanto falta de energia/durabilidade e qual o risco atual. |

---

## 2. Visão de Design: Identidade HUD e Game Design

O objetivo **não** é copiar arte proprietária de *The Escapists 2* (todo sprite, tile e UI continua autoral/procedural em Lock’em Up), mas adotar sua **excelência ergonômica de interface e profundidade sistêmica**, potencializada pelo **cooperativo de 2 jogadores**.

### 2.1 Princípios de Game Design
1. **Loop Sistêmico Conectado (Nada fica isolado):**
   ```
   Rotina (Work / Free / Meal / Lockdown)
       ├── Trabalhar (Jardim / Cozinha / Oficina) ──► Dinheiro ($) + Reduz Heat
       ├── Estudar (Biblioteca) / Treinar (Pátio) ──► INT / FOR / VEL
       ├── Favores (!) & Presentes para NPCs      ──► Opinião ↑ ──► Libera Loja
       └── Comprar / Saquear Componentes          ──► Crafting (por tier de INT)
                                                          ├── Ferramentas c/ Durabilidade ──► Minerar Subsolo (Layer -1) ──► Fuga Túnel
                                                          ├── Disfarce / Chave Molde      ──► Infiltração / Barco / Serviço
                                                          └── Armas / Escoras / Boneco    ──► Sobrevivência e Proteção do Plano
   ```
2. **Cooperação Multiplicadora, Nunca Espera Passiva:**
   - Qualquer sistema novo deve criar **papéis paralelos**: enquanto o Jogador A está no subsolo (`Layer -1`) minerando e enchendo sacos de terra, o Jogador B está na superfície (`Layer 1`) observando patrulhas, descartando terra no vaso sanitário, comprando fita/madeira na loja ou trabalhando para manter álibi e dinheiro.
3. **Tempo Real Sempre Ativo:**
   - Assim como nas capturas de referência, abrir **Crafting**, **Loja** ou **Perfil** **não pausa a prisão**. O painel abre ancorado à esquerda (~40% da largura) mantendo o centro/direita do mundo e o minimapa totalmente visíveis — o jogador pode fechar instantaneamente com `Esc` ou `G` se um guarda aparecer.
4. **Risco Visível e Consequências Justas:**
   - Contrabando, terra nas mãos, buraco destampado e armas equipadas aumentam `Heat Pessoal` se vistos. Porém, perder uma luta ou ser pego **não destrói horas de túnel cavado** (exceto se um guarda descobrir o buraco destampado, fechando apenas a entrada ou aumentando o nível de segurança).

---

### 2.2 Arquitetura do Novo HUD (Inspiração Direta nas Imagens)

Proposta de layout para evoluir [game/scripts/ui/prison_hud.gd](../game/scripts/ui/prison_hud.gd) com visual **tático bevelado de alto contraste** (bordas aço/ardósia `#3c5463` + fundo translúcido `#0e171f` + acentos semânticos por papel: ciano `#64f1d2` para `Navigator`, âmbar `#ffb662` para `Smuggler`):

```
┌──────────────────────────────┬─────────────────────────┬──────────────────────────────┐
│ [NAV] SETOR · OBJETIVO ATUAL │  ALERTA DINÂMICO        │ [🎥][ 19:30 ][ 1 / -1 ]     │
│ Rota: Túnel / Barco (resumo) │ (Blackout / Briga / etc)│ ┌──────────────────────────┐ │
│                              │                         │ │     MINIMAPA AO VIVO     │ │
│  (Quando aberto: Modal       │                         │ │  ▲ Nav  ▲ Smug  ● Guard  │ │
│   Crafting / Loja / Perfil   │                         │ │  ● Loja ($)  ! Favor     │ │
│   ancorado à esquerda,       │                         │ └──────────────────────────┘ │
│   deixando mundo visível)    │                         │ │  WORK TIME · 01:15     │ │
│                              │                         │ ★ ★ ★ ☆ ☆  [🐕][🛡]         │
│                              │                         │ Live Feed (3 linhas compact) │
├──────────────────────────────┴─────────────────────────┴──────────────────────────────┤
│                                                                                       │
│                               ÁREA LIMPA DO MUNDO 2D                                  │
│                     (Balões HQ, ícones ! / $, rótulos amarelos)                       │
│                                                                                       │
├────────────────────┬───────────────────────────────────────────────┬──────────────────┤
│ ♥ [==== 100 ===]   │        [ E · Minerar Rocha (Picareta) ]       │ PARCEIRO: SMUG   │
│ ⚡ [====  84 ===]   │ ┌────┬────┬────┬────┬────┬────┐ ┌────┐ ┌───┐ │ Setor · Layer -1 │
│ 🔦 [     12     ]   │ │ 1  │ 2  │ 3  │ 4  │ 5  │ 6  │ │UNIF│ │🔒 │ │ Voz: 88% [V] ██▓ │
│ 🪙 $ 085           │ │78% │ x3 │    │100%│    │    │ │    │ │   │ │ Risco Guarda: OK │
│ ┌──────┐           │ └────┴────┴────┴────┴────┴────┘ └────┘ └───┘ │ [I][K][Tab][Esc] │
│ │ ⛏️   │ (Mão)     │         Hotbar 6 Slots + Uniforme + Bolso    │                  │
│ │  78% │           │                                               │                  │
│ └──────┘           │                                               │                  │
└────────────────────┴───────────────────────────────────────────────┴──────────────────┘
```

#### Detalhamento dos 5 Blocos do HUD
1. **Canto Inferior Esquerdo — Vitais, Dinheiro e Ferramenta Equipada** *(Img 1, 3, 4, 6)*:
   - **Vida (`♥ 0–100`)**: vermelho vivo; pulsa abaixo de 25.
   - **Energia (`⚡ 0–100`)**: amarelo elétrico; cai ao cavar, minerar, correr/trabalhar e atacar; regenera devagar parado e rápido ao comer/descansar na cama.
   - **Heat Pessoal (`🔦 0–100`)**: cinza/branco em `0–39`, laranja em `40–74`, **vermelho vibrante** em `75–100` (guardas passam a perseguir/revistar à vista).
   - **Dinheiro (`🪙 $000`)**: saldo individual (transferível ao parceiro junto ou pelas grades).
   - **Slot de Mão Ativa (grande, `64×64`)**: mostra o item selecionado na hotbar com **`XX%` de durabilidade** no canto inferior direito (verde `>50%`, amarelo `20–50%`, vermelho `<20%`).
2. **Canto Superior Direito — Minimapa Tático + Relógio + Layer + 5 Estrelas** *(Img 2, 3, 4, 6)*:
   - **Cabeçalho**: ícone de câmera/alerta (pisca quando CCTV/guarda está em alarme), **Relógio 24h** sincronizado com a rotina (ex.: `08:00` → `23:00`), **Badge de Camada (`1` Superfície / `-1` Subsolo)** com ícone de escada.
   - **Minimapa vetorial** desenhado em `_draw()` a partir do `layout` / `underground_layout` atual:
     - Paredes, portas (verde=aberta, vermelho=trancada), salas.
     - Jogador local (seta ciano ou âmbar), **parceiro** (seta da outra cor quando visível ou no mesmo setor/voz; indicador de andar se estiver em outra camada!), guardas (pontos azuis), NPCs comerciantes (ponto dourado), NPCs com favor (`!`).
   - **Barra de Fase / Contagem Regressiva**: ex. `WORK TIME`, `FREE TIME`, `DINNER TIME`, `LOCKDOWN` com barra de progresso contínua.
   - **5 Estrelas de Segurança Global**: estrelas douradas acesas + mini-ícones ativos abaixo (`🐕 Cães`, `🔍 Revista Celas`, `🛡 Reforço`).
3. **Centro Inferior — Hotbar de 6 Slots + Uniforme + Bolso Falso** *(Img 2, 5)*:
   - `1–6` (ou scroll do mouse com `Shift`) seleciona qual slot está **na mão**.
   - Cada slot exibe: ícone procedural nítido, **barra/número de durabilidade** (se ferramenta/arma), **contador de pilha** (`x3` para terra/sucata/fitas), e **borda vermelha tracejada** se o item for **Contrabando**.
   - Slot dedicado **Uniforme** (ex.: `Inmate Uniform` → `Guard Outfit` ou `Padded Uniform`).
   - Para o `Smuggler`: indicador visual de **Bolso Falso** (`🔒`) em 1 slot pequeno (oculto à visão, vulnerável a revista e cães).
4. **Modais com Abas à Esquerda (Não-Bloqueantes)** *(Img 2, 5)*:
   - **`[K]` Crafting**: abas de `INT` (`0+`, `30+`, `40+`, `50+`, `60+`), grade de receitas com filtro visual (craftável / falta material / falta INT), card de tooltip detalhado, 3 slots de receita + botão `Craftar`.
   - **`[E]` em Comerciante → Loja do NPC**: 3 abas (`Info & Opinião` | `Presentear / Favor` | `Loja`), barra de opinião (`0–100`) com aviso claro caso bloqueada, grade de 6 ofertas com preço em `$` e botão comprar/vender.
   - **`[I]` Perfil & Atributos**: `FOR`, `INT`, `VEL`, emprego atual + quota do turno, histórico de pistas.
5. **Feedback Diegético no Mundo** *(Img 1, 5, 6, 7)*:
   - Ícone dourado `🪙` sobre NPCs vendedores; ícone verde `!` sobre NPCs com favor ativo.
   - Etiqueta amarela flutuante durante ações contínuas (`Cavando...`, `Tapando Buraco`, `Minerando Rocha`, `Instalando Escora`).
   - Stencils pintados no chão das entradas restritas: `GUARDS ONLY`, `DO NOT CROSS`, `WORK ZONE`.
   - Colchetes amarelos de alvo + barra de HP verde/vermelha em combate.

---

## 3. Especificação Técnica das Novas Mecânicas

### Mecânica 1 · Vitais, Energia, Atributos (`FOR / INT / VEL`) e Heat Individual

#### Regras de Gameplay
- **Vida (`hp`: `0–100`):** reduzida em combate ou desabamento no túnel. Recupera em descanso na cama (`+6/s`), comida no refeitório (`+25` instantâneo) ou Enfermaria. Ao chegar a `0`, jogador entra em estado `incapacitated` (5 s de chance de o parceiro reanimar com `E`!) → se não reanimado, vai à **Enfermaria** (10 s de recuperação, perde contrabando não escondido, mantém túnel e dinheiro).
- **Energia (`energy`: `0–100`):**
  - Custo por ação: minerar bloco (`6–14`), cavar entrada (`12`), golpe corpo-a-corpo (`10`), sprint (`8/s`), tarefa de trabalho (`6`).
  - Regeneração: parado (`+4/s`), sentado/refeição (`+15/s`), cama (`+22/s`), consumíveis da loja/refeitório (ex.: barra de chocolate `+35`, café `+45`).
  - Com energia `< 10`, ações pesadas ficam bloqueadas com feedback `"Sem energia — descanse ou coma"`.
- **Atributos de Partida (inicial `25`, máximo `100`):**
  - **`FOR` (Força):** sobe na **Academia do Pátio** (`+8` por série completa no minigame). Aumenta dano corpo-a-corpo, velocidade de mineração (+0,5% por ponto) e velocidade carregando itens pesados.
  - **`INT` (Intelecto):** sobe lendo na **Biblioteca** (novo minigame rápido de estudo/leitura ou ação contínua `+8` por sessão; consome energia). Desbloqueia **tiers de Crafting (`30+`, `40+`, `50+`, `60+`)** e reduz chance de errar lockpick.
  - **`VEL` (Velocidade/Agilidade):** sobe correndo no circuito do Pátio (`+8` por treino). Aumenta velocidade de deslocamento e reduz gasto de energia ao correr.
- **Heat Pessoal (`personal_heat`: `0–100`) vs. Estrelas Globais (`prison_stars`: `1–5`):**
  - `personal_heat` sobe quando um guarda ou câmera vê o jogador em área restrita, segurando contrabando, brigando ou cavando. Decai naturalmente (`-1.5/s`) fora de vista e sem contrabando visível.
  - Atingir `personal_heat >= 80` faz guardas próximos entrarem em perseguição imediata contra aquele jogador.
  - Crimes graves (nocautear guarda, blecaute, alarme de CCTV, buraco descoberto) elevam as **Estrelas Globais da Prisão (`1–5`)**.

---

### Mecânica 2 · Inventário de 6 Slots, Durabilidade de Ferramentas/Armas e Contrabando

#### Modelo de Dados de Itens (Instanciados)
Hoje `self.items` em `server/cell_block.py` só guarda 4 itens únicos globais. Para suportar loja, crafting, múltiplos sacos de terra e ferramentas quebráveis, migramos para **Catálogo de Definições (`ITEM_CATALOG`) + Instâncias (`ItemInstance`)**:

```json
{
  "uid": "inst_0042",
  "item_id": "flimsy_pickaxe",
  "name": "Picareta Improvisada",
  "kind": "tool",
  "contraband": true,
  "concealable": false,
  "bulky": false,
  "durability": 72,
  "max_durability": 100,
  "tier": 1,
  "dig_power": 2,
  "damage": 16,
  "stack": 1,
  "max_stack": 1,
  "value": 65
}
```

#### Regras de Durabilidade
- Toda **ferramenta de escavação/corte** e toda **arma** possui `durability` (`0..max_durability`, exibida em `%` no slot equipado e em mini-barra nos slots da hotbar).
- **Consumo por uso:**
  - `metal_spoon` (Colher de Metal): `max_durability: 40`, só minera **Terra Macia**, gasta `8` por bloco (quebra em 5 blocos!).
  - `flimsy_shovel` (Pá Improvisada): `max_durability: 70`, minera Terra Macia (`5`) e Terra Compacta (`10`).
  - `sturdy_shovel` (Pá Reforçada): `max_durability: 120`, minera Terra Macia (`3`) e Terra Compacta (`6`).
  - `flimsy_pickaxe` (Picareta Improvisada): `max_durability: 80`, minera Terra (`4`) e **Rocha** (`10`).
  - `sturdy_pickaxe` (Picareta Reforçada / Multitool): `max_durability: 140`, minera Terra (`2`), Rocha (`5`) e **Fundação de Concreto** (`12`).
  - `flimsy_cutters` / `sturdy_cutters`: cortam cercas/grades metálicas (gastam `20` / `10` por grade).
  - **Armas** (`sock_mace`, `crowbar`, `hammer`, `baton`): perdem `5–10` de durabilidade por golpe acertado.
- **Quebra (`durability <= 0`):** emite som metálico/madeira quebrando, remove a instância do inventário e exibe alerta no HUD (`"Sua Pá Improvisada quebrou!"`).
- **Reparo:** pode ser reparada via Crafting combinando `Ferramenta danificada + Fita Adesiva (Duct Tape)` (+40% durabilidade, mantendo a economia de recursos viva!).

#### Regras de Contrabando e Detecção
- Itens marcados `"contraband": true` (ferramentas de fuga, armas, chaves falsas, sacos de terra, disfarces) disparam suspeita imediata se:
  - Estiverem **equipados na mão** dentro do cone de visão de um guarda.
  - O jogador passar por um **Detector de Contrabando** (portas de Segurança/Refeitório/Oficina) — exceto se envolvidos em **Bolsa Blindada (`Contraband Pouch`)** craftada (`INT 50+`).
  - O jogador sofrer uma **revista (Frisk)** ou for farejado por um **Cão de Guarda**.
- O **Smuggler** mantém sua vantagem assimétrica: 1 slot da hotbar funciona como **Bolso Falso** (protege item pequeno contra visão direta e reduz chance em detector leve, mas não contra revista completa ou cão).

---

### Mecânica 3 · Economia Prisional: Trabalhos, Dinheiro (`$`), Opinião de NPCs e Loja

#### 3.1 Rotina Expandida com Turno de Trabalho
Atualizar `ROUTINE_PHASES` em `server/cell_block.py` para um ciclo mais rico e legível (ex.: ciclo de 4 fases com relógio visual `08:00–22:00`):
1. **`free_time`** (50s) — circulação livre, biblioteca, academia, loja, planejamento.
2. **`work_time`** (55s) — turno oficial de trabalho! Trabalhar durante `work_time` dá **bônus de pagamento (+50%)** e funciona como **álibi perfeito** (reduz `personal_heat`).
3. **`meal_time`** (35s) — refeitório, recuperação rápida de energia/HP, ponto de encontro de NPCs comerciantes.
4. **`lockdown`** (30s) — retorno às celas (ou uso de **Boneco de Cama** para escapar escondido à noite!).

#### 3.2 Empregos Prisionais Jogáveis (3 Funções, cada jogador escolhe ou alterna)
Cada emprego tem uma **estação física no mapa**, uma **quota de turno** (ex.: 4 tarefas) e **pagamento em dinheiro (`$`)** ao concluir tarefas:

| Emprego | Setor no mapa | O que o jogador faz | Recompensa | Gancho de Fuga / Oportunidade |
| --- | --- | --- | --- | --- |
| **Jardineiro** *(Img 1)* | Pátio (canteiro cercado novo) | Tapar buracos (`Fill Hole`), plantar mudas e regar usando a pá do trabalho | `$10` por tarefa + `$20` bônus de quota | Acesso legítimo a uma **Pá de Jardim** (pode tentar contrabandear se enganar o detector!) e local perfeito para **descartar Sacos de Terra** do túnel sem levantar suspeita! |
| **Ajudante de Cozinha** *(Img 2)* | Refeitório / Cozinha | Montar bandejas para presos na fila e recolher bandejas sujas | `$8` por tarefa + `$20` bônus de quota | Acesso ao balcão de Chef Sal, **Colheres**, comida para energia e **Álibi** no refeitório. |
| **Operário de Oficina / Manutenção** | Manutenção / Armazém | Prensar chapas metálicas ou organizar caixas de madeira na bancada | `$12` por tarefa + `$25` bônus de quota | Acesso legítimo próximo a **Sucata, Cobre, Madeira (`Timber`)** e ao quadro de energia (Blackout). |

> **Regra Co-op:** Os dois jogadores podem dividir funções — por exemplo, o `Navigator` trabalha na Oficina ganhando `$` e observando a patrulha de Segurança enquanto o `Smuggler` faz jardinagem descartando a terra do túnel e comprando peças. Jogadores podem **transferir `$` entre si** (`E` perto do parceiro ou pela grade).

#### 3.3 Opinião de NPCs (`0–100`), Favores (`!`) e Loja de Mercado Negro *(Img 1, 2, 5)*
- **Opinião (`opinion: 0–100`, inicial `50`):**
  - Conversar (`+5`, cooldown 1 ciclo), **Presentear** item útil (`+15` a `+25`), concluir **Favor (`!`)** (`+30` + pagamento em `$`).
  - Atacar o NPC (`-50`), ser visto roubando o armário dele (`-30`), falhar um favor (`-15`).
  - **Regra da Imagem 2:** Se `opinion < 40`, a aba `SHOP` bloqueia compras com a mensagem: *`"[Nome] não quer negociar com você (Opinião baixa: XX/40)."`* Acima de `75`, oferece **15% de desconto**!
- **Sistema de Favores (`!` verde sobre NPCs):**
  - A cada ciclo, 2–3 NPCs oferecem mini-missões rápidas e sistêmicas (ex.: *"Traga 1 Fita Adesiva"*, *"Crie uma distração no refeitório"*, *"Entregue este recado para Leo na Biblioteca"*, *"Bata em Bruno"*).
  - Recompensa: **`$25–$45`** + **`+30 Opinião`** + (ocasionalmente) uma peça rara de crafting.
- **NPCs Comerciantes (ícone `🪙` sobre a cabeça):**
  - 3 comerciantes especializados espalhados pela prisão (estoque renovado a cada ciclo):
    - **Slick Eddie (Pátio):** ferramentas e utilitários (`Fita Adesiva $15`, `Lima/Serra $35`, `Pé de Cabra $60`, `Corda $25`, `Barra Energética $12`).
    - **Inmate 105 / Contrabandista (Bloco/Corredor):** itens de infiltração (`Tinta Azul $30`, `Massa de Molde / Putty $40`, `Chapa Metálica $35`, `Fio de Cobre $20`, `Bolsa de Contrabando $75`).
    - **Chef Sal (Refeitório):** consumíveis e básicos (`Colher de Metal $15`, `Café Forte $18`, `Sabonete $10`, `Meia $10`, `Luvas $25`).

---

### Mecânica 4 · Sistema de Crafting com Tiers de Intelecto (`INT`) *(Img 5)*

#### Arquitetura de Receitas
Cada receita tem `id`, `output_item_id`, `min_int` (`0`, `30`, `40`, `50`, `60`), `ingredients` (lista de 2–3 `item_id`), `category` (`tool`, `tunnel`, `stealth`, `weapon`, `utility`), `energy_cost` (`5`).

#### Catálogo Inicial Balanceado (20 Receitas Profissionais)

| Tier `INT` | Item Craftado | Ingredientes | Uso / Conexão com as Rotas |
| --- | --- | --- | --- |
| **`0+`** | **Meia com Sabonete** *(Arma)* | `Meia` + `Sabonete` | Arma inicial discreta (`Dano 15`, `Durab. 60`). |
| **`0+`** | **Boneco de Cama** *(Stealth)* | `2× Travesseiro/Lençol` | Colocado na cama para enganar guardas durante o `Lockdown` enquanto você escava à noite! |
| **`0+`** | **Reparo de Ferramenta** | `Ferramenta Danificada` + `Fita Adesiva` | Restaura `+40%` da durabilidade da ferramenta. |
| **`30+`** | **Pá Improvisada** *(Ferramenta)* | `Ferramenta/Cabo` + `Chapa Metálica` + `Fita Adesiva` | Minera Terra Macia e Compacta (`Durab. 70`). |
| **`30+`** | **Escora de Madeira** *(Túnel)* | `2× Madeira (Timber)` | **Essencial no subsolo (`Layer -1`)**: sustenta o teto do túnel evitando desabamento! |
| **`30+`** | **Alicate Improvisado** *(Ferramenta)* | `2× Lima` + `Fita Adesiva` | Corta grades/cercas de serviço (rota alternativa ou acesso à horta/perímetro). |
| **`30+`** | **Pôster / Tapete Falso** *(Túnel)* | `Pano/Jornal` + `Fita Adesiva` | Disfarça buracos escavados no chão ou parede contra rondas visuais. |
| **`40+`** | **Picareta Improvisada** *(Ferramenta)* | `Cabo de Madeira` + `Pé de Cabra` + `Fita Adesiva` | Permite quebrar **Rocha** no subsolo (`Layer -1`, `Durab. 80`). |
| **`40+`** | **Uniforme de Guarda** *(Disfarce · Img 5)* | `Uniforme de Preso` + `Tinta Azul` | Reduz drasticamente ganho de Heat em áreas restritas (exceto se fizer ações ilegais à vista ou falar perto demais). |
| **`40+`** | **Pá Reforçada** *(Ferramenta)* | `Pá Improvisada` + `Chapa Metálica` + `Fita Adesiva` | Escava 2× mais rápido e dura muito mais (`Durab. 120`). |
| **`40+`** | **Molde de Chave** *(Infiltração)* | `Massa de Molde (Putty)` + `Chave do Guarda` | Copia uma chave sem precisar roubá-la permanentemente (devolve a original ao guarda nocauteado para não disparar alarme!). |
| **`50+`** | **Chave Plástica Falsa** *(Infiltração)* | `Molde de Chave` + `Plástico Derretido` | Abre portas trancadas (`Segurança`, `Manutenção`, `Atalho Biblioteca`) sem lockpick! (`Durab. 3 usos`). |
| **`50+`** | **Picareta Reforçada / Multitool** | `Picareta Improvisada` + `Pá Reforçada` + `Fita Adesiva` | Ferramenta definitiva: quebra até **Fundação de Concreto** no subsolo (`Durab. 140`). |
| **`50+`** | **Bolsa Anti-Detector** *(Contrabando)* | `Folha Metálica` + `Fita Adesiva` | Permite carregar contrabando passando por detectores de metal sem disparar alarme. |
| **`60+`** | **Kit de Reparo Náutico Avançado** | `Madeira` + `Corda` + `Fita Adesiva` | Acelera o reparo do Barco e garante encaixe perfeito na rota naval. |
| **`60+`** | **Corda com Gancho (Grapple)** | `2× Corda` + `Gancho/Pé de Cabra` | Habilita rota/atalho de perímetro externo sem precisar cortar toda a cerca. |

> **Co-op no Crafting:** O `Navigator` pode se especializar em `INT` na Biblioteca para desbloquear `50+` e `60+` rapidamente, recebendo materiais comprados/contrabandeados pelo `Smuggler` e devolvendo as ferramentas prontas!

---

### Mecânica 5 · Subsolo Jogável & Mineração Dentro do Buraco (`Layer -1`) *(Img 4)*

Esta é a transformação mais impactante do jogo: **substituir o túnel abstrato de 3 etapas por uma camada subterrânea inteira, jogável e minerável em tempo real**.

#### 5.1 Arquitetura Multi-Camadas (`layer: 0` Superfície / `layer: -1` Subsolo)
- Cada `PrisonPlayer` passa a ter `layer: int = 0` (`0` = Superfície, `-1` = Subsolo).
- Em [game/maps/cell_block.json](../game/maps/cell_block.json) (`map_version: 7`), adicionamos o bloco `"underground"` com a **mesma largura × altura** (`37 × 68` tiles) da superfície, garantindo correspondência 1:1 de coordenadas `(x, z)`!
  - Isso significa que se você cavar em `(2, 4)` na cela do `Navigator`, você desce exatamente para `(2, 4)` no subsolo, e pode traçar sua rota olhando onde ficam os muros do perímetro e a costa acima de você!

#### 5.2 Tipos de Blocos Subterrâneos (`underground.layout`)

| Símbolo | Tipo de Bloco | Ferramenta Mínima | Golpes / Tempo | Gasto Energia | Gasto Durab. | Drop / Efeito |
| --- | --- | --- | --- | --- | --- | --- |
| `.` | **Túnel Escavado / Galeria** | — | — | — | — | Caminhável; pode ter tochas, trilhos e carrinhos (áreas antigas pré-cavadas da ilha!). |
| `d` | **Terra Macia** | Colher / Pá / Picareta | 2s (Colher) · 0,8s (Pá) | 6 | 4–8 | Gera **`1× Saco de Terra (Soil)`**. |
| `c` | **Argila / Terra Compacta** | Pá Improvisada+ | 1,6s (Pá Imp.) · 0,9s (Ref.) | 9 | 6–10 | Gera **`1× Saco de Terra (Soil)`** + 15% chance de `Pedra/Sucata`. |
| `r` | **Rocha Subterrânea** | Picareta Improvisada+ | 2,4s (Pic. Imp.) · 1,2s (Ref.) | 12 | 5–10 | Gera **`1× Saco de Terra`** + 25% chance de `Cobre/Minério` (vendável na loja!). |
| `F` | **Fundação do Muro do Perímetro** | Picareta Reforçada (`INT 50+`) | 3,5s | 15 | 12 | Bloco duro exatamente sob os muros externos — exige evolução real de crafting ou desvio por uma galeria antiga! |
| `W` | **Rocha Sólida / Água Profunda** | Indestrutível | — | — | — | Delimita bordas do mapa e áreas que forçam decisões de rota. |
| `E` | **Zona de Emergência (Fora da Prisão)** | Qualquer Pá/Colher | 1,5s (`Dig Up`) | 10 | 5 | Ao cavar para cima aqui, abre o buraco de saída na **Costa Externa**! |

#### 5.3 Fluxo Completo de Mineração e Cooperação
1. **Abrir a Entrada na Superfície (`Layer 0`):**
   - Na cela (ou ponto oculto na Oficina/Jardim), com Colher/Pá equipada, segurar `E` para cavar o **Buraco de Entrada** (consome durabilidade e gera 1 `Saco de Terra`).
   - O buraco fica **visível** até ser coberto com `[T]` (`Tapete/Pôster` ou `Mesa arrastada`). Se um guarda patrulhar sobre um buraco destampado, dispara **+2 Estrelas** e fecha a entrada!
2. **Descer no Buraco (`Layer 0` → `Layer -1`):**
   - Pressionar `E` sobre o buraco descoberto (ou destapar → descer) move o jogador para `layer = -1` na mesma coordenada `(x, z)`.
   - **No Cliente Godot:**
     - `cell_block_map.gd` alterna a renderização entre o conjunto de camadas de superfície (`surface_root`) e o subsolo (`underground_root`).
     - Iluminação subterrânea atmosférica: `CanvasModulate` escuro quente + `PointLight2D` nas tochas das galerias antigas e halo de lanterna/capacete ao redor do jogador.
     - O minimapa no topo direito troca o badge `1` → **`-1`** e renderiza o mapa subterrâneo explorado (fog-of-war progressivo + silhueta sutil dos muros da superfície para navegação!).
3. **Minerar Direcionalmente:**
   - No subsolo, o jogador aponta na direção (WASD ou mouse) para um bloco adjacente (`d`, `c`, `r`, `F`) com ferramenta compatível equipada e segura `E` (ou botão esquerdo do mouse).
   - Mostra **rachaduras progressivas no tile**, barra de progresso sobre o bloco, partículas de terra/pedra e som de picareta.
   - **Acústica entre camadas:** minerar Rocha/Fundação emite ruído atenuado (`factor 0.55`) para a superfície diretamente acima! Se um guarda estiver logo acima na galeria, ele pode ficar curioso e ir checar a cela. O parceiro na superfície avisa por voz (`V`) ou batendo no chão/sinal!
4. **Estabilidade & Escoras de Madeira (`Timber Braces`):**
   - Cada bloco escavado longe de uma escora (distância > 3 tiles em linha aberta) aumenta a instabilidade local (`instability`).
   - Acima do limite, aparecem partículas de poeira caindo do teto + aviso (`"Teto instável! Instale uma Escora de Madeira"`).
   - Continuar minerando sem escorar causa **Desabamento (Cave-in)**: `-25 HP`, bloqueia os 2 últimos tiles com terra nova e emite barulho alto!
   - Instalar uma **`Escora de Madeira`** (`E` com escora na mão) fixa vigas visuais no túnel (como na Imagem 4!) e estabiliza um raio de 4 tiles permanentemente.
5. **Gestão de Sacos de Terra (`Soil`):**
   - Cada bloco minerado gera `Soil` (empilha até `x3` por slot; ocupa espaço e é **Contrabando** se visto na superfície!).
   - Onde descartar:
     - **Vaso Sanitário da Cela** (`E` → dá descarga em até 2 sacos por ciclo; mais que isso entope temporariamente!).
     - **Horta do Jardim** (trabalho de Jardinagem — descarte ilimitado e discreto!).
     - **Lixeira/Entulho da Manutenção**.
   - **Sinergia Co-op Perfeita:** Um jogador fica minerando no `-1` enquanto o outro desce escoras, sobe com os sacos de terra, descarta no vaso/horta e traz comida/ferramenta nova!
6. **Subir para a Liberdade (`Dig Up`):**
   - Ao alcançar a zona `E` (além da cerca/muro na Costa) e cavar para cima, cria-se o buraco de saída. Quando **ambos os jogadores** emergem na área externa de extração, a fuga pelo Túnel é concluída com vitória!

---

### Mecânica 6 · Combate Tático, Nocaute e Enfermaria *(Img 6)*

- **Objetivo:** Dar uma alternativa real de risco/recompensa (roubar chave de guarda para moldar, defender-se numa briga contratada, neutralizar um guarda isolado), sem transformar o jogo em um *brawler* caótico.
- **Controles:**
  - `Espaço` ou `Botão Esquerdo do Mouse` (quando não estiver minerando/em modal): golpe corpo-a-corpo na direção frontal (ou no alvo travado).
  - `Botão Direito` ou `Shift`: **Bloqueio / Esquiva curta** (reduz dano em 60%, custa energia).
- **Estatísticas de Armas:**
  - Punhos: `Dano 8`, `Energia 8`, sem durabilidade.
  - Meia com Sabonete: `Dano 15`, `Durab. 60`.
  - Martelo / Pé de Cabra (Loja): `Dano 22`, `Durab. 80`.
  - Cassetete de Guarda (saqueado): `Dano 26`, `Durab. 100` (alto contrabando!).
- **Nocaute (`KO`):**
  - **NPC/Guarda nocauteado** fica caído por `25s` e pode ser **saqueado (`E`)** — abrindo um mini-menu rápido com 3–4 itens (ex.: Guarda derruba `Chave de Serviço`, `Cassetete`, `Uniforme de Guarda`, `$15`).
  - Se você roubar a chave original e não devolver (ou não usar o `Molde de Chave`), ao acordar o guarda dispara **+2 Estrelas**!
  - **Jogador nocauteado:** entra em estado `Downed` por `6s` (parceiro pode reanimar segurando `E` por `2s`!). Se não reanimado, acorda na **Enfermaria** após `10s` (contrabando não-escondido confiscado; dinheiro, atributos e progresso do túnel preservados).

---

### Mecânica 7 · Sistema de 5 Estrelas, Cães de Guarda e Shakedown *(Img 4, 7)*

Evolução direta do atual `heat_level (1..5)` em `server/cell_block.py`:

| Nível | Nome | Efeito Real na Simulação | Ícones no HUD (abaixo das estrelas) |
| --- | --- | --- | --- |
| ★☆☆☆☆ **1** | **CALM** | Patrulha padrão, câmeras em velocidade normal. | — |
| ★★☆☆☆ **2** | **SUSPICIOUS** | Guardas `+10%` velocidade e atenção; detectores ativos. | `👁` |
| ★★★☆☆ **3** | **ALERT** | **Cães de Guarda (2)** liberados no Pátio e Corredor: farejam contrabando mesmo no **Bolso Falso** do Smuggler e latem ao detectar buracos destampados! | `👁` `🐕` |
| ★★★★☆ **4** | **SHAKEDOWN** | Guardas fazem **revista surpresa nas celas** (verificam colchões e buracos mal disfarçados!) e chamam reforço por rádio mais rápido. | `👁` `🐕` `🔍` |
| ★★★★★ **5** | **LOCKDOWN TOTAL** | Portões internos fecham, holofote e guardas extras patrulham inclusive acesso de serviço; somente esconder-se ou concluir a fuga salva a dupla. | `👁` `🐕` `🔍` `🛡` |

---

## 4. Arquitetura de Código e Refatoração Recomendada

> **Alerta técnico importante:** [server/cell_block.py](../server/cell_block.py) já ultrapassou **3.085 linhas** em um único arquivo. Antes de adicionar Crafting, Economia, Subsolo e Combate, **modularizar o servidor** vai evitar regressões, facilitar testes unitários isolados e acelerar muito o desenvolvimento.

### 4.1 Nova Estrutura de Módulos no Servidor (`server/`)

```
server/
├── server.py                  # WebSocket server & rooms (inalterado na base)
├── session.py                 # Constantes compartilhadas (HZ, ROLES, etc.)
├── cell_block.py              # Fachada CellBlockSession (coordena ticks & view)
└── sim/                       # NOVO pacote modular de simulação
    ├── __init__.py
    ├── catalog.py             # ITEM_CATALOG (itens, durabilidade, preços) & RECIPES (INT tiers)
    ├── inventory.py           # 6 slots + uniforme + bolso falso + stacks + durabilidade + reparo
    ├── economy.py             # Empregos (Jardim/Cozinha/Oficina), dinheiro ($), opinião, favores, lojas
    ├── crafting.py            # Validação de INT, consumo de ingredientes, criação de instâncias
    ├── underground.py         # Mapa Layer -1, mineração tile-a-tile, escoras, desabamento, ruído vertical
    ├── combat.py              # HP, energia, ataques, bloqueio, nocaute, saque, Enfermaria
    └── security.py            # 5 Estrelas, Heat Pessoal, Cães de Guarda, Shakedown
```

### 4.2 Novos Módulos no Cliente Godot (`game/scripts/`)

```
game/scripts/
├── ui/
│   ├── prison_hud.gd          # Refatorado: Vitais+Mão (inf-esq), Hotbar 6 slots, parceiro
│   ├── minimap_widget.gd      # NOVO: Minimapa vetorial multi-camada (1 / -1), relógio, 5★
│   ├── drawer_modal.gd        # NOVO: Painel lateral esquerdo com abas (Perfil / Crafting / Loja / Favores)
│   └── loot_popup.gd          # NOVO: Mini-popup rápido para saquear guarda/armário/colchão
└── world/
    ├── cell_block_map.gd      # Suporte a surface_root (layer 0) + underground_root (layer -1)
    ├── underground_layer.gd   # NOVO: Render de terra/rocha/fundações, rachaduras, escoras, tochas, fog-of-war
    └── pa_assets.gd           # Ícones novos (picareta, pá, fita, escora, uniforme, cão, moedas, etc.)
```

### 4.3 Contrato de Rede & Mapa (`map_version: 7`)

#### Novas Ações de Input (`controls.gd` → servidor)
Além de `move`, `use`, `drop`, `crouch`, `cover`, `signal`:
- `select_slot`: `1..6` (seleciona item ativo na hotbar)
- `attack` / `block`: combate corpo-a-corpo
- `craft`: `{ "recipe_id": "flimsy_pickaxe" }`
- `shop_buy` / `shop_sell` / `gift`: `{ "npc_id": "...", "item_id": "..." }`
- `mine_dir`: `[dx, dz]` (direção de mineração no subsolo)
- `transfer_money`: `{ "amount": 10 }` (passar dinheiro ao parceiro próximo/nas grades)

#### Extensões em `view(role)` (JSON)
```json
{
  "map_version": 7,
  "layer": -1,
  "vitals": {
    "hp": 100, "max_hp": 100,
    "energy": 84, "max_energy": 100,
    "personal_heat": 18,
    "money": 85
  },
  "stats": { "strength": 38, "intellect": 45, "speed": 30 },
  "hotbar": {
    "selected": 0,
    "slots": [
      {"uid": "i1", "id": "flimsy_pickaxe", "name": "Flimsy Pickaxe", "durability": 78, "max_durability": 100, "stack": 1, "contraband": true}
    ],
    "outfit": {"id": "inmate_uniform", "name": "Inmate Uniform"},
    "false_pocket_slot": 5
  },
  "job": { "id": "gardening", "quota": 2, "target": 4, "pay": 30 },
  "stars": { "level": 3, "modifiers": ["patrol_boost", "guard_dogs"] },
  "underground": {
    "holes": [{"pos": [2, 4], "covered": true, "exit": false}],
    "dug_tiles": [[2, 4], [2, 5], [2, 6]],
    "braces": [[2, 5]],
    "mining": {"tile": [2, 7], "progress": 0.62, "kind": "rock"}
  },
  "shop_modal": { "npc_id": "hustler_1", "opinion": 62, "min_opinion": 40, "items": [...] }
}
```

> **Atenção à largura de banda:** Para o subsolo (`underground`), o servidor envia o mapa base uma única vez no `ready` (ou lido de `cell_block.json`) e nos snapshots envia **apenas o delta** (`dug_tiles`, `braces`, `holes`, `mining` ativo), mantendo os pacotes WebSocket leves e fluidos!

---

## 5. Roadmap de Implementação (Fases Entregáveis e Testáveis)

Cada fase abaixo entrega um incremento **100% jogável e coberto por testes automatizados** (Python `unittest` + Godot `cell_block_playthrough.gd`), preservando intacto o **1º Nível em 3 Atos** já validado.

| Fase | Nome | Entregas Principais | Critério de Pronto (Verificação) | Esforço Est. |
| --- | --- | --- | --- | --- |
| **F0** | **Modularização do Servidor & `map_version: 7`** | Criar pacote `server/sim/` extraindo catálogo e inventário sem quebrar os 63 testes atuais; preparar schema `v7` do `cell_block.json`. | Os 63 testes Python atuais continuam passando 100%; cliente conecta na `v7`. | 1–2 dias |
| **F1** | **Vitais, Inventário 6 Slots & Durabilidade** | `HP`, `Energia`, `Heat Pessoal (0–100)`, atributos `FOR/INT/VEL`, biblioteca treinando `INT`, hotbar 6 slots + seleção `1–6` + durabilidade `%` com quebra de ferramenta. | Testes cobrem perda de energia, desgaste até 0% (quebra), treino de `INT` e bloqueio de ação sem energia. | 3–4 dias |
| **F2** | **Novo HUD Inspirado no Escapists 2 + Minimapa** | Refatorar `prison_hud.gd`: vitais + slot mão `%` (inf-esq), `minimap_widget.gd` ao vivo (relógio 24h, badge de andar `1/-1`, 2 jogadores, NPCs/guardas, 5★), hotbar de 6 slots e stencils `GUARDS ONLY`. | Inspeção visual em 1280×720 e 1920×1080; zero sobreposição entre minimapa, feed, hotbar e diálogos. | 3–5 dias |
| **F3** | **Trabalho, Dinheiro (`$`), Opinião & Loja** | Fase `WORK TIME`, 3 empregos (Jardim `Fill Hole`, Cozinha, Oficina), pagamento `$`, ícones `🪙` e `!`, sistema de Favores, Opinião (`0–100`), bloqueio de venda por baixa opinião e modal `SHOP` com abas. | Jogador trabalha → ganha `$` → sobe opinião de NPC → compra ferramenta/material → passa item/dinheiro ao parceiro. | 4–6 dias |
| **F4** | **Sistema de Crafting com Tiers de `INT`** | `server/sim/crafting.py` + `drawer_modal.gd` (abas `0+ / 30+ / 40+ / 50+ / 60+`), 20 receitas iniciais, reparo com fita, `Guard Outfit` vestível, `Bed Dummy` e `Key Mold`. | Testar bloqueio por `INT`, consumo exato de ingredientes, crafting de pá/picareta/disfarce/escora e reparo de durabilidade. | 3–5 dias |
| **F5** | **Subsolo Jogável & Mineração (`Layer -1`)** | Mapa `underground` 1:1 no JSON, entrar/sair do buraco, troca de camada no cliente com iluminação/tochas + minimapa `-1`, mineração por dureza (`Terra/Argila/Rocha/Fundação`), `Soil` + descarte no vaso/jardim, `Timber Braces` + cave-in e `Dig Up` na costa para vitória. | Dupla cava na cela, desce para `-1`, minera terra e rocha com ferramentas craftadas, instala escoras, descarta terra, emerge na costa e vence. | 6–8 dias |
| **F6** | **Combate Tático, Enfermaria & 5 Estrelas com Cães** | Combate melee com armas e durabilidade, nocaute + reanimação co-op + saque, Enfermaria, Cães de Guarda (★3) e Cell Shakedown (★4). | Testar combate com gasto de energia/durabilidade, saque de chave + molde, reanimação do parceiro e detecção por cão de guarda. | 4–6 dias |
| **F7** | **Balanceamento, Áudio & Playtest Co-op** | Novos SFX procedurais em `prison_sfx.gd` (picareta em terra/rocha, ferramenta quebrando, moeda/caixa registradora, crafting, latido de cão, cave-in), ajuste de economia/preços e teste completo com 2 pares reais. | Bateria completa Python + Godot passando; 2 sessões completas (Túnel minerado e Barco/Infiltração) concluídas sem softlocks. | 3–4 dias |

---

## 6. Riscos de Design e Salvaguardas Anti-Softlock

| Risco | Salvaguarda obrigatória na implementação |
| --- | --- |
| **Softlock por ferramenta quebrada no meio do túnel** | O jogador nunca fica preso no subsolo sem saída: sempre pode subir de volta pelo buraco de entrada (`Layer -1 → 0`), trabalhar para ganhar `$`, comprar novos materiais e craftar outra ferramenta. |
| **Complexidade excessiva no início (1º Nível)** | **Progressão escalonada:** durante o 1º Nível (Bloco de Celas, antes de abrir o portão `Y`), os sistemas de Trabalho, Loja, Crafting avançado e Subsolo permanecem naturalmente em segundo plano — o HUD mostra vitais e hotbar limpos, e o jogo desbloqueia a caixa de ferramentas completa assim que a dupla entra no Pátio! |
| **Um jogador fica entediado enquanto o outro minera** | O túnel exige escoras, descarte de terra e vigilância de ruído; ambos podem descer juntos ao `-1` (2 picaretas dobram a velocidade) OU dividir tarefas entre subsolo (`-1`) e superfície (`0`). |
| **Desincronização de rede no mapa subterrâneo** | O servidor Python é a única fonte de verdade para `dug_tiles`, `braces`, `durability`, `money` e `opinion`; toda interação (minerar, comprar, craftar) é validada no servidor com proteção contra pedidos simultâneos dos dois clientes. |
| **Regressão de performance em Godot** | O mapa subterrâneo usa `TileMap`/desenho em lote com cache de chunk/dirty-flag (só redesenha quando um bloco é minerado ou uma escora é colocada), mantendo 60 FPS no renderer `Compatibility`. |

---

## 7. Referências e Conformidade

Este plano usa capturas públicas de *The Escapists 2* exclusivamente como referência de design de sistemas e ergonomia de interface, conforme registrado em [references.md](../references.md#references-for-the-multiplayer-2d-plan). **Nenhum sprite, textura, fonte ou áudio externo proprietário será importado** — todos os elementos visuais, ícones e efeitos sonoros serão criados de forma autoral/procedural para o **Lock’em Up**.
