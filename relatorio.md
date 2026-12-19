# Relatório e Plano de Execução · Mecânicas Avançadas e Evolução do Lock’em Up

> **Objetivo deste documento:** consolidar os problemas identificados no protótipo atual (rotina superficial, facilidade de progressão solo, pouca densidade de vida na prisão, ausência de minijogos táteis e começo de partida pouco verossímil) e estruturar um **plano profissional de execução em fases** para transformar **Lock’em Up** em um jogo cooperativo de fuga prisional profundo, imersivo e sistêmico — combinando referências como *Prison Architect*, *The Escapists 2*, *A Way Out*, *Hitman* e *Splinter Cell*.

---

## 1. Diagnóstico do Estado Atual (O que precisa evoluir)

| Problema observado hoje | Impacto na experiência | Direção da solução |
| --- | --- | --- |
| **Abertura artificial na cela** | O jogador simplesmente abre a própria porta com `E` sem consequência nem contexto prisional. | Introduzir **relógio prisional com toque de rotina**, abertura sincronizada das celas e escolta de presos para o refeitório/pátio pelos guardas. |
| **Ciclo dia/noite acelerado e cosmético** | As fases (45s/35s/25s) trocam rápido demais e mudam quase apenas a cor da tela; nada muda de verdade na prisão. | Adotar **cronograma estruturado (relógio 24h)** com impacto real em portas, turnos, iluminação, lanternas, câmeras e comportamento dos NPCs. |
| **Patrulhas previsíveis e repetitivas** | Os guardas repetem loops geométricos simples nos cantos da ala (ex.: West Wing) sem reagir ao contexto. | Criar **IA de patrulha orientada a tarefas** (escolta, inspeção de celas, troca de turno, reforço por rádio e rondas dinâmicas por semente). |
| **Liberdade excessiva que permite jogar solo** | Após a porta inicial, um único jogador consegue driblar guardas, pegar a colher, cavar o túnel e escapar quase sem precisar do parceiro. | Projetar **liberdade guiada com interdependência obrigatória**: cada marco de fuga exige dois jogadores em papéis complementares e camadas progressivas de segurança. |
| **Prisão vazia e estática** | Apenas 4 NPCs estáticos ao lado das celas deixam o ambiente sem vida. | Ampliar para **16–24 reclusos NPCs com rotina própria**, concentrados por zonas (refeitório, biblioteca, **academia no pátio**, sala comum). |
| **Interações secas (apenas apertar `E`)** | Falta tato, tensão e variedade nas ações do dia a dia e da fuga. | Associar **minijogos curtos em tempo real** (lockpicking de pinos com pressão, sinuca, supino/barra, ritmo de escavação, sabotagem) e **micro-cutscenes rápidas** aos momentos-chave. |

> **Regra de ouro para desenvolvimento:** enquanto estamos validando mecânicas novas, manter uma flag de servidor (`--sandbox-start` / `--fast-clock`) para permitir testes rápidos sem esperar o ciclo completo do relógio. A abertura cinematográfica com escolta entra como camada final de experiência (Fase 5).

---

## 2. Arquitetura de Sistemas Avançados (O que construir)

### 2.1 Rotina Prisional Real, Relógio 24h e Escolta de Presos
Substituir o ciclo atual de 105 segundos por um **dia prisional legível** (~6 a 8 minutos por dia completo, com relógio `HH:MM` no HUD e sinal sonoro/visual de sirene/sino):

| Horário | Período | O que acontece na prisão | Regra para os jogadores |
| --- | --- | --- | --- |
| `07:00` | **Chamada (Roll Call)** | Sino toca, portas das celas abrem automaticamente em sequência. Todos os presos saem em direção ao pátio/galeria. | Ficar na cela ou desviar do fluxo chama atenção imediata do guarda escolta. |
| `08:00` | **Café da Manhã (Canteen)** | NPCs marcham em fila até o refeitório e sentam às mesas; guardas escoltam e vigiam as entradas. | Sair da fila ou ficar para trás na galeria faz o guarda interceptar e escoltar de volta (ou revistar). |
| `10:00` | **Pátio & Academia (Yard)** | Presos se espalham pelo pátio, academia, sinuca e biblioteca. Guardas patrulham perímetro e torres. | Melhor janela para atividades sociais, treino, trocas com NPCs e observação de rotas. |
| `14:00` | **Trabalho / Tempo Livre** | Setores de serviço (Lavanderia, Manutenção, Biblioteca) abrem para trabalho supervisionado. | Permite coletar ferramentas, estudar plantas, acionar distrações e preparar rotas. |
| `18:00` | **Jantar & Troca de Turno** | Novo fluxo no refeitório; durante 30s ocorre a **troca de turno dos guardas** (janela tática curta!). | Momento de ouro para atravessar corredores vigiados ou executar ações ruidosas. |
| `21:00` | **Toque de Recolher (Lockdown)** | Sirene avisa 20s antes; portas das celas fecham e trancam. Luzes principais apagam; **holofotes das torres, lanternas dos guardas e câmeras noturnas** ficam ativos. | Sair da cela à noite exige **lockpicking / chave copiada / túnel** e stealth real. |

