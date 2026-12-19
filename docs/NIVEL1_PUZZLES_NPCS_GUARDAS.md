# 1º Nível em 3 Atos, Comunicação Limitada, Diálogos de NPCs e Correção de Guardas

> **Resumo para o grupo:** este documento registra as alterações concluídas na branch `feat/level1-puzzles-npcs-guards` (`map_version: 6`), cobrindo o novo fluxo cooperativo do 1º Nível, os diálogos reativos dos 18 NPCs, a comunicação visual limitada e as correções de simulação e renderização dos guardas.

---

## 1. Contexto e feedback atendido

Esta entrega responde diretamente aos pontos levantados nos testes internos do protótipo 2D:

- **Foco na história principal sem criar mecânicas novas:** todas as etapas do 1º Nível reaproveitam sistemas já existentes (lockpicking de pinos, escotilha de passagem, distração sonora, sinais manuais e interação conjunta).
- **Fim do "correr direto":** durante a varredura inicial no Bloco de Celas, ficar fora da cela expõe o jogador aos guardas (`SWEEP_SUSPICION_RATE = 1.2`, cerca de **0,8 s** no cone de visão até captura e retorno ao spawn). Os jogadores precisam observar a patrulha, usar o agachamento (`Q`) e distrações.
- **Comunicação limitada com significado real:** a posição do parceiro (`view.partner`) só trafega na rede quando há linha de visão válida. Antes da reunião, sinais manuais exigem estar nas grades centrais dentro de `SIGNAL_RANGE = 5.0` tiles — não funcionam diretamente a partir do painel `P`.
- **Narrativa ambiental guiada pelos presos:** os 18 NPCs orientam organicamente o jogador com falas que reagem ao progresso da partida, sem depender de tutoriais estáticos.

---

## 2. Bugs corrigidos nos guardas

### 2.1 Simulação (`server/cell_block.py` e `game/maps/cell_block.json`)

| Problema | Correção aplicada |
| --- | --- |
| **3 guardas travados em móveis/paredes** | Waypoints corrigidos em [cell_block.json](../game/maps/cell_block.json) (`version: 6`):<br>• `courtyard_patrol` (*Yard Warden*): `[15.5, 19.5] → [15.5, 26.5] → [26.5, 26.5] → [26.5, 19.5]`<br>• `mess_patrol` (*Canteen Guard*): `[18.5, 31.5] → [25.5, 31.5] → [25.5, 37.5] → [11.5, 37.5] → [11.5, 31.5]`<br>• `security_patrol` (*Security Patrol*): `[31.5, 31.5] → [31.5, 36.5] → [27.5, 36.5] → [27.5, 31.5] → [31.5, 30.5] → [31.5, 27.5]` |
| **Regressão de mapas bloqueados** | `validate_map()` passou a verificar cada trecho de patrulha considerando apenas portas `passage` abertas, impedindo que waypoints atravessem paredes ou móveis. |
| **Guardas presos ao investigar** | Novo roteamento em grade (`_guard_route()` e `navigate_guard()`): usa todas as portas abertas, desvia de obstáculos, guarda cache por `(floor(tx), floor(tz), len(open_doors))` e encerra a busca quando o alvo é inalcançável. |
| **Agachar (`Q`) sem efeito no alcance visual** | Adicionado `CROUCH_VISION_FACTOR = 0.72`: quando agachado e sem carga pesada, o alcance visual dos guardas cai para **72%** do normal (no servidor e no desenho do cone no cliente). |
| **Aviso de risco de voz impreciso** | `guard_hears()` centralizou a verificação acústica usada tanto por `emit_noise()` quanto por `voice_guard_risk()`, garantindo que o aviso do HUD corresponda ao que os guardas realmente escutam. |
| **Feedback preso na tela** | `PrisonPlayer` passou a expirar mensagens automaticamente após `FEEDBACK_TICKS = 4.5 s`. |

### 2.2 Visual e renderização (`game/scripts/world/cell_block_map.gd`, `pa_assets.gd`, `cell_block.gd`)

