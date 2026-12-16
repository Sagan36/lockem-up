# Plano de desenvolvimento · Lock’em Up

## Objetivo e escopo

Construir uma fuga cooperativa online em 2D para dois jogadores, cada um com a sua instância do jogo. A partida decorre numa prisão contínua. Navigator e Smuggler começam separados, trocam informação, abrem acessos e preparam uma das rotas de fuga disponíveis. **A fuga acontece uma única vez, quando ambos atravessam a saída que abriram e estão juntos na mesma zona exterior.** As portas e os puzzles internos alteram o mapa durante a partida.

A primeira entrega valida uma rota completa e prepara o estado do mapa para outras rotas de fuga. Inclui os dois papéis, patrulhas, sinais e voz de proximidade. A fuga inteira tem de funcionar só com sinais. A entrega proposta inclui cliente Windows e Linux x86_64, servidor Python e instruções para jogar pela Internet. A versão 2D abre nas salas online e cada jogador usa a sua instância. A demo local fica disponível como referência histórica. Inventário geral, combate e música dinâmica ficam para depois da primeira entrega.

## Ponto de partida

| Já existe na demo | Trabalho da versão 2D |
| --- | --- |
| Salas WebSocket para dois jogadores, códigos de convite, papéis separados e voz de proximidade. [Servidor](../server/server.py) · [Cliente online](../game/scripts/online/online.gd) | Preservar o fluxo de sala, versionar as mensagens e gerar no servidor uma vista de jogo para cada papel. O servidor já filtra o HUD privado e ainda envia as posições dos dois jogadores em todas as vistas. |
| Simulação Python partilhada pelo modo local e pelo servidor online. Duas fases reaproveitam uma planta fixa, um guarda com trajeto linear e um estado global de abertura. [Simulação](../server/session.py) | Passar para uma única planta com IDs de entidades, estados por objeto, patrulhas por percurso e checkpoints de equipa. |
| Câmaras 3D, geometria e modelos produzidos por `wing.gd`, HUD da demo, ícone e sons sintetizados. [Cliente](../game/scripts/main.gd) · [Cenário](../game/scripts/world/wing.gd) | Construir um mundo 2D e renovar a apresentação completa, preservando a lógica de entrada, lobby e captura de voz que se confirmar reutilizável. |
| Testes Python e percursos Godot automatizados, configuração de exportação Windows/Linux e script de pacote Linux. [README](../README.md#verify-and-package) · [Tracker da demo](DEMO_TRACKER.md) | Usá-los como referência de regressão. A validação da demo com microfones físicos e pares novos continua pendente no tracker. |

O plano parte do histórico da branch `feature/multiplayer-2d` e do plano anterior da prisão contínua. O GDD é citado no tracker da demo. O PDF não está no repositório, por isso o percurso detalhado, as quantidades e os limites abaixo são decisões propostas para implementação.

## Percurso e conteúdo da primeira versão

| Ordem | Setor | Cooperação e progressão | Assets que ensinam o setor |
| --- | --- | --- | --- |
| 1 | Bloco de celas | A dupla começa em celas opacas, em alas separadas e rodeada por celas ocupadas. Cada jogador abre a sua porta por dentro e explora a sua galeria. O primeiro contacto acontece através das grades entre as galerias. O Navigator transmite um símbolo e o Smuggler usa o painel para abrir os dois portões. Ambos atravessam e encontram-se fisicamente no corredor comum, que levará ao pátio. | Portas de cela, grades que permitem sinais, quatro reclusos NPC, painel de um símbolo, marcações de contacto e indicação da presença do parceiro. |
| 2 | Pátio e corredores comuns | A chegada dos dois ao corredor abre o portão do pátio em ambos os sentidos. A dupla pode circular pelos lados da cobertura e recuperar contacto visual ao contorná-la. O pátio dá acesso às rotas de serviço e do refeitório à medida que são implementadas. | Piso exterior, passagem pavimentada, pilhas de caixas, sinalética e indicação da direção do guarda. |
| 3 | Manutenção | O Navigator transmite três símbolos num ponto com linha de visão. O Smuggler confirma cada entrada no painel. O código correto arma duas alavancas. Um segundo de sobreposição abre o Service Gate e permite circular entre manutenção e segurança. | Painel de três ranhuras, confirmação/erro, alavancas A/B, indicador de progresso partilhado e portão. |
| 4 | Segurança, perímetro e exterior | A equipa observa a patrulha e atravessa a saída que abriu. A rota de serviço usa o portão exterior. A rota do refeitório usa uma passagem escavada depois de recuperar a colher. O primeiro a chegar vê o estado de espera. A chegada conjunta à zona de encontro termina a partida para ambos. | Silhueta do perímetro, portão exterior, passagem escavada, zona de reunião, cones de visão, alerta de deteção e ecrã de vitória. |

O Navigator recebe a parte privada da tatuagem e o Smuggler recebe as interações do painel e do clipe. Cada tarefa com espera dá ao parceiro uma ação clara, como observar o guarda, confirmar um símbolo ou preparar a alavanca. Um código errado limpa a entrada pendente. Soltar uma alavanca antes de completar um segundo repõe o progresso. Pistas partilháveis usam os símbolos já conhecidos, incluindo `NOW` para coordenar o momento de agir.

A planta 2D deve marcar spawns por papel, posições de sinal, portas e condições de abertura, alcance dos controlos, rotas das patrulhas e checkpoints seguros. Pátio e segurança usam a mesma família visual de guarda. A manutenção reutiliza os objetos interativos, com sinalética própria. Cada setor tem um caminho de reentrada que pode ser percorrido depois de aberto.

## Simulação, cenas e rede

- **Mapa comum.** Usar um ficheiro de dados versionado para limites dos setores, colisão, oclusão visual e acústica, spawns, patrulhas, pontos de interação e saída. Usar coordenadas 2D em células e IDs estáveis. Python e Godot leem a mesma revisão. A arte decorativa vive em `TileMapLayer` e as instâncias interativas ligam-se aos IDs do mapa. Uma validação verifica referências, spawns em chão livre, dimensões e alinhamento entre os dados e as cenas. A versão do mapa viaja no início da sessão para detetar builds incompatíveis.
- **Sessão.** Migrar de fases para estados por porta, item, puzzle e guarda. Guardar o progresso concluído ao abrir a saída das celas, o acesso de serviço e o Service Gate. Uma captura repõe o par nos pontos seguros correspondentes ao progresso mais recente e reinicia a patrulha e o puzzle em curso. Um item de progressão fica disponível no mundo ou no papel que o recolheu após a recuperação. Fechar painéis, limpar ações pendentes e parar o envio de voz durante a captura ou pausa.
- **Visibilidade e furtividade.** O servidor resolve movimento, visão, alcance de sinal, deteção e ruído a partir da planta. Grades bloqueiam movimento e deixam passar sinais e visão. Paredes opacas bloqueiam visão, e a configuração acústica determina o efeito na voz. O guarda patrulha, suspeita, investiga e retoma a rota. O cliente apresenta a direção e a área visível com a mesma geometria usada pelo servidor. Agachar, usar cobertura e atravessar a zona de visão têm de produzir o resultado anunciado pelos indicadores.
- **Vistas por papel.** Enviar posição e estado do jogador local, entidades visíveis e eventos partilhados necessários à cooperação. A posição do parceiro só é enviada quando ambos saem das celas e estão dentro do alcance e da linha de visão. Sair desse contacto oculta o parceiro e bloqueia os sinais. Enviar tatuagem, painel e demais estado privado só ao papel autorizado. O servidor gera e guarda a sequência da partida.
- **Cliente 2D.** Usar `Node2D`, `TileMapLayer` no cenário, `Camera2D` por cliente e HUD em `CanvasLayer` com elementos `Control`. Aplicar estados pelo ID de cada porta, guarda ou item. As animações seguem o estado do servidor. Numa captura ou reinício, atualizar posições e animações em conjunto para evitar mostrar um movimento que já foi desfeito. A manipulação da câmara, os avisos do HUD e os efeitos de som nunca determinam uma regra da partida. [Referência técnica já registada](../references.md#references-for-the-multiplayer-2d-plan)
- **Rede e fim da sessão.** Preservar criação/entrada de sala e push-to-talk. Versionar o protocolo antes de mudar as mensagens de estado e mostrar um erro claro caso as versões sejam incompatíveis. Validar o tamanho dos estados da prisão completa, tanto na partida como na mensagem inicial. A travessia é validada pelo servidor. O primeiro jogador pode voltar para dentro antes da vitória. A transição para vitória só acontece com a saída aberta e ambos presentes no exterior após a travessia. É emitida uma vez e congela a simulação para ambos. Manter um ecrã de resultado com reinício a partir do zero ou saída para o lobby. Uma desconexão durante o jogo termina a partida atual e informa o parceiro.

## Direção visual

Vista de cima, pixel art e grelha inicial de **16 × 16 px**. Usar `Nearest` no cenário e nos sprites, ampliação inteira nas resoluções em que couber e HUD dimensionado para leitura independente do mapa. Testar a primeira cena com paredes, grades, personagens e texto antes de produzir todos os setores. Usar a referência de *The Escapists* já registada para a leitura do espaço e o ritmo da patrulha. O mapa, as silhuetas finais, a identidade, o HUD e o áudio do Lock’em Up serão produzidos para o jogo. [Referências de design](../references.md#references-for-the-multiplayer-2d-plan)

A regra de leitura é chão e paredes com pouco ruído, interações com contorno e estados reconhecíveis por forma e texto, e guardas com frente visível nas quatro direções. Manter verde-azulado no Navigator e laranja no Smuggler como ponto de partida. Diferenciar os papéis também pela roupa e pelo contorno. Um efeito de alerta nunca pode esconder a personagem, o caminho transitável ou um prompt obrigatório.

## Inventário e produção dos assets

As quantidades são metas iniciais para estimar trabalho. **P0** é obrigatório para a primeira partida publicável. **P1** acrescenta variedade ou acabamento depois de P0 estar integrado e aprovado.

| Prioridade | Família | Entregáveis e quantidade inicial | Dependência e teste de leitura |
| --- | --- | --- | --- |
| P0 | Kit estrutural | 1 atlas base com cerca de 48–64 tiles. Pisos de cela, corredor, pátio e exterior, paredes sólidas, cantos, junções, grades, perímetro e transições. Começar com 12–16 peças para fechar uma cela e uma secção de corredor. | Aprovar a escala com o primeiro bloco jogável. Na mesma cena, distinguir parede opaca, grade, cobertura e passagem. |
| P0 | Objetos e mobiliário | 5 famílias de objetos interativos. Porta/portão fechado e aberto, painel inativo/ativo/erro/aceite, alavanca livre/em uso, fechadura bloqueada/aberta e clipe no mundo/recolhido. Mais 4 props de cenário, como beliche, conjunto sanita/lavatório, armário baixo e caixa de manutenção. | Cada estação precisa de um ID e de estados do servidor. A área de interação e a silhueta da cobertura coincidem com o mapa. |
| P0 | Navigator e Smuggler | 2 sprites próprios em 4 direções. Por direção, 2 frames em repouso, 4 a andar, 1 agachado parado, 4 a andar agachado e 2 a interagir. Meta de até 52 frames por papel com reutilização onde a silhueta continuar clara. | Aprovar pivô nos pés e poses em tamanho de jogo antes de desenhar as restantes direções. Testar padrões e formas em tons de cinzento. |
| P0 | Guarda | 1 sprite com 4 direções, 2 frames em repouso, 4 a andar e 2 de reação por direção, até 32 frames. Os estados de suspeita e investigação têm indicador próprio. | Direção do sprite, cone de visão e estado da patrulha mudam em conjunto. |
| P0 | Sinalética e pistas | 1 placa por setor, marcadores de saída, tatuagem com elementos genéricos, 4 ícones de sinais e variantes de foco/seleção. Reutilizar os mesmos símbolos na tatuagem, no painel e no HUD. | Testar identificação dos símbolos em tamanho final e passagem entre dois jogadores com microfones desligados. |
| P0 | HUD, menus e identidade | 1 tema de interface, ecrãs de entrada/lobby, pausa e resultado, HUD do papel, ranhuras do painel, progresso das alavancas, estado do microfone e avisos de alcance, risco e captura. Ícone de janela/executável e título próprios. | Verificar foco do teclado, contornos ativos, mensagens longas, tamanhos de janela e leitura sem depender da cor. |
| P0 | Efeitos visuais | 5 famílias. Cone de visão, suspeita/investigação, confirmação ou falha de sinal, foco de interação e chegada/espera na saída. | Testar o efeito sobre todos os tipos de chão e durante a troca rápida de estados. |
| P0 | Áudio | Cerca de 10–14 efeitos curtos. Passos normais e agachados, sinal enviado/recebido/bloqueado, confirmação/erro, alavanca, abertura, suspeita, captura e vitória. Controlos distintos para voz e efeitos. | Testar gravação e reprodução com dois microfones físicos. Os efeitos deixam a fala inteligível e o HUD transmite a mesma informação essencial com o som desligado. |
| P1 | Variação e ambiente | Um conjunto pequeno de desgaste e decoração por setor. Até três ambientes discretos e uma peça musical curta se o teste de voz justificar a mistura. | Integrar depois da rota completa. A decoração mantém livres passagens, objetos e sinais. |

### Kit por setor

| Setor | Peças próprias primeiro | Reutilização |
| --- | --- | --- |
| Celas | Beliche, conjunto sanita/lavatório, grades, porta e painel do tutorial. | Paredes, junções, piso base, alavancas de teste e placas. |
| Pátio e corredores | Piso exterior, transições, cobertura baixa e placas de direção. | Guarda, paredes, portões, iluminação e indicadores de visão. |
| Manutenção | Painel de três ranhuras, placas A/B, clipe, fechadura e armário baixo. | Portas, grades, símbolos, alavancas e piso modular. |
| Segurança e exterior | Silhueta do perímetro, portão final e marca da zona de reunião. | Guarda, piso de pátio com outra combinação, sinalética e efeitos de interação. |

### Pipeline de arte, integração e licenças

1. **Aprovar uma cena de referência.** O bloco inicial contém uma parede com canto, duas grades, uma porta com ambos os estados, as duas silhuetas, um guarda de teste, um painel, um sinal no HUD e um som. Guardar uma captura à escala real e uma imagem com a legenda dos estados para orientar o restante trabalho.
2. **Produzir primeiro os estados úteis.** Fechar silhuetas e pivôs antes dos ciclos completos. Desenhar chão, paredes e grades antes de decoração. Fazer portas, alavancas e painel em todos os estados antes de criar variantes. Usar as mesmas coordenadas de frames para animações compatíveis e manter o pivô dos pés fixo entre poses.
3. **Organizar originais e exportações.** Proposta de caminhos em `game/assets/2d/` com `tiles/`, `props/`, `characters/`, `ui/`, `fx/` e `audio/`. Guardar fontes editáveis fora de `game/`, em `art/source/`, para excluir rascunhos do PCK. Usar nomes estáveis como `door_cell_closed.png` e `guard_walk_south`. Registar por família o ficheiro editável, o recurso exportado, dimensões, pivô, ordem dos frames, velocidade e estado correspondente. Para integrar, preferir PNG para sprites e atlas e WAV para efeitos curtos.
4. **Selecionar fontes antes de importar.** Os packs **Roguelike Modern City** e **Roguelike Characters** da Kenney já estão registados como candidatos CC0. Usar o primeiro para avaliar superfícies e o segundo para prototipar a escala das personagens. Produzir os objetos próprios da prisão, os sprites finais, a interface, o ícone e os sons. Para qualquer material externo efetivamente usado, incluindo fontes, sons ou derivados de protótipo, atualizar `references.md` na mesma alteração com criador, URL direta, uso, licença, modificações e atribuição exigida. Confirmar os termos antes de integrar quando forem incertos. [Créditos e candidatos](../references.md)
5. **Aceitar na cena e no pacote.** Um asset fecha com o original editável, a exportação, a integração na cena, os estados obrigatórios e o registo de origem quando aplicável. Verificar pixels nítidos, ausência de bordas entre tiles, ordenação dos pés atrás de elementos altos, pivôs sem saltos, visibilidade de prompts e corte correto de sprites em todos os estados. Efeitos e áudio seguem eventos de jogo sem repetir ao receber sucessivas cópias do mesmo estado.
6. **Migrar os recursos da demo.** Manter o commit da demo como ponto de recuperação. Na versão 2D, migrar a cena inicial, a configuração de arranque, o ícone, as importações e os presets. Ambos os presets atuais exportam `all_resources`, por isso retirar os recursos 3D do novo projeto ou configurar a seleção de recursos e conferir o conteúdo real dos dois PCKs. Os novos pacotes devem conter a planta partilhada e os avisos das licenças necessários. Preservar nos créditos o histórico do material usado na demo.

## Marcos e estimativa de trabalho

Estimativas iniciais em dias úteis de trabalho de uma pessoa, incluindo design, arte, programação e testes. Rever depois de M2 com o tempo real gasto no primeiro atlas, num ciclo completo de personagem e na integração da rede. Sessões com voluntários dependem da disponibilidade dos pares. A arte de M4 pode avançar por família à medida que o kit de M2 e os estados correspondentes de M3 forem aprovados.

| Marco | Depende de | Entrega e trabalho de assets | Critério de fecho | Esforço |
| --- | --- | --- | --- | --- |
| M0 · Base e contrato | — | Registar a revisão da demo. Levantar dependências, definir esquema do mapa/estados, inventário P0 e instruções de referência. | O servidor da demo passa a suíte existente. A equipa consegue localizar e arrancar o ponto de recuperação. | 1–2 dias |
| M1 · Planta navegável | M0 | Planta contínua em cinzento, colisão, oclusão, spawns e estados de porta provisórios. Mapear as interações e duas rotas de patrulha. | Num teste de desenvolvimento com dois avatares, a dupla percorre a planta, vê-se através das grades, regressa por acessos abertos e respeita o perímetro. | 3–5 dias |
| M2 · Primeira fatia online | M1 | Bloco inicial com sala online, troca silenciosa de um símbolo e portas para o pátio. Entregar a cena de referência com mini-atlas, silhuetas, um ciclo completo de movimento, painel, sinal e efeito sonoro. | Dois clientes completam a troca. O Smuggler nunca recebe a pista privada. Os jogadores identificam a diferença entre grade, parede e porta pelo ecrã. | 4–6 dias |
| M3 · Partida completa em cinzento | M2 | Ligar pátio, clipe, manutenção, painel, alavancas, patrulhas, captura, voz e saída comum. Integrar representações provisórias de todos os estados de interação. | Um par completa a rota inteira só com sinais. A captura preserva progresso concluído. A vitória em ambos exige a presença conjunta. | 5–8 dias |
| M4 · Kit de arte e UI completos | M2 + estados de M3 | Produzir os P0 finais de personagens, guarda, cenário, objetos, interface, efeitos, identidade e áudio. Substituir recursos provisórios setor a setor, do bloco inicial ao exterior. | Todos os P0 passam a verificação de integração, estados, leitura e licenças. A build inicia na prisão 2D. | 8–13 dias |
| M5 · Candidato a lançamento | M3 + M4 | Ajustar ritmo, posição dos avisos, mistura de som e colisões. Gerar pacotes e guia de jogo. Executar regressão, sessão com voz em duas redes e testes com pares novos. | A revisão candidata cumpre todos os critérios obrigatórios e tem os resultados registados. | 4–7 dias |

**Total estimado de trabalho P0** · 25–41 dias úteis de uma pessoa. Priorizar a primeira fatia online e o percurso silencioso completo. Cortar P1 antes de retirar indicadores de estados ou validações necessárias à fuga.

## Validação de lançamento

| Verificação | Evidência pedida |
| --- | --- |
| Planta, estado e papéis | Testes Python para colisão e oclusão, grades e portas, persistência durante reentrada, permissões e ausência de dados privados ou posição oculta no tráfego. Testar item de progressão após captura antes e depois do uso. |
| Cooperação e conclusão | Teste Godot com dois clientes, tutorial, sequência correta e errada, alavanca isolada, largada antecipada, sobreposição de um segundo, travessia individual, regresso para dentro antes da vitória e vitória única para ambos. Testar reinício a partir do resultado. |
| Captura, patrulha e voz | Verificar reposição sincronizada, progresso preservado, investigação por voz, queda de volume, silêncio fora de alcance e paragem da voz em pausa, captura e desconexão. Repetir com microfones físicos em duas redes e validar a leitura do cone e da cobertura no jogo. |
| Salas e transportes | Verificar convite, sala cheia/expirada, desconexão, erro de versão, pausa e jogabilidade em duas redes com endereço público. Medir atraso e volume dos estados na partida completa usando a revisão candidata. |
| Leitura da arte | Jogar em janela e ecrã inteiro nas resoluções de referência 1280 × 720 e 1920 × 1080. Verificar HUD, foco, ordenação em movimento, legibilidade sem cor, consistência entre formas e colisões e jogabilidade com áudio desligado. |
| Primeiros jogadores | Testar com pelo menos três pares novos, incluindo um sem microfone. Registar tempo até ao primeiro sinal bem-sucedido, conclusão, capturas, sinais bloqueados, esperas, pedidos de ajuda e setor onde cada dificuldade surgiu. Meta inicial de pelo menos dois pares completarem sem ajuda e de o par sem voz concluir a fuga. |
| Distribuição | Importar de uma cópia limpa e exportar Windows/Linux x86_64. Abrir os pacotes extraídos e verificar ligação ao servidor, recursos da prisão 2D, versão do mapa, ausência de recursos da demo e presença dos créditos e avisos. Registar revisão, versão do protocolo/mapa, plataforma, resultado e problemas em aberto. |

## Riscos a resolver cedo

| Risco | Ação |
| --- | --- |
| O atlas e os sprites crescem antes de a escala estar decidida. | Aprovar a cena de referência em M2 e produzir cenários e sprites finais só com a câmara e a grelha confirmadas. |
| O chão parece aberto, mas a simulação bloqueia a passagem ou a visão. | Validar a planta comum, mostrar colisão e oclusão numa vista de desenvolvimento e confirmar estados no pacote extraído. |
| Um papel fica parado enquanto o outro resolve o percurso. | Testar os dois pontos de vista na fatia online e no greybox. Ajustar caminhos, distância entre estações, pontos de contacto e confirmação de sinais antes de fechar a arte. |
| A partida perde progressão numa captura ou o cliente recebe informação fora do seu papel. | Testar cada ponto de recuperação e inspecionar as mensagens dos dois clientes antes de aumentar o mapa. |
| O pacote leva arte legada ou deixa de incluir os dados do mapa e os avisos. | Exportar uma build de ensaio na fatia online e repetir a inspeção dos pacotes na candidata. |

## Estado da implementação

| Marco | Entregue e trabalho pendente |
| --- | --- |
| M0 · Base e contrato | O bloco usa salas WebSocket, um identificador de protocolo e a mesma planta versionada no Godot e no Python. Falta estender o contrato aos restantes setores, recursos e eventos da prisão. |
| M1 · Planta navegável | O [mapa inicial](../game/maps/cell_block.json) liga seis celas, duas galerias, quatro reclusos NPC, o corredor comum e o pátio. Faltam o refeitório, a manutenção, a segurança, o perímetro e as rotas das patrulhas. |
| M2 · Primeira fatia online | Cada cliente tem câmara e HUD próprios. O [servidor](../server/cell_block.py) valida acessos, painel, sinais e oclusão pela cobertura do pátio. O [atlas provisório](../game/assets/2d/tiles/cell_block.png) cobre o cenário e os reclusos. Faltam as animações de referência e o primeiro efeito sonoro. |
| M3 · Partida completa | Falta implementar uma rota completa com deteção, captura com checkpoints, voz em 2D e fuga conjunta pelo perímetro. A rota de serviço usa o clipe, o Service Gate e as alavancas. A rota da colher tem um plano de execução na branch `feature/escapar-buraco`. |
| M4 · Arte final | Faltam o tileset completo, sprites animados, guarda, mobiliário, sinalética, interface final, efeitos visuais e áudio. |
| M5 · Candidato a lançamento | Faltam validar duas redes e microfones físicos, testar com pares novos, afinar o ritmo e verificar os pacotes finais. |

O encontro no corredor encerra o tutorial e abre o portão do pátio. A vitória permanece reservada para a chegada dos dois jogadores à zona exterior.