---

### 2.2 IA Avançada de Guardas, Calor Prisional (*Prison Heat*) e Forense
Transformar os guardas de "cones móveis em retângulo" em um sistema sistêmico de segurança:

1. **Comportamentos contextuais de patrulha**:
   - **Escolta de rotina**: acompanham os presos entre celas → refeitório → pátio e bloqueiam quem tenta escapar da fila ou voltar para áreas vazias.
   - **Inspeção de celas (*Cell Inspection*)**: periodicamente um guarda entra em celas aleatórias para checar contrabando e procurar sinais de escavação.
   - **Troca de turno e cobertura por rádio**: ao confirmar uma infração grave, o guarda usa o **rádio** (animação + som de bip por 2s — janela para fugir ou cancelar exposição!) chamando o guarda mais próximo para flanquear.
   - **Patrulha noturna com lanterna**: durante `Lockdown`, o campo de visão geral diminui, mas o feixe da lanterna alcança mais longe e ilumina a escuridão.
2. **Nível de Calor / Alerta Global da Prisão (*Prison Heat* 1 → 5)**:
   - *Nível 1 (Calmo)*: rotina normal, revistas apenas se houver suspeita direta.
   - *Nível 2 (Desconfiado)*: guardas param com mais frequência, revistas aleatórias nas entradas do refeitório/pátio.
   - *Nível 3 (Alerta)*: guardas patrulham em duplas em áreas críticas e checam esconderijos suspeitos.
   - *Nível 4 (Emergência)*: holofotes das torres varrem o pátio/perímetro, portas de atalho trancam automaticamente.
   - *Nível 5 (Lockdown / Shakedown)*: revista geral nas celas; tudo que não estiver bem disfarçado é confiscado.
3. **Evidências Físicas e Ocultação (*Cover-up*)**:
   - **Disfarçar o túnel**: ao parar de cavar na cela, o jogador precisa **puxar o tapete ou a cama de volta sobre o buraco** (`E`). Se deixar o buraco exposto durante uma inspeção, o guarda descobre o túnel e dispara *Shakedown*!
   - **Ausência de objetos críticos**: roubar uma chave ou ferramenta importante faz o guarda notar a falta após algum tempo — incentivando fazer um **molde de chave em massa/sabonete** (devolvendo a chave original ao lugar sem levantar alarme, inspirado em *The Escapists 2*!).
   - **Rastros de sujeira / portas abertas**: deixar portas restritas escancaradas ou derrubar terra na galeria chama atenção da patrulha.

---

### 2.3 Liberdade Guiada e Cooperação Obrigatória (Design Anti-Solo)
Garantir que **nenhum jogador consiga resolver a fuga sozinho**, sem engessar o jogo num corredor linear:

- **Estrutura em Camadas de Segurança (*Guided Freedom*)**:
  - **Camada 1 — Bloco de Celas e Pátio**: acessível via rotina; exige coordenação para quebrar a rotina sem ser barrado pelo guarda escolta (ex.: um provoca distração/briga ou mantém o guarda ocupado enquanto o outro desvia para o setor alvo).
  - **Camada 2 — Setores Restritos (Segurança, Manutenção, Direção)**: protegidos por fechaduras de pinos, câmeras CCTV ou painéis duplos. Um jogador vigia/desliga a câmera ou segura o disjuntor enquanto o outro infiltra e coleta o item-chave.
  - **Camada 3 — Perímetro e Fuga Final**: holofotes das torres, cerca energizada ou saída vigiada. Só é possível concluir quando os dois executam papéis simultâneos e escapam juntos.