- **Cones de visão com raycast real contra paredes e portas fechadas:** `_sight_ray()` (DDA em grade sobre `sight_grid`) recorta os cones de guardas, câmeras CCTV e holofote costeiro contra tiles opacos (`#XFU `) e portas fechadas. Quando uma porta abre, `sight_grid` é atualizado imediatamente.
- **Contorno fechado e base circular:** `_draw_cone()` fecha o polígono de volta em `center` antes de traçar o contorno, com arco suave de `0.4` tile sob cada guarda.
- **Interpolação sincronizada:** `_guard_position()` e `_player_position()` usam a posição interpolada do node visual para cones, anéis de rádio e ondas de voz, eliminando descompasso entre corpo e cone.
- **Camadas `z_index` e `LIGHT_MODE_UNSHADED`:** separação limpa entre `cone_layer` (`z = 14`), `entities_layer` (`z = 20`, com `y_sort_enabled = true`), `overlay_layer` (`z = 26`) e `speech_layer` (`z = 28`). Cones, tags, overlays e balões de fala usam `CanvasItemMaterial.LIGHT_MODE_UNSHADED` para manter legibilidade em qualquer fase/blecaute.
- **Sprites e detalhes de personagem (`pa_assets.gd`):**
  - Sombra de chão separada em sprite dedicado (`char_shadow`), ficando sempre atrás do corpo e das mãos.
  - Lanterna dedicada (`guard_torch`) girada conforme `dir` durante blecaute.
  - Cinto presente também na vista lateral; fivela dourada exibida apenas na vista frontal.
  - Mãos reordenadas atrás do corpo quando o personagem vira de costas (`move_child(body, 3 if facing == "back" else 1)`).
- **Y-sorting global:** jogadores, guardas e NPCs compartilham `entities_layer` ordenado pela coordenada Y dos pés.
- **Medidor de suspeita:** barra compacta sobre o guarda quando `suspicion > 0.05`, interpolando de amarelo → laranja → vermelho.
- **Snap de teleporte:** `animate_character()` faz snap imediato quando o deslocamento passa de `2.5 * TILE` (ex.: captura ou túnel). Em [cell_block.gd](../game/scripts/cell_block.gd), `partner_avatar` recebe snap para `next.partner` **antes** de ficar visível, evitando deslizar através de paredes após sair da sombra.
- **Prévia de patrulha do Navigator (`F`):** seta direcional colorida por estado (`#52f2d6` patrulhando, `#ff7545` perseguindo/investigando).

---

## 3. Fluxo detalhado dos 3 Atos do 1º Nível

### Ato 1 · Saída assimétrica e lockpick de 2 pinos
1. Ambos iniciam em celas separadas (`Navigator` em `[3.5, 3.5]`, `Smuggler` em `[33.5, 3.5]`). `partner` não é enviado e sinais manuais ficam bloqueados.
2. O `Navigator` lê a tatuagem de **3 símbolos** com `M` (privada — nunca enviada ao `Smuggler`), pode falar com `Inmate 102` através da parede da cela e abre a porta `n` com `E` quando o *West Wing Officer* se afasta.
3. O `Smuggler` precisa arrombar a própria porta `s` (`lockpicks.smuggler_cell`, **2 pinos**, sem chave necessária). Segurar `E` levanta o pino; soltar dentro da zona verde trava o pino. Errar emite ruído (`4.8` tiles) no lado da galeria e alerta o *East Wing Officer*.

### Ato 2 · Fio de cobre, distração, grade central e painel de 3 símbolos
1. O `East Panel` (`P`, em `[24.5, 9.5]`) começa com a fiação cortada (`panel_repaired = false`).
2. O `Navigator` recolhe o **Copper Wire** (`copper_wire`, em `[6.5, 12.5]`, parede sul da galeria oeste). O **Laundry Cart** (`laundry_cart`, em `[12.5, 12.5]`) pode ser acionado com `E` para distrair o *West Wing Officer* e criar máscara acústica.
3. O `Navigator` deposita o fio na escotilha `gallery_bars` (`[18.5, 10.5]`) e o `Smuggler` recolhe pelo lado leste.
4. **Comunicação visual limitada (`SIGNAL_RANGE = 5.0`):**
   - A distância entre a grade central (`[18.5, 10.5]`) e o painel `P` (`[24.5, 9.5]`) é de ~**6,1 tiles**, acima de `SIGNAL_RANGE`. Sinais enviados enquanto o `Smuggler` está no painel falham com `Signal blocked` e `partner` é omitido de `view()`.
   - Ambos precisam se encontrar na grade central (`<= 5.0` tiles e com linha de visão) para `partner_in_sight = true`. O HUD exibe `PARTNER IN SIGHT · SIGNALS CLEAR` (ou `OUT OF SIGHT · MOVE TO BARS`).
