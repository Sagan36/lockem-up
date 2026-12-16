# Plano de desenvolvimento · Lock’em Up

A dupla encontra uma colher sobre uma mesa do refeitório. Quando dois reclusos discutem e começam uma briga, o guarda vira-se para intervir. Um jogador fica de vigia e sinaliza a abertura. O outro recolhe a colher, guarda-a no inventário e esconde-a debaixo do colchão na cela. Mais tarde, enquanto o parceiro desvia a atenção da patrulha, usa a colher para avançar na escavação. Noutra partida, os dois podem preferir levar madeira a um antigo barco dos guardas, repará-lo e partir juntos.

**Lock’em Up** é um jogo indie 2D de furtividade e fuga cooperativa online para exatamente dois jogadores. A prisão ocupa uma ilha e funciona como um mapa contínuo. A dupla aprende a rotina, descobre oportunidades e prepara uma saída. As circunstâncias de cada partida mudam o custo e o risco de cada rota. **A fuga só conta quando os dois jogadores escapam juntos pela mesma rota.**

A ordem de produção é **prisão comum na `dev` → túnel jogável → barco jogável → integração e lançamento**. Cada fase tem uma entrega que se consegue jogar e verificar. As mecânicas e estimativas abaixo são propostas de produção, com valores a validar em jogo.