- **Interdependência mecânica nas rotas**:
  - **Túnel**: escavar exige vigia real (o guarda faz ronda na galeria e inspeciona celas); o parceiro precisa distrair/segurar o guarda, ativar máscara acústica ou descartar a terra da escavação no pátio/vaso sanitário enquanto o outro cava!
  - **Barco**: transportar a madeira pesada exige passagem por portão controlado em dupla + **minijogo cooperativo de reparo** (um ajusta a peça no casco, o outro testa a vedação/suporte no cais e passa o feedback) + desativação temporária do holofote da torre costeira!
  - **Saída de Serviço (Rota 3)**: exige sincronização de dois painéis/alavancas distantes + desativação das câmeras CCTV na Segurança.
- **Assimetria real de habilidades entre papéis**:
  - **Navigator (O Estrategista)**: leitura de patrulhas (`F`), visão de plantas/circuitos elétricos, hacking/desativação de câmeras e painéis, memorização de códigos/tatuagem.
  - **Smuggler (O Infiltrador)**: bolso falso imune a detecção visual, perícia em lockpicking de pinos, facilidade em negociar favores com NPCs e passar itens ocultos por revistas simples.

---

### 2.4 Prisão Viva: População de NPCs, Zonas Sociais e Economia Prisional
Expandir o ecossistema social da prisão para que o jogador se sinta dentro de uma penitenciária funcional:

- **16 a 24 Reclusos NPCs com perfis e rotinas**:
  - Circulam de acordo com o relógio (celas → refeitório → pátio/academia/biblioteca → celas).
  - **Perfis reconhecíveis visualmente**:
    - *Atletas* (concentrados na Academia do Pátio);
    - *Jogadores de Sinuca / Sala Comum* (reunidos nas mesas de recreação);
    - *Encrenqueiros* (podem iniciar brigas espontâneas ou contratadas no refeitório);
    - *Contrabandista NPC* (troca itens por fichas/favores em local discreto);
    - *Dedo-duro / Informante* (se vir você cometendo crime óbvio, pode correr avisar um guarda!).
- **Nova Zona no Pátio — Academia ao Ar Livre (`YARD GYM`)**:
  - Equipada com bancos de supino, barras fixas, halteres e sacos de pancada.
  - Concentra 4–6 presos treinando durante o período do pátio, criando movimentação natural e cobertura social autêntica.
- **Sistema de Favores & Economia Prisional**:
  - Completar pequenos pedidos de NPCs ou vencer uma partida de sinuca concede **Fichas / Favores** que podem ser gastos para:
    - Comprar pistas sobre a rotina dos guardas ou localização de itens;
    - Contratar dois NPCs para **iniciar uma briga no refeitório** no momento exato que a dupla escolher;
    - Conseguir um clipe/gazua improvisada ou uniforme de serviço.

---

### 2.5 Atividades Imersivas, Minijogos Táteis e Micro-Cutscenes

#### A. Atividades do Cotidiano com Benefício Real de Gameplay
Cada atividade secundária tem um minijogo curto (5–15 segundos) que recompensa o jogador com **atributos temporários ou vantagens táticas** (estilo *The Escapists 2* + *A Way Out*):

| Atividade | Local | Minijogo | Recompensa prática na fuga |
| --- | --- | --- | --- |
| **Academia (Supino / Barra)** | Pátio (`YARD GYM`) | Barra de ritmo/força (apertar no ponto verde para levantar o peso). | **+Força (buff temporário)**: carrega `Boat Timber` mais rápido, escava mais rápido e abre grades emperradas. |
| **Jogar Sinuca** | Pátio / Sala Comum | Minijogo rápido de mira e força de tacada (1 a 3 bolas, pode ser jogado **em dupla** ou contra NPC!). | Melhora **Reputação** com NPCs (libera favores/trocas), serve como álibi natural diante dos guardas e permite trocar itens discretamente perto da mesa. |
| **Estudar na Biblioteca** | Biblioteca | Quebra-cabeça curto de associação de símbolos/plantas. | **+Intelecto (buff temporário)**: aumenta a janela de acerto no lockpicking e reduz o tempo de sabotagem em painéis. |
| **Montar Tabuleiro** | Refeitório (`K`) | Escolher 2 porções no balcão com o NPC cozinheiro. | Define qual mesa você pode ocupar legitimamente — permitindo sentar bem ao lado da `Metal Spoon` sem levantar suspeita. |
| **Trabalho na Lavanderia** | Manutenção / Serviço | Separar uniformes rapidamente sob supervisão. | Acesso legítimo a setor restrito + chance de desviar um **Uniforme de Serviço / Guarda** como disfarce! |