5. O `Navigator` envia os **3 símbolos na ordem da tatuagem** (`C` + `1`/`2`/`3`).
6. O `Smuggler` volta ao painel `P`, repara a fiação com `E` (consome `copper_wire`), ativa o painel com `E` e insere os 3 símbolos na ordem recebida. O HUD mostra o progresso ao vivo em 3 slots (`△ ○ _`).
   - Qualquer símbolo fora de ordem ou **nunca sinalizado pelo parceiro** reseta a sequência e emite ruído (`5.5` tiles).
   - Ao acertar os 3 símbolos, os portões `A` e `B` abrem simultaneamente.

### Ato 3 · Abertura sincronizada do Portão do Pátio (`Y`)
1. Os dois jogadores passam por `A` e `B` e se encontram no corredor inferior (`m`, dentro de `REUNION_RADIUS = 2.4` ao redor de `[17.5, 16.5]`).
2. Quando ambos estão posicionados, `hud.reunion_ready = true` e o `PrisonHUD` exibe a barra **Courtyard Gate** (`Hold E together with partner`).
3. Os dois precisam **segurar `E` juntos por `1,2 s`** (`REUNION_HOLD_TICKS`). Se qualquer um soltar, o progresso decai (`REUNION_DECAY = 6` ticks por tick).
4. Ao chegar a 100%, o portão `Y` abre, `reunited = true`, a varredura do Bloco de Celas se encerra e toda a prisão (Pátio, Refeitório, Biblioteca, Segurança, Manutenção, Armazém, Perímetro, Costa e Cais) fica liberada para as rotas do Túnel e do Barco.

---

## 4. Sistema de diálogos dos 18 NPCs

Todos os 18 NPCs definidos em [cell_block.json](../game/maps/cell_block.json) têm falas cadastradas em `DIALOGUE` ([server/cell_block.py](../server/cell_block.py)).

### Como funciona
- **Interação:** pressionar `E` perto de um NPC (ou através da parede compartilhada para vizinhos de cela) preenche `hud.dialogue` e exibe o cartão compacto de diálogo no `PrisonHUD` (acima da `action_pill`), com nome, badge de arquétipo, texto com quebra de linha automática, dica tática (`Tip:`) e `[G] Close`.
- **Balões no mundo:** o NPC exibe simultaneamente uma versão curta (`bubble`) em `speech_layer`, que acompanha sua posição e desaparece após `SPEECH_TICKS = 5.5 s`.
- **Fechamento limpo:** pressionar `G` fecha o diálogo no servidor **sem dropar itens**; afastar-se além de `DIALOGUE_LEAVE_RANGE = 3.8` tiles ou aguardar `DIALOGUE_TICKS = 8.0 s` também encerra o cartão.
- **Pistas únicas no feed:** falas marcadas com `clue=True` registram sua dica **uma única vez** no `LIVE PRISON FEED` (`revealed_clues`).
- **Fala ambiente no Bloco de Celas:** antes da reunião, os 4 presos celados chamam o jogador ao se aproximar (`AMBIENT_RANGE = 3.2`, cooldown `AMBIENT_CD_TICKS = 20.0 s`).
- **Reatividade ao progresso:** `story_stages(role)` escolhe automaticamente a fala mais atual entre `cells → wire → code → gate → escape` (além de `tunnel` e `boat` após a reunião).

### Presos do Bloco de Celas (guiam os 3 Atos)

| ID | Nome | Arquétipo | Estágios reativos | Papel narrativo |
| --- | --- | --- | --- | --- |
| `left_inner` | **Inmate 102** | `inmate` (Cellmate) | `cells`, `wire`, `code`, `gate`, `escape`, `tunnel` | Avisa sobre a varredura e o agachamento (`Q`), aponta o `Copper Wire` na parede sul, lembra a tatuagem (`M`), o portão `Y` e, depois, o ponto oco do túnel. |
| `left_outer` | **Inmate 103** | `inmate` (Cellmate) | `cells`, `wire`, `code`, `gate`, `escape` | Ensina a não gritar (`V`) perto de guardas, usar o `Laundry Cart` como distração e respeitar o alcance visual das grades (`C`). |
| `right_inner` | **Inmate 104** | `inmate` (Cellmate) | `wire`, `code`, `gate`, `escape` | Explica que o painel está sem fio e precisa de cobre pela escotilha, alerta que erro no painel faz barulho e aponta a sabotagem elétrica depois. |
| `right_outer` | **Inmate 105** | `inmate` (Cellmate) | `cells`, `wire`, `code`, `gate`, `escape` | Orienta o lockpick de 2 pinos na cela do `Smuggler`, o bolso falso contra visão direta (não contra revista) e o atalho da Biblioteca. |