**A avaliação do projeto dá mais peso às mecânicas jogáveis.** A prioridade é criar interações que deem aos dois jogadores decisões significativas e tenham consequências no estado da prisão. A história situa a dupla e dá contexto aos espaços e objetos. O esforço de produção vai primeiro para prototipar, testar e afinar as interações, antes de investir em narrativa, sequências cinematográficas ou arte final. [Plano de mecânicas](#5-mecânicas-e-minijogos)

## 1. Estado do projeto

| Área | Estado observado | Uso no plano |
| --- | --- | --- |
| Protótipo 2D em `feature/multiplayer-2d` | Revisão `1993700`. O ponto de entrada do Godot 4.8 abre o lobby do Cell Block. Dois clientes entram por código, saem de celas separadas, trocam um símbolo, abrem os portões e reúnem-se para chegar ao pátio. Grades e cobertura já afetam a linha de visão. | Aproveitar o fluxo de sala, a primeira cooperação e a planta partilhada. O pátio é o fim do tutorial e o início da exploração. [Instruções de jogo](../README.md) · [Planta atual](../game/maps/cell_block.json) |
| Simulação 2D | `CellBlockSession` controla movimento, colisão, portas, sinalização, pista privada e vistas por papel. Há quatro reclusos com movimento ambiente junto às celas. | Estender a simulação em etapas. Guardas com deteção, rotina, inventário, captura, rotas completas e voz de proximidade em 2D estão por fazer. [Simulação](../server/cell_block.py) · [Servidor de salas](../server/server.py) |
| Demo 2.5D | O tracker documenta a fuga legada pelo Service Gate, as alavancas, a deteção, a recuperação partilhada e a voz. Os testes com tom sintetizado têm evidência registada. Os testes com microfones físicos e pares novos continuam em aberto no tracker. | Usar o comportamento e os testes como referência. O histórico da demo tem critérios próprios. [Demo Tracker](DEMO_TRACKER.md) |
| Plano do túnel | A branch local `feature/escapar-buraco` tem o plano de execução no commit `d0a257f`. O commit contém documentação. | Aproveitar o desenho de vigilância, recolha, progresso e saída conjunta. Nesta revisão, a escavação começa na cela e o colchão é o ponto seguro para a colher. |

O tracker cita o GDD `GameDesignDocument_DDJ.pdf`. O PDF não foi encontrado nos ficheiros versionados desta cópia. A consulta ao remoto confirmou que a `dev` ainda não existia antes da publicação deste plano. A revisão `1993700` do protótipo 2D é o ponto de partida da branch. A transcrição foi interpretada como um pedido de **acessos da prisão** e **sala da direção**.

## 2. Experiência dos dois jogadores

1. **Encontrar o parceiro.** O Navigator lê a pista privada na tatuagem. O Smuggler recebe o símbolo através das grades e usa o painel. O encontro no corredor comum abre o pátio e estabelece um ponto de recuperação da dupla.
2. **Ler a prisão.** A dupla vê para onde os guardas olham, encontra pontos de contacto e explora os setores permitidos. Placas, mobiliário e pistas indicam o que pode ser usado. Cada zona relevante oferece uma forma de observar antes de agir.
3. **Escolher o que tentar agora.** Um incidente desvia um guarda, uma ronda atrasa a travessia ou uma mudança de turno abre uma passagem. Os jogadores podem seguir a oportunidade, esperar uma abertura normal ou mudar de plano. O mundo continua a evoluir enquanto escolhem.
4. **Preparar a saída.** Cada rota dá trabalho aos dois. Quem vigia tem uma decisão a tomar e um sinal a dar. Quem executa pode interromper a ação, recuar e voltar quando houver espaço. Os papéis mantêm as permissões especiais do tutorial. Vigiar e distrair são ações disponíveis para ambos.
5. **Sair em conjunto.** A primeira chegada dá feedback de espera. A dupla pode voltar à prisão ou trocar de rota enquanto a fuga não for confirmada. O servidor fecha a partida uma vez, para os dois clientes.

A comunicação principal usa os símbolos do tutorial e um sinal de ação imediata, `NOW`. Cada interação obrigatória deve ter um ponto de observação ou de encontro onde os sinais funcionem sem microfone. O HUD mostra o que o jogador consegue fazer, o último sinal recebido e a razão de um bloqueio. Uma tarefa que force um jogador a esperar sem poder observar, sinalizar ou preparar o passo seguinte deve ser encurtada ou redesenhada.

## 3. Pesquisa de design

| Referência | Observação | Decisão para Lock’em Up |
| --- | --- | --- |
| *A Way Out* | A Hazelight apresenta uma aventura de fuga concebida para duas pessoas, com situações que exigem coordenação. | Construir ações em pares com informação assimétrica e um objetivo comum. Usar duas câmaras independentes, de acordo com o protótipo online. [Hazelight](https://hazelight.se/games/a-way-out) |
| *The Escapists 2* | A descrição oficial destaca rotina prisional, objetos do quotidiano e várias formas de escapar. | Usar uma rotina curta e repetível, objetos com propósito claro e rotas que partilham espaços. O túnel e o barco terão desafios, arte e configuração próprios para esta ilha. [Team17 na Steam](https://store.steampowered.com/app/641990/The_Escapists_2/) |
| *Prison Architect* | A Paradox descreve a circulação da população prisional, os incidentes e o modo de fuga. | Desenhar setores com uma função visível. Representar o efeito local de um incidente na circulação e no trabalho dos guardas com poucos NPCs. [Paradox Interactive](https://www.paradoxinteractive.com/games/prison-architect/about) |

As páginas foram consultadas para pesquisa e resumidas na tabela. O mapa e o material visual e sonoro do jogo serão produzidos para Lock’em Up. [Registo das fontes e dos termos de uso](../references.md#references-for-the-multiplayer-2d-plan)

## 4. Fundação da prisão para todas as rotas

### Planta e setores

Construir uma prisão com um piso principal, vista de cima, pátio central e uma faixa costeira compacta. Começar com formas simples e medir a distância entre pontos de cooperação antes de terminar a arte. Um corredor de desenvolvimento pode ligar as zonas ainda incompletas enquanto a equipa afina a circulação e os spawns.

| Setor | Primeira entrega na base comum | Uso nas rotas |
| --- | --- | --- |
| Celas e galerias | Seis celas existentes, portas, grades, colchões, corredores, painel do tutorial e área de regresso da dupla. | A cela de origem tem o esconderijo e o ponto de escavação marcado na rota do túnel. Voltar à cela também serve para evitar uma ronda. |
| Corredores e pátio | Ligações aos setores, cruzamentos sinalizados, cobertura e pontos onde a dupla pode recuperar contacto visual. Portões distinguem estado aberto, fechado e restrito. | O pátio permite comparar direções, retomar o plano e voltar a setores já abertos. |
| Refeitório | Mesas, balcão, percurso de ronda, dois pontos de observação e espaço para a rotina dos reclusos. | A colher fica numa mesa. O guarda pode virar-se ao reagir a um incidente. |
| Biblioteca | Estantes, mesa de leitura e um ponto para encontrar uma pista simples sobre a ilha ou os antigos acessos. | Serve de referência para orientação, contacto e circulação. A pista pode apontar para a área de manutenção sem bloquear quem chega lá por exploração. |
| Sala da direção e posto de segurança | Duas zonas pequenas. A direção dá contexto à ilha através de uma planta ou aviso. O posto liga o perímetro e serve de ponto da ronda. | A direção pode indicar a existência do cais. O posto permite testar acessos restritos e, numa fase posterior, a rota de serviço. |
| Manutenção e depósito | Ligação de serviço, armário, área de carga e cobertura. | A madeira para o barco fica no depósito. As estações de painel e alavanca podem servir a rota de serviço. |
| Perímetro, costa e cais | Limite navegável da ilha, caminhos exteriores distintos e um cais com espaço para o barco abandonado. | O túnel desemboca numa zona costeira de reunião e o barco tem um ponto próprio de embarque. A saída de serviço fica reservada no perímetro. |

A primeira versão de cada setor cabe numa sala ou num troço curto. A planta identifica pisos transitáveis, cobertura, barreiras, portas, acesso permitido por rotina, pontos de patrulha e pontos de contacto. Grades bloqueiam a passagem e deixam passar sinais com linha de visão. Paredes opacas e portas fechadas cortam a visão. Os dados da planta também indicam como portas, paredes e grades atenuam os ruídos usados pelos guardas. A voz de proximidade pode usar esses mesmos dados quando for portada para 2D.

### Rotina, NPCs e eventos

- **Rotina da partida.** Usar um ciclo curto com três momentos legíveis, como abertura dos setores comuns, refeição e regresso às celas. O jogo anuncia transições relevantes no HUD e no ambiente. As janelas reaparecem, e qualquer transição que feche um acesso deve deixar os jogadores alcançar um espaço seguro.
- **Reclusos.** Conservar os quatro NPCs atuais como ponto de partida. Dar a dois comportamentos simples no refeitório, como andar até à mesa, sentar-se, discutir e dispersar. Reutilizar os mesmos estados de movimento e os mesmos marcadores de destino na biblioteca e no pátio.
- **Guardas.** Começar com dois perfis e instâncias. Um guarda de corredor visita celas e refeitório com paragens demoradas. Outro ronda pátio, segurança e caminho de serviço com paragens mais curtas. Ambos patrulham, passam a suspeitar quando detetam um estímulo, investigam ou intervêm e regressam ao percurso. Uma deteção sustentada pode causar captura. Os percursos fixos e a direção visível permitem à dupla prever a próxima abertura.
- **Eventos.** Começar com a briga entre dois NPCs no refeitório e um desvio de ronda junto à manutenção. Cada evento tem zona, condições para começar, tempo ativo e regra de fim. A briga chama o guarda próximo e muda temporariamente o seu foco. O desvio de manutenção pode liberar o acesso a um setor ou tornar o caminho direto mais arriscado. O servidor escolhe a variante a partir de uma semente da partida. Garantir uma alternativa via ronda regular em cada cenário.
- **Distração do parceiro.** Implementar uma interação contextual em estações de distração, com aviso, duração e intervalo de reutilização. Um guarda só reage se estiver em alcance e se puder investigar. Se dois estímulos coincidirem, o servidor decide e apresenta o motivo pelo estado do guarda. Começar com poucas estações em locais onde vigia e executor possam coordenar-se.

Na escalada de suspeita, o guarda primeiro orienta-se e dá um aviso legível. A cobertura, a direção e a distância afetam a deteção. Ao desviar o guarda da cela, o vigia prolonga o tempo disponível para escavar. O ganho vem de menos interrupções durante a janela.

### Objetos, interações e recuperação

O inventário inicial tem poucos espaços por jogador e suporta recolher, transportar, usar, largar ou guardar em pontos configurados. Itens-chave passam entre estados explícitos, como **no cenário**, **transportado**, **guardado** e **usado**. O colchão é um objeto interativo com capacidade para a colher. Transportar madeira reduz a velocidade do jogador e permite pousar a carga em pontos de apoio. Os limites de espaço e as durações são valores de teste.

Toda a recolha, entrega, abertura ou ação mantida é validada pelo servidor. A ação pode depender de papel, distância, visão, estado da estação e objeto necessário. Sair do alcance, sofrer captura ou perder a ligação cancela a ação em curso. Duas tentativas sobre o mesmo objeto resultam numa única transferência, mesmo quando os pedidos chegam juntos. Os clientes mostram a confirmação e o progresso que recebem do servidor.

Uma captura recupera os dois jogadores no último ponto seguro comum, limpa as ações em curso e repõe o alerta dos guardas. A recuperação conserva os marcos concluídos, como o tutorial, a colher escondida, uma entrega confirmada de madeira e uma saída aberta. Objetos em trânsito voltam ao último estado seguro ou ao ponto de origem. O progresso parcial de uma ação é recuperado conforme a rota. A reposição deve deixar uma única instância de cada objeto e um caminho viável para a dupla continuar.

## 5. Mecânicas e minijogos

Cada mecânica deve ter uma escolha que o jogador entenda, uma consequência observável e um modo de recuperar se a tentativa for interrompida. Observar o guarda serve de apoio, mas a dupla também pode cooperar passando uma pista, assistindo numa estação, trocando um objeto ou coordenando o tempo de uma ação. Durante um minijogo, a prisão continua a funcionar. A pessoa na estação pode fechar a interface para recuar, e o parceiro mantém controlo da sua personagem.

### Primeiras mecânicas para a avaliação

| Mecânica | O que os jogadores fazem | Consequência e teste |
| --- | --- | --- |
| **Inventário com decisões de transporte** | Cada jogador tem poucos espaços. Pode guardar a colher no colchão, deixar um objeto num ponto seguro ou passá-lo diretamente ao parceiro. A madeira ocupa a posição de carga e reduz a velocidade de quem a leva. | Escolher quem leva cada objeto altera a divisão de tarefas e a exposição na ronda. Testar a passagem com inventário cheio, uma entrega concorrente e a recuperação após captura. |
| **Fechadura de pinos com chave de jogo** | Interagir com uma porta selecionada quando se tem a chave compatível abre um puzzle. O jogador lê as marcas da chave e alinha três pinos ilustrados às alturas correspondentes. A posição é confirmada por forma e som. O parceiro vê a situação no corredor e pode indicar quando avançar ou sair. | A porta abre após a sequência correta. Sair ou ser interrompido cancela a tentativa e preserva a chave. Introduzir numa porta de atalho entre biblioteca e manutenção, com um percurso alternativo pelo pátio. A combinação pertence exclusivamente à fechadura fictícia do jogo. |
| **Tabuleiro do refeitório** | Ao pedir comida no balcão, abre-se um minijogo curto. O NPC da distribuição apresenta opções e o jogador escolhe duas porções para montar o tabuleiro. Pode terminar o atendimento rapidamente ou escolher o tabuleiro que o leva à mesa próxima da colher. O parceiro circula pelo outro lado para observar o guarda. | O atendimento muda o lugar disponível à mesa e cria uma oportunidade discreta para se aproximar da colher. A briga e a abertura da ronda continuam a ser alternativas. Testar abandonar o balcão e tentar novamente, sem criar comida ou objetos duplicados. |
| **Mascarar uma ação com o som do ambiente** | Ruídos previsíveis, como um carrinho de tabuleiros no corredor ou equipamento a trabalhar junto à manutenção, criam janelas curtas. Um jogador lê o ritmo e sinaliza. O outro escava, transporta ou trabalha na estação enquanto o ruído ambiente cobre parte do som da ação. | O servidor reduz o alcance audível da ação durante a janela. A visão dos guardas continua ativa. Um indicador visual mostra o início e o fim da janela, com a mesma informação disponível a quem joga sem áudio. Testar a mesma ação antes, durante e depois do ruído. |

O sistema de som distingue **ruído da ação**, **ruído ambiente** e **voz**. Os dois primeiros passam a fazer parte da fundação 2D e funcionam sem microfone. Reutilizar da demo o desenho de alcance e reação à voz quando houver uma versão 2D para testar. O som espacial ajuda a ler a direção, e o HUD mostra pistas equivalentes dentro do que o personagem conseguiria perceber. Sons repetitivos, como passos, podem avisar o jogador sem disparar investigações a cada passo.

### Mecânicas para prototipar nas rotas

| Mecânica | Interação cooperativa | Prioridade |
| --- | --- | --- |
| **Batidas de resposta** | Na ala das celas, o jogo permite tocar num ponto metálico para enviar um de dois padrões curtos ao parceiro através de uma parede, com alcance limitado. A dupla combina um aviso e uma resposta. Um guarda próximo também pode ouvir. | Protótipo após M3. Usar dois sinais, testar a leitura sem áudio e comparar com os sinais visuais antes de incluir. |
| **Mapa completado em dupla** | Na biblioteca, um jogador encontra uma planta com locais marcados. Na sala da direção, o outro vê uma legenda incompleta. Cruzar os símbolos permite apontar um acesso mais curto ou o local do cais. | Protótipo após M3. Funciona como pista opcional, com descoberta por exploração. |
| **Entrega através de uma grade** | Um jogador pousa um objeto pequeno numa abertura de transferência. O parceiro recolhe do outro lado quando a passagem está livre. Enquanto aguarda, o objeto fica visível na estação. | Protótipo com o mesmo inventário de M3. Testar o cancelamento e a recuperação de um item esquecido. |
| **Distração com dois focos** | Em duas estações com zonas de influência distintas, a dupla escolhe qual chamar primeiro, observa quem reage e decide se vale a pena acionar a segunda. Cada guarda respeita a distância e o seu estado atual. | Protótipo após M4. Integrar se criar escolhas em vez de uma sequência obrigatória de comandos. |
| **Escavação em janelas de ruído** | A cada etapa, o executor escolhe uma ação curta e discreta ou um avanço maior que faz mais ruído. O vigia sinaliza a abertura e pode estendê-la com uma distração. Parar conserva as etapas já concluídas. | M4. Usar o ruído de M2 e a interrupção de M3, com dois tipos de ação e um único marcador de escavação. |
| **Reparação com teste de resposta** | Um jogador instala a peça de madeira em uma de duas posições ilustradas pelo jogo. No cais, o parceiro aciona o suporte e vê o resultado do teste num indicador. A dupla usa esse feedback para ajustar a posição e concluir a reparação. | M5. Limitar a uma peça e a um teste para validar o papel dos dois antes de criar variantes. |

Para a primeira apresentação jogável, demonstrar inventário, fechadura, tabuleiro e som numa volta curta pela prisão. A sequência deve mostrar uma consequência de cada escolha, como abrir um atalho, obter uma posição perto da colher, alterar quem transporta um objeto ou encobrir uma ação ruidosa. Testar cada interação primeiro com dois clientes e repetir com um par novo. Registar o que cada pessoa fez, se percebeu o resultado e se conseguiria tentar outra abordagem. As mecânicas em protótipo entram na versão candidata quando melhorarem a cooperação ou a escolha de rota com o custo de produção disponível.

## 6. Rotas de fuga

### 6.1 Colher e túnel · primeira fuga completa

A rota começa no refeitório e termina numa zona costeira exterior ao recinto. A escavação é uma interação abstrata com etapas visíveis no jogo. A passagem permite sair diretamente da cela para o troço exterior.

| Passo | Cooperação | Resultado verificável |
| --- | --- | --- |
| Encontrar a colher | O Navigator liga a pista da tatuagem ao símbolo do refeitório. Juntos identificam a mesa, a cobertura e o lugar de onde ainda conseguem trocar sinais. | A colher pode ser descoberta por exploração após abrir o pátio. |
| Aproveitar a abertura | O tabuleiro pode dar ao Smuggler uma posição mais próxima da colher. Uma briga entre dois reclusos pode chamar o guarda. O Navigator sinaliza quando é seguro agir. A dupla também pode usar a abertura regular da ronda. | A recolha falha sob observação direta e pode ser repetida depois. Uma tentativa interrompida deixa a colher no cenário. |
| Levar para a cela | O Smuggler transporta a colher no inventário. O Navigator avisa se o guarda retomar a ronda. A dupla volta à ala e guarda a colher debaixo do colchão. | Esconder a colher confirma o marco seguro. Uma captura antes desse marco repõe a colher na mesa. Uma captura depois conserva o último estado seguro da colher. |
| Escavar em etapas | Um jogador escolhe o ritmo da escavação no ponto marcado na cela. O outro observa a galeria, envia `NOW` durante uma abertura da ronda ou uma janela de ruído e pode acionar uma distração. | Parar voluntariamente conserva as etapas já concluídas. Uma captura perde apenas a etapa em curso. Ao concluir a passagem, o servidor regista a colher como usada e mantém o túnel aberto. |
| Reunir na costa | Os dois atravessam o túnel e chegam à zona de reunião. O primeiro a chegar pode voltar para buscar o parceiro. | Apenas a presença dos dois, após atravessarem a saída do túnel, confirma a vitória. A cena de resultado representa a partida da ilha. |

O teste-chave repete o percurso com e sem a briga, com microfones desligados e com uma captura em cada lado do marco do colchão. A dupla precisa de conseguir distinguir o momento de recolher, o momento de esconder e o ponto onde pode voltar a escavar.

### 6.2 Barco abandonado · segunda fuga completa

O barco está avariado num cais que os guardas costumavam usar. A vista inicial mostra o seu estado e identifica a madeira como requisito. O plano começa com uma única entrega e uma estação de reparação, para validar a cooperação antes de acrescentar materiais.

| Passo | Cooperação | Resultado verificável |
| --- | --- | --- |
| Inspecionar o barco | A dupla encontra a costa a partir da manutenção ou pela pista da biblioteca ou da direção. Inspecionar o barco indica onde procurar madeira. | O objetivo aparece sem exigir a rota do túnel ou a recolha da colher. |
| Transportar madeira | Um jogador transporta a carga e o outro vigia o trajeto, coordena a passagem e pode usar uma distração. Uma mudança na ronda pode tornar o percurso mais favorável. | Pousar e retomar a carga funciona. A captura em trânsito repõe a madeira num ponto seguro. A entrega no cais é confirmada uma vez. |
| Reparar | Um jogador ajusta a posição da peça e o parceiro aciona o apoio no cais para testar a montagem. Os dois coordenam a correção pelo resultado visível no indicador. Se alguém deixar a estação, a tentativa pode ser retomada com a madeira já entregue. | Quando a peça passa no teste, o servidor confirma o estado reparado. A animação e o HUD mudam nos dois clientes. |
| Embarcar e partir | Os dois entram no barco reparado. A primeira pessoa recebe indicação de espera e pode desembarcar antes da partida. | A partida só pode ser confirmada com ambos a bordo. O resultado é emitido uma vez para a dupla. |

A travessia da água fecha com uma animação curta ou transição para o resultado. O custo de produção centra-se no cais, no transporte da madeira e na ação em conjunto.

### 6.3 Rota de serviço · extensão após as duas primeiras

O plano anterior e a demo oferecem material para uma terceira saída. A equipa pode ligar manutenção, segurança e perímetro com um clipe para uma fechadura, três símbolos do Navigator e duas alavancas em simultâneo. O Smuggler opera o painel, e ambas as pessoas atravessam o portão após a abertura. O minijogo do clipe fica para uma decisão própria após teste do percurso simples. Esta rota tem prioridade posterior à validação do túnel e do barco.

### Escolha e vitória

Cada rota guarda os seus marcos dentro da mesma sessão. Abrir o túnel não altera o estado da reparação, e entregar madeira não retira a colher do esconderijo. A dupla pode preparar mais de uma rota e decidir até à fuga. O HUD destaca oportunidades visíveis e o objetivo acompanhado pelo jogador, com estado suficiente para a equipa perceber o que já preparou.

O servidor reavalia a condição de fuga a cada mudança relevante. Ambos têm de estar no destino válido da mesma rota, com a saída aberta e a travessia ou ação final confirmada. Chegar a saídas diferentes mantém a partida ativa. Recuar antes da confirmação remove a presença desse jogador do destino. Na vitória, a simulação congela e os dois veem a rota usada, tempo de partida e capturas, com opção de iniciar uma nova sessão ou voltar ao lobby.

## 7. Arquitetura e integração na `dev`

### Contratos partilhados

| Camada | Trabalho |
| --- | --- |
| Planta partilhada | Expandir o JSON usado pelo servidor Python e pelo Godot. Manter IDs estáveis para setores, portas, objetos, estações, checkpoints e nós de patrulha. Validar dimensões, referências, spawns em chão livre, zonas alcançáveis e ligações de entrada e saída. Versionar a revisão dos dados no início da sala. |
| Simulação da prisão | Estender a simulação 2D e aproveitar o código atual onde se mantiver correto. Python decide o movimento, a avaliação de visão e ruído, as admissões de interação, a evolução dos NPCs, a recuperação e os resultados. As rotas definem estações e condições próprias sobre essas regras comuns. |
| Estado da sessão | Guardar, em memória por sala, posições, estados por objeto e porta, semente, rotina, guardas e progresso por rota. Tratar os marcos seguros como alterações coerentes que envolvem inventário, acesso e recuperação. Ao reiniciar, criar um estado limpo e invalidar ações antigas. |
| Minijogos em estações | Abrir a interface quando a interação com a estação for aceite. O servidor guarda a tentativa, recebe escolhas e valida o resultado de acordo com a chave, o tabuleiro ou a etapa de reparação. O jogador recebe o estado da sua interface e o parceiro recebe os efeitos do mundo que pode observar. Fechar, sair de alcance, sofrer captura ou perder a ligação encerra a tentativa. |
| Apresentação | Manter Godot 4.8 Compatibility, `Camera2D` por cliente e HUD em `CanvasLayer`. Aplicar estados por ID. Usar `TileMapLayer` para cenário e elementos próprios para objetos animados. Na recuperação, aplicar a nova posição e o novo estado sem interpolar através das paredes. [Referência técnica registada](../references.md#references-for-the-multiplayer-2d-plan) |
| Vistas e rede | Preservar as salas WebSocket de dois lugares e os códigos de convite. Cada cliente recebe apenas a sua pista, os estados partilhados necessários e as entidades visíveis. Mostrar a posição do parceiro quando houver contacto. Versionar mensagens, rejeitar versões incompatíveis com uma explicação e medir o custo das atualizações antes de aumentar a população. |
| Pausa, queda e voz | A pausa em jogo é partilhada. Ao desconectar, informar o parceiro e regressar ao lobby para criar nova sala. Depois das rotas funcionarem com sinais, portar push-to-talk da demo, ligar alcance e oclusão à planta e validar a reação dos guardas a voz. Testar com microfones reais e manter o jogo completo acessível por sinais. |

### Sequência de integração

1. **Fixar a referência.** Registar a revisão reproduzível da demo e do protótipo. Testar criação de sala, tutorial e volta pelo pátio com dois clientes. Classificar as falhas como problemas observados, com passos para reproduzir e efeito no resto do projeto.
2. **Trabalhar a partir da `dev`.** Usar a branch partilhada como base das mudanças à prisão. Antes de integrar trabalho das branches anteriores, rever o histórico, as diferenças e a compatibilidade com os testes do protótipo 2D. Preservar essas branches como referência.
3. **Integrar a prisão em alterações pequenas.** Começar por mapa e acessos, seguir com rotina e guardas, depois interações, inventário e recuperação. Cada alteração mantém lobby, tutorial e pátio jogáveis. No fim, uma sessão de exploração valida os sistemas comuns mesmo com as saídas ainda fechadas.
4. **Desenvolver as rotas a partir da `dev`.** Reconciliar a branch local `feature/escapar-buraco` com este plano e partir da fundação aprovada para a implementação. Ligar a primeira fuga, validar o ciclo completo e integrar. Depois, desenvolver o barco na mesma base. Alterações reutilizáveis ao mapa, à IA ou ao inventário regressam à `dev`.
5. **Validar as duas rotas na mesma build.** Jogar a escolhida, mudar a meio da preparação, recuperar de captura e concluir a outra. A publicação sai de uma revisão identificada da `dev`, com versões do mapa e protocolo e registo dos testes.

## 8. Arte, interface e áudio

Manter a vista superior 2D e o protótipo de grelha de 16 × 16 píxeis como ponto de partida. Aprovar uma cena de referência com chão, grade, parede, porta, cobertura, guarda e os dois jogadores à escala de jogo. Cada direção do guarda precisa de uma silhueta reconhecível. Diferenciar Navigator e Smuggler por roupa e contorno, além das cores.

| Entrega | Conteúdo mínimo |
| --- | --- |
| Kit modular | Pisos, paredes, cantos, grades, portas, janelas, placas e cobertura. Reutilizar o kit e dar identidade a cada sala com mobiliário funcional, como mesas, estantes, secretária, beliche e caixas. |
| Personagens | Duas silhuetas jogáveis, um sprite base de NPC com variações e um guarda com poses de repouso, movimento, suspeita e intervenção em quatro direções. |
| Objetos das rotas | Colher recolhível, ícone de inventário, colchão, etapas do túnel, madeira, ponto de entrega e barco danificado/reparado. Os estados visuais correspondem aos estados da simulação. |
| HUD e feedback | Papel, pista privada, sinais, inventário, progresso partilhável, motivo de bloqueio, suspeita, captura e espera na saída. Informação essencial chega por texto ou símbolo e funciona com o áudio desligado. |
| Interfaces de estação | Painel de pinos, seleção de porções e teste da peça do barco. Usar os mesmos comandos de confirmar e sair. Preservar os avisos de perigo durante a interação. |
| Som | Passos, sinal, porta, aviso de guarda, recolha, entrega, escavação, reparação, captura e vitória. Reutilizar famílias de efeitos e manter controlos distintos para efeitos e voz quando esta entrar. |

Usar arte provisória até validar a dimensão dos setores, os percursos e os estados. Guardar os recursos de jogo em `game/assets/2d/` e manter os originais editáveis fora do PCK. Atualizar `references.md` ao usar material externo, com origem direta, autor, licença, uso e alterações. Rever os presets Windows/Linux, que atualmente exportam todos os recursos, e confirmar o conteúdo real dos pacotes 2D, a planta e os avisos de licença.

## 9. Marcos e esforço

Estimativas iniciais em dias úteis de trabalho de uma pessoa, incluindo programação, design, arte e verificação. A disponibilidade de pares para testes afeta o calendário. Reestimar após a primeira sessão de fundação na `dev` e após o primeiro percurso do túnel.

| Marco | Depende de | Entrega e condição de fecho | Esforço |
| --- | --- | --- | --- |
| M0 · Referência 2D | — | Revisão identificada, sala de dois clientes reproduzível e problemas de integração registados. Definir o ponto de partida da `dev`. | 1–2 dias |
| M1 · Planta ligada | M0 | Todos os setores da fundação navegáveis em cenário provisório. Os dois clientes saem do bloco, visitam os setores comuns e regressam pelos acessos abertos. | 3–5 dias |
| M2 · Rotina, guardas, eventos e ruído | M1 | Dois perfis de ronda, NPCs de refeitório, briga e desvio de manutenção. A mesma semente reproduz o cenário. A dupla distingue uma ação ruidosa de uma ação mascarada pelo ambiente. | 6–10 dias |
| M3 · Inventário, estações e recuperação | M2 | Uma sessão de exploração na `dev` demonstra inventário, fechadura, tabuleiro e reação ao som. A dupla consegue interromper o minijogo, recuperar de uma captura e continuar. | 7–11 dias |
| M4 · Fuga pelo túnel | M3 | A dupla recolhe, esconde, varia o ritmo de escavação e reúne-se na costa com e sem a briga. A captura recupera a dupla e preserva os marcos previstos. | 6–9 dias |
| M5 · Fuga pelo barco | M4 | A dupla transporta a madeira e testa a reparação em conjunto. O barco e o túnel funcionam na mesma build, com troca de rota e confirmação conjunta da vitória. | 6–10 dias |
| M6 · Apresentação das duas rotas | M2 para a cena de referência, M5 para fechar | Kit visual, animações essenciais, HUD, efeitos e som das duas rotas integrados e legíveis nas resoluções de referência. | 8–13 dias |
| M7 · Candidato a lançamento | M5 e M6 | Bateria de regressão, avaliação das mecânicas com pares novos, duas redes reais, pacotes Windows/Linux x86_64 e guia de instalação, servidor e jogo. | 5–8 dias |

**Fundação até M3** · 17–28 dias úteis de trabalho. **Primeira versão com duas rotas até M7** · 42–68 dias úteis de trabalho. As estimativas incluem as quatro primeiras mecânicas, a escavação por ritmo e o teste de reparação. Reservar os restantes protótipos para depois de avaliar essa base. A voz de proximidade em 2D tem estimativa adicional de 3–5 dias e a rota de serviço de 4–7 dias. Tratar ambas como extensões até a dupla concluir as duas primeiras rotas apenas com sinais. Novos pisos, combate jogável, crafting geral, simulação prisional extensa, matchmaking público, progresso persistente e reconexão ficam para uma decisão após os playtests.

## 10. Verificação e critérios de aceitação

| Verificação | Evidência pedida |
| --- | --- |
| Regressão atual | Executar os testes Python em `server/tests/` e o percurso de dois clientes `game/tests/cell_block_playthrough.gd` seguindo o README. Preservar o comportamento do tutorial, da pista privada, da oclusão e da reentrada no pátio. |
| Planta e rotinas | Validar IDs, acessos, colisão, caminhos das patrulhas e reentrada após mudança de fase. Confirmar que duas salas mantêm estados e sementes independentes. |
| Eventos e deteção | Reproduzir a briga e a reação do guarda, a janela normal sem evento e o fim de uma distração durante uma interação. Comparar aviso, orientação do sprite e regra do servidor. |
| Inventário e captura | Exercitar pedidos simultâneos, saída de alcance, esconderijo ocupado, carga pousada, captura antes/depois de marcos e reinício. Confirmar contagem única de objetos e continuidade das duas rotas. |
| Minijogos e som | Testar chave incompatível, alinhamento incorreto, saída e tentativa seguinte na porta, escolhas de porção e lugar no refeitório e montagem do barco interrompida. Comparar a reação dos guardas à mesma ação com e sem máscara de ruído. Repetir com o áudio desligado e verificar se os indicadores permitem tomar as mesmas decisões. |
| Cooperação e vitória | Percorrer cada rota com os sinais. Testar primeira chegada, recuo, jogadores em destinos diferentes, segunda chegada correta, vitória única e nova sala após o resultado. |
| Rede | Testar dois clientes locais e dois computadores em redes diferentes com endereço público. Verificar incompatibilidade de versões, queda durante uma ação, feedback ao parceiro e privacidade da pista e das posições ocultas. Medir atraso e volume dos estados na partida completa. |
| Apresentação e distribuição | Inspecionar 1280 × 720 e 1920 × 1080 em janela e ecrã inteiro. Verificar leitura sem cor e sem som. Extrair os pacotes finais em Windows e Linux, abrir o jogo, ligar pela Internet e conferir versão, recursos e licenças. |
| Playtest | Testar com pelo menos três pares novos, incluindo um sem microfone. Distribuir os pares pelas duas rotas e registar conclusão, tempo até ao primeiro sinal, capturas, tempos de espera, mudanças de plano e pedidos de ajuda. Meta inicial de dois pares a concluir sem ajuda e uma conclusão sem microfone. |

Cada fecho regista revisão, plataforma, versões de mapa e protocolo, passos executados e resultado. O playtest deve esclarecer se ambos tiveram uma tarefa, se perceberam a oportunidade criada pelo evento e se encontraram uma alternativa quando ela acabou.

Na avaliação das mecânicas, registar por interação a primeira escolha do par, o tempo até entender o feedback, a contribuição de cada papel e o efeito da ação no percurso. Um minijogo fecha quando um par novo consegue explicar o que mudou no mundo e retomar a partida depois de uma interrupção. Comparar tentativas da mesma rota com escolhas diferentes para confirmar que as mecânicas afetam a experiência.

## 11. Riscos de produção

| Risco | Resposta |
| --- | --- |
| A prisão cresce mais depressa do que o conteúdo jogável. | Limitar setores à sua primeira função. Testar o trajeto a partir do pátio com dois clientes antes de criar salas adicionais. |
| Uma oportunidade desaparece e deixa a rota bloqueada. | Testar também com eventos desativados. A ronda regular oferece janelas e a recuperação repõe recursos necessários à progressão. |
| A assistência fica reduzida a esperar pelo parceiro. | Dar ao vigia acesso visual e uma decisão que altere a janela. Medir o tempo de espera por papel e ajustar estações ou distância. |
| Rotas divergem nos sistemas comuns. | Integrar alterações partilhadas na `dev`, e testar túnel e barco numa revisão única após mudanças à planta, inventário, guardas ou captura. |
| Os dois clientes online apresentam estados incompatíveis. | Registar a semente e os eventos, comparar as vistas dos clientes e testar a mesma revisão primeiro localmente e depois em redes separadas. |
| A arte atrasa a verificação de furtividade. | Avançar com geometria e indicadores simples. Fechar arte quando a colisão, a visibilidade e as interações do setor já tiverem passado no teste com dois jogadores. |
| Os minijogos interrompem a cooperação e alongam tarefas rotineiras. | Medir a duração e o tempo ocioso do parceiro. Usar um desafio curto por estação e dar aos jogadores alternativas pelo mapa, pela rotina ou pelo uso de objetos. |