#### B. Minijogos Táteis para Todas as Ações Críticas (sempre em tempo real!)
*Regra essencial:* durante qualquer minijogo, a prisão **continua rodando ao vivo** — o jogador pode cancelar a qualquer segundo (`Esc` / soltar) para se esconder, enquanto o parceiro vigia o corredor!

1. **Lockpicking com Pressão de Pinos** (portas de celas à noite, atalho `J`, armários):
   - Interface compacta mostrando **3 a 4 pinos de mola** + ferramenta de tensão.
   - O jogador move entre os pinos (`A/D`), aplica pressão (`W`/`Espaço`), sente/vê o pino **tremer e dar o clique metálico** no ponto exato e trava o pino.
   - Errar a pressão faz **barulho audível aos guardas** e desgasta a gazua/chave!
2. **Escavação e Corte de Grade com Ritmo Acústico**:
   - Barra de pulso sincronizada com o ambiente: apertar no pico do barulho do compressor/exaustor ou carrinho dá **dobro de progresso com zero ruído**; fora do ritmo faz som alto.
3. **Sabotagem Elétrica / CCTV (Navigator)**:
   - Desviar energia de um circuito (conectar 3 nós/fusíveis) para derrubar câmeras ou holofotes das torres por 25 segundos enquanto o parceiro atravessa o pátio/cais.
4. **Reparo Cooperativo do Barco (Navigator + Smuggler)**:
   - Um jogador escolhe encaixe/alinhamento da madeira no casco; o parceiro puxa o teste no suporte do cais, lê o medidor de pressão/vazamento e sinaliza o ajuste correto.
5. **Descarte de Terra da Escavação**:
   - Cada etapa cavada gera 1 saco de terra que precisa ser despejado no vaso sanitário da cela ou espalhado no pátio (evitando que guardas encontrem excesso de entulho na cela!).

#### C. Micro-Cutscenes Rápidas (1.5s a 3.5s, cinematográficas no estilo 2D)
Pequenas cenas de câmera/UI (sem travar o ritmo do jogo e com opção de pular) para elevar muito o acabamento e o valor de produção:
- **Abertura do dia**: relógio bate `07:00`, sirene toca, câmera desliza pelo bloco mostrando as portas das celas destrancando em cascata e os presos saindo em fila.
- **Primeiro contato nas grades**: zoom suave destacando Navigator e Smuggler trocando o primeiro sinal.
- **Evento da briga**: alerta curto na borda da tela + câmera foca rapidamente os dois NPCs brigando no refeitório e o guarda correndo para apartar.
- **Conclusão de rota (Finais Cinematográficos)**:
  - *Túnel*: os dois descendo a escada do alçapão, emergindo na areia sob o luar e correndo pela costa.
  - *Barco*: empurrando o barco consertado na água e navegando para fora da ilha enquanto o holofote da torre passa raspando atrás deles!

---

### 2.6 Mecânicas Profissionais Extras (Diferenciais de Alto Nível)
Recursos inspirados em jogos AAA/Indie de referência para elevar ainda mais a profundidade tática:

1. **Câmeras de Segurança (CCTV) + Sala de Monitoramento**:
   - Câmeras montadas nos corredores da Segurança e Manutenção com cones de varredura próprios; desativáveis temporariamente na Sala de Segurança ou cortando energia em `Utilities`.
2. **Sistema de Disfarces + Guardas "Enforcers" (*Hitman*)**:
   - Vestir uniforme de manutenção ou de guarda permite circular em setores tolerados/restritos, mas guardas veteranos (marcados com ícone de estrela/olho) reconhecem rostos estranhos de perto.
3. **Sistema de Cópia de Chave com Massa/Sabonete (*The Escapists*)**:
   - Pegar a chave de um guarda distraído/mesa, pressionar no molde de sabonete (minijogo rápido de 3s) e **devolver a chave original** antes que o guarda perceba o sumiço e dispare *Lockdown*!
4. **Cães Farejadores / Alerta de Contrabando (Heat Nível 3+)**:
   - Quando a prisão entra em alerta alto, um guarda com cão patrulha corredores principais — capaz de farejar até itens ocultos no bolso falso do Smuggler (forçando o uso dos esconderijos nos colchões!).