### NPCs-chave do Pátio, Refeitório e Biblioteca (14 restantes)

| ID | Nome | Arquétipo | Estágios | Dica / papel principal |
| --- | --- | --- | --- | --- |
| `canteen_cook` | **Chef Sal** | `cook` | `escape`, `tunnel` | Aponta a `Metal Spoon` na mesa oeste e o `MEAL ALIBI` de 45 s ao montar um tabuleiro. |
| `brawler_bruno` | **Bruno** | `brawler` | `escape` | Aceita 1 `Favor` da sinuca para iniciar briga no refeitório e desviar o `Canteen Guard`. |
| `brawler_rico` | **Rico** | `brawler` | `escape` | Mesmo papel de contratação de briga por 1 `Favor`. |
| `bookworm_1` | **Arthur** | `bookworm` | `escape`, `boat` | Indica a planta do barco no Escritório do Diretor e explica o reparo em dupla no cais. |
| `bookworm_2` | **Leo** | `bookworm` | `escape`, `boat` | Indica o atalho da Biblioteca (`Service Key` + 3 pinos) e o embarque conjunto no barco. |
| `hustler_1` | **Slick Eddie** | `hustler` | `escape` | Explica como ganhar 1 `Favor` vencendo 2 bolas na mesa de sinuca. |
| `hustler_2` | **Milo** | `hustler` | `escape` | Orienta mira/força na sinuca e uso de `Favors` com Bruno ou Rico. |
| `athlete_1` | **Tank** | `athlete` | `escape` | Explica o buff `+STRENGTH` (90 s) na academia do pátio. |
| `athlete_2` | **Diesel** | `athlete` | `escape`, `boat` | Relaciona `+STRENGTH` ao transporte da `Boat Timber` pesada. |
| `athlete_3` | **Vance** | `athlete` | `escape` | Indica que `+STRENGTH` acelera a escavação do túnel. |
| `athlete_4` | **Koda** | `athlete` | `escape` | Avisa que errar repetições na academia faz barulho para o *Yard Warden*. |
| `yard_walker_1` | **Gabe** | `inmate` | `escape` | Alerta sobre a varredura do holofote da torre costeira. |
| `yard_walker_2` | **Sam** | `inmate` | `escape` | Indica os 3 disjuntores da estação de energia na Manutenção (blecaute de 25 s). |
| `yard_walker_3` | **Cruz** | `inmate` | `escape` | Relembra que apenas as celas são seguras durante `Lockdown`. |

---

## 5. Contrato JSON atualizado (`map_version: 6`)

### Raiz de `view(role)`
| Campo | Tipo | Descrição |
| --- | --- | --- |
| `map_version` | `int` | Atualizado para **`6`** (clientes incompatíveis são avisados no lobby). |
| `partner_in_sight` | `bool` | `true` quando ambos estão fora das celas, dentro de `SIGNAL_RANGE = 5.0` e com linha de visão livre. |
| `partner` | `[x, z]` (opcional) | **Omitido** quando o parceiro não está visível. Enviado apenas quando `partner_in_sight` é `true` ou após `reunited` com linha de visão livre. O cliente faz snap antes de reexibir `partner_avatar`. |
| `npcs[]` | `Array<Object>` | Agora inclui `speech` (`str`), `speech_ttl` (`float`) e `can_talk` (`bool`) para renderizar balões e marcação `[E]`. |