5. **Comunicação Tática Não-Verbal Expandida**:
   - **Batidas em canos/paredes** (enviar 2 padrões de aviso entre celas sem linha de visão, audíveis a guardas muito próximos).
   - **Mapa compartilhado com marcações (Pings)**: o Navigator marca no mapa/chão um alvo ou alerta temporário visível para o parceiro.
6. **Menu de Pausa Compartilhado + Sistema de Semente Reproduzível**:
   - `Esc` abre menu de pausa compartilhado (pausa a simulação para ambos com opções *Retomar*, *Reiniciar Partida*, *Configurações de Áudio* e *Sair da Sala*).
   - Cada sala gera um código de **Semente da Prisão** (ex.: `SEED-4821`) que define variações de patrulhas, eventos e posições secundárias, permitindo rejogabilidade alta.

---

## 3. Plano de Execução por Fases (Roadmap Técnico)

A ordem foi pensada para **entregar valor jogável em cada marco** sem travar os testes rápidos de mecânica:

| Fase | Foco Principal | Entregas Concretas | Critério de Conclusão |
| --- | --- | --- | --- |
| **Fase 1 · Segunda Rota & Minijogos Core** | Fechar o jogo com **2 rotas completas** + primeiros minijogos táteis | • Rota 2 completa (**Barco Abandonado**: entrega de madeira + minijogo cooperativo de reparo + embarque conjunto).<br>• **Lockpicking de pinos com pressão** na porta `J` (`Service Key`) e armários.<br>• **Disfarce do buraco do túnel** (cobrir com tapete) + menu de pausa compartilhado (`Esc`). | Dupla consegue vencer pelo Túnel **ou** pelo Barco na mesma partida; fechadura de pinos funciona em tempo real com cancelamento seguro. |
| **Fase 2 · Prisão Viva & Atividades Sociais** | Densidade de NPCs, Academia no Pátio e atividades jogáveis | • Expandir população para **16–20 NPCs** com agendas por setor.<br>• Criar **Academia no Pátio (`YARD GYM`)** com minijogo de supino/barra (`+Força`).<br>• Implementar **Sinuca jogável** + **Tabuleiro do Refeitório (`K`)** + **Briga de NPCs** no refeitório. | Prisão parece viva e movimentada; treinar e jogar sinuca geram benefícios reais (buffs/reputação/favores) e a briga desvia o guarda da colher. |
| **Fase 3 · Interdependência Cooperativa & Segurança Profunda** | Eliminar a fuga solo e aprofundar o stealth sistêmico | • Travar progressão com **ações simultâneas em dupla** (disjuntor/câmera/holofote + execução).<br>• Implementar **Câmeras CCTV**, **Sabotagem Elétrica** em Utilities e **Cópia de Chave** com devolução.<br>• Adicionar **Prison Heat (1–5)**, inspeção de celas e reforço de guardas por rádio. | Impossível completar uma rota sozinho sem o parceiro; ações deixam consequências reais e exigem planejamento tático da dupla. |
| **Fase 4 · Relógio Real, Dia/Noite Significativo & IA Dinâmica** | Substituir ciclo rápido por rotina estruturada de 24h | • Relógio 24h com 6 períodos distintos (`Roll Call`, `Canteen`, `Yard`, `Work`, `Dinner`, `Lockdown`).<br>• Troca de turnos de guardas, **lanternas dinâmicas** e holofotes de torres à noite.<br>• Rondas variadas (fim dos loops fixos nos cantos) + flag `--fast-clock` para testes. | Dia e noite transformam completamente a estratégia do jogo; guardas reagem ao horário e ao nível de alerta. |
| **Fase 5 · Abertura com Escolta & Micro-Cutscenes** | Polimento de narrativa ambiental e imersão final | • **Início realista da partida**: relógio toca, celas abrem em cascata, guardas escoltam os presos até o refeitório e impedem desvios fora de hora.<br>• **Micro-cutscenes rápidas** (abertura do turno, briga no refeitório, descida no túnel e partida de barco).<br>• Audio polish (ambiente sonoro da prisão, murmúrio do refeitório, sirenes, ondas do mar). | A partida começa com imersão cinematográfica imediata e fecha com finais memoráveis para ambas as rotas. |
| **Fase 6 · QA, Balanceamento & Lançamento** | Validação com jogadores reais e empacotamento | • Bateria de testes automatizados (Python + Godot) cobrindo todas as rotas, minijogos e capturas.<br>• Playtest com 3+ duplas novas em redes separadas (ngrok/Cloudflare) medindo tempo de espera de cada papel.<br>• Empacotamento Windows/Linux x86_64 e revisão de `references.md`. | Duplas novas entendem os papéis e conseguem fugir cooperando sem precisar de ajuda externa. |