### Campos de `view.hud`
| Campo | Tipo | Uso no cliente |
| --- | --- | --- |
| `objective` | `str` | Objetivo autoritativo do servidor (ex.: `"Act 1 · Pick your cell lock..."`, `"Act 2 · Pass the Copper Wire..."`, `"Act 3 · Both hold E..."`). |
| `prompt` | `str` | Prompt contextual autoritativo da interação mais prioritária (`E   Pick your cell lock (2 pins)`, `E   Rewire panel with Copper Wire`, `E   Talk to Inmate 102`, `Hold E together   Unbolt Courtyard Gate (XX%)`). |
| `clue_sequence` | `Array<str>` | (Navigator, com tatuagem aberta) Sequência de 3 símbolos, ex.: `["Triangle", "Square", "Circle"]`. Formatada com ícones em `cell_block.gd`. |
| `clue` | `str` | String legada compatível (`"Triangle → Square → Circle"` quando aberta). |
| `panel_repaired` | `bool` | `false` enquanto o painel `P` precisa do `copper_wire`. |
| `panel_progress` | `int` | Quantidade de símbolos já aceitos no painel (`0..3`). |
| `panel_length` | `int` | Tamanho total da sequência (`3`). |
| `panel_entered` | `Array<str>` | Símbolos já inseridos na tentativa atual, usados para exibir `△ ○ _`. |
| `reunion_ready` | `bool` | `true` quando ambos estão dentro de `REUNION_RADIUS` no corredor inferior. |
| `reunion_hold` | `float` | Progresso normalizado (`0.0..1.0`) da abertura sincronizada do portão `Y`. |
| `dialogue` | `Object` | `{}` quando fechado, ou `{ npc_id, speaker, archetype, text, hint, ttl }` quando aberto. |

---

## 6. Guia de verificação

### 6.1 Testes automatizados do servidor (Python)
Na raiz do repositório:

```sh
.venv/bin/python -m unittest discover -s server/tests -v
```

No Windows PowerShell:

```powershell
.venv\Scripts\python.exe -m unittest discover -s server/tests -v
```

Os **63 testes** validam: loops completos de patrulha de todos os guardas, roteamento e desistência em alvos inalcançáveis, `CROUCH_VISION_FACTOR`, alinhamento de voz e audição, lockpick de 2 pinos na cela, fluxo completo dos 3 Atos do 1º Nível, bloqueio de sinais a partir do painel `P`, todos os diálogos dos 18 NPCs, cooldown de balão ambiente, pistas únicas no feed e fechamento por `G`/distância/tempo.

### 6.2 Teste de integração no cliente (Godot)
Com o servidor em execução (`server/server.py`) e Godot 4.8 instalado:

```sh
godot --headless --path game --import
godot --headless --path game --script res://tests/cell_block_playthrough.gd
```

O script [cell_block_playthrough.gd](../game/tests/cell_block_playthrough.gd) exercita o fluxo completo do 1º Nível com dois clientes reais: leitura privada da tatuagem de 3 símbolos, diálogo com `Inmate 102` (card no `PrisonHUD` + balão no mundo + fechamento com `G`), saída assimétrica (`n` e lockpick 2 pinos em `s`), coleta e passagem de `copper_wire` em `gallery_bars`, sinal bloqueado do painel `P`, reparo e código de 3 símbolos abrindo `A`/`B`, abertura sincronizada do portão `Y` com barra de progresso e entrada independente no pátio.

### 6.3 Roteiro manual com 2 clientes
1. Inicie `server/server.py` e abra duas instâncias do jogo conectando em `ws://127.0.0.1:8765`.
2. **Navigator** cria sala e passa o código; **Smuggler** entra.
3. No **Ato 1**, fale com `Inmate 102` (`E`) pela parede e feche com `G`. Observe o `West Wing Officer` se afastar e abra `n` (`E`). Como **Smuggler**, arrombe a porta `s` (2 pinos: segurar `E` e soltar na zona verde).
4. No **Ato 2**, agache (`Q`) para reduzir o cone de visão. Como **Navigator**, pegue `Copper Wire` na parede sul (ou distraia o guarda com o `Laundry Cart`) e deposite na grade central (`gallery_bars`). Teste enviar um sinal com o **Smuggler** ainda no painel `P` e confirme `Signal blocked`. Reúnam-se nas grades, repassem os 3 símbolos e concluam o painel observando os slots `△ ○ _`.
5. No **Ato 3**, cruzem `A` e `B` até o corredor inferior, vejam a barra de progresso de `Y` aparecer e segurem `E` juntos até destrancar o pátio.
6. Confirme visualmente que cones de guardas/CCTV não atravessam paredes nem portas fechadas, que a barra de suspeita surge ao ser visto e que balões de fala acompanham os NPCs.

---

## 7. Assets externos (`references.md`)

Nenhum asset externo novo foi adicionado nesta entrega. Todos os novos elementos gráficos (`char_shadow`, `guard_torch`, ajustes de cinto/fivela e HUD tático) são gerados proceduralmente em [pa_assets.gd](../game/scripts/world/pa_assets.gd) e [prison_hud.gd](../game/scripts/ui/prison_hud.gd), mantendo o registro de créditos em [references.md](../references.md) atualizado.