---

## 4. Diretrizes de Engenharia (Para manter o projeto saudável)

1. **Servidor Python sempre autoritativo**: todos os minijogos (pinos, sinuca, academia, sabotagem, reparo do barco), o relógio 24h, o *Heat* e os NPCs são validados em `server/cell_block.py` para evitar dessincronização entre os dois jogadores online.
2. **Protocolo de minijogos unificado**: criar uma estrutura única `active_minigame` por jogador no servidor (`kind`, `station_id`, `state`, `progress`) para que o Godot renderize qualquer minijogo em um overlay modular sem duplicar lógica de rede ou cancelamento.
3. **Sem bloquear o jogo durante minijogos**: enquanto um jogador está no lockpicking, na sinuca ou no painel, o mundo continua simulando — o parceiro pode andar, vigiar e enviar `NOW` ou avisos, e qualquer movimento brusco/captura/queda cancela o minijogo com segurança.
4. **Modo de Teste Rápido preservado**: manter atalhos/flags de desenvolvimento para pular a escolta inicial e acelerar o relógio durante o desenvolvimento das Fases 1 a 4, ativando o fluxo completo por padrão na Fase 5.
5. **Registro de ativos externos**: qualquer sprite, fonte ou áudio externo adicionado ao longo das fases deve ser registrado imediatamente em [references.md](references.md) conforme [AGENTS.md](AGENTS.md).

---

## 5. Marco Concluído · 1º Nível, Comunicação Limitada, Diálogos de NPCs e Correção de Guardas

Documentação técnica completa disponível em [docs/NIVEL1_PUZZLES_NPCS_GUARDAS.md](docs/NIVEL1_PUZZLES_NPCS_GUARDAS.md) (`map_version: 6`).

### Principais entregas
- **1º Nível estruturado em 3 Atos (fim do "correr direto"):**
  - *Ato 1:* saída assimétrica das celas (`Navigator` abre `n`; `Smuggler` arromba a fechadura de **2 pinos** em `s`, onde errar faz barulho).
  - *Ato 2:* fiação cortada no `East Panel` (`P`), coleta do `Copper Wire` na galeria oeste (com distração do `Laundry Cart`), passagem pela escotilha `gallery_bars`, comunicação visual limitada (`SIGNAL_RANGE = 5.0` — bloqueada do painel `P`) e código de **3 símbolos** na ordem exata com slots ao vivo (`△ ○ _`).
  - *Ato 3:* abertura sincronizada do portão do pátio `Y` (ambos seguram `E` juntos por `1,2 s` com barra de progresso no HUD).
- **Sistema de diálogos reativos dos 18 NPCs:** falas por estágio da história (`cells → wire → code → gate → escape → tunnel/boat`), balões de fala sobre o personagem no mundo, cartão compacto de diálogo no `PrisonHUD` com dica destacada e fechamento por `G` (sem dropar itens), pistas únicas no `LIVE PRISON FEED` e falas ambientes dos 4 presos do Bloco de Celas.
- **Correções de guardas (simulação e visual):**
  - Waypoints desbloqueados para `courtyard_patrol`, `mess_patrol` e `security_patrol` + validação automática de trechos em `validate_map()`.
  - Pathfinding em grade para investigação (`_guard_route`), agachar (`Q`) reduzindo visão em `0.72x`, alinhamento entre `voice_guard_risk()` e `guard_hears()`, e expiração automática de feedback.
  - Cones de visão com raycast DDA contra paredes (`#XFU `) e portas fechadas, interpolação sincronizada, contorno fechado, camadas `z_index` + `LIGHT_MODE_UNSHADED`, sombra/lanterna/cinto/fivela/mãos, Y-sorting global, medidor de suspeita e snap de teleporte (`partner_avatar` nunca desliza através de paredes).
- **Verificação:** **63/63** testes Python aprovados em `server/tests/`; roteiro de integração atualizado em [game/tests/cell_block_playthrough.gd](game/tests/cell_block_playthrough.gd) (execução Godot pendente em máquina com Godot 4.8).
