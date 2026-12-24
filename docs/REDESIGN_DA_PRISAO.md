# Lock’em Up · Uma prisão que vale a pena conhecer

Proposta de design para dois jogadores · Base analisada em `a353549` · 24 de dezembro de 2026

**Decisão central** — A rotina da prisão deve dar à dupla oportunidades para preparar a fuga. Cada turno permite fazer alguma coisa útil à vista dos guardas e decidir se vale a pena abusar dessa confiança. O túnel e o barco continuam a exigir que os dois escapem pela mesma rota.

[Abrir a planta interativa](planta_prisao.html) no navegador para alternar horários e percursos. Trata-se de um esquema de ligações, sem escala. Todas as regras, metas e dimensões abaixo são propostas para testar, salvo na auditoria do estado atual.

## 1. O que está a prejudicar o jogo

| Observação no projeto atual | Consequência provável | Decisão de design |
|---|---|---|
| A planta tem 17 setores. A passagem E concentra o acesso à loja, dormitório, boxe, estufa e pedreira. | Entrar e sair da ala tende a repetir o mesmo percurso. | Abrir um segundo caminho entre pedreira e oficina, com controlo de ferramentas. |
| Segurança e Direção têm acessos de passagem. A chave de serviço está no chão da Segurança. | Entrar num espaço sensível exige pouca preparação. | Criar balcões públicos e salas internas restritas. Guardar a chave num armário com registo de retirada. |
| Uma carga consome 10 de energia. A recuperação parado fora da cela é 6,5 por segundo. | Em cerca de 1,5 segundos o custo desaparece. Comer e descansar perdem importância. | Recuperação passiva limitada, refeições úteis e descanso rápido disponível sem dinheiro. |
| A escavação tem três etapas de 3 s em modo rápido ou 6 s em modo silencioso antes dos multiplicadores. | Uma colher e um breve período sem vigilância podem resolver quase toda a rota. | Conservar a abertura na cela e acrescentar um percurso subterrâneo com bifurcação, ruído e gestão da terra. |
| A chamada para comer dura 60 s e a de recolher 90 s. Largar os controlos inicia o percurso automático. | Quem chega cedo pode ficar à espera. Um desvio intencional é difícil de manter. | Fazer a escolta avançar por chegada, manter um prazo máximo e permitir recusar o acompanhamento. |
| Uma captura reinicia os inventários dos dois jogadores. | Um erro local pode anular um bom plano do parceiro. | Separar infração individual, alerta de setor e bloqueio geral. |

### Distâncias de referência

Medições da [planta atual](../game/maps/cell_block.json) com `CellBlockSession._guard_route`, portas `nsABY` desbloqueadas e velocidade base de 4,8 quadrículas/s. Os tempos estimam deslocação pelos centros das quadrículas, sem pausas, carga, furtividade ou filas. Não são medições de uma dupla a jogar.

| Percurso | Quadrículas | Tempo de referência |
|---|---:|---:|
| Portão do pátio → carrinho de minério | 57 | 11,9 s |
| Carrinho → lugar do Navigator no refeitório | 63 | 13,1 s |
| Cela do Navigator → mesmo lugar | 47 | 9,8 s |
| Portão do pátio → chave na Segurança | 29 | 6,0 s |
| Colher no refeitório → escavação na cela | 50 | 10,4 s |

## 2. A planta proposta

Manter a ilha contínua. Conservar posições, colisões e enigmas do bloco inicial até ao portão Y no primeiro protótipo. Reorganizar primeiro as ligações a sul e a leste. Só aumentar os limites da ilha se os percursos testados o exigirem.

| Zona | Vida da prisão | Oportunidade de fuga | Como reconhecer |
|---|---|---|---|
| Norte · celas A/B e dormitório | Dormir, guardar objetos, falar pelas grades | Ocultar a entrada do túnel, passar ferramentas e receber avisos | Números esmaltados, mantas ocres e luz quente individual |
| Centro · praça de contagem | Consultar horários, escolher turno, encontrar o parceiro | Observar a mudança da guarda e seguir carrinhos de serviço | Torre do relógio, linhas brancas no chão, quadro de turnos |
| Oeste · biblioteca, visitas e enfermaria | Estudar, trocar favores, recuperar energia | Consultar plantas parciais e identificar a próxima revista | Madeira, biombos claros e placas com livro ou cruz |
| Centro-sul · refeitório e cozinha | Comer, servir, ouvir rumores | Obter uma colher ou usar o fluxo de tabuleiros | Aço, vapor, fila e janela de devolução |
| Nordeste · loja, recreio e estufa | Comprar, treinar, jogar sinuca e colher | Trocar favores, obter ferramentas, misturar terra nos canteiros | Vegetação, toldo listrado e mural de apostas |
| Sudeste · pedreira, vestiário e oficina | Levantar ferramenta, trabalhar, devolver e reparar | Desviar uma picareta, fabricar uma escora ou preparar madeira | Carris, pó, marcações amarelas e posto de devolução |
| Sul · administração e Segurança | Pedir autorização pelo balcão | Obter uma chave ou consultar o livro de rondas | Vidros aramados e chão cinzento com linha vermelha |
| Sul exterior · armazém, lavandaria, perímetro e cais | Entregar roupa ou carga | Transportar a madeira sob cobertura e testar o barco | Carrinhos numerados, projetores e boias |
| Subsolo · fundações, coletor e saída costeira | Acesso por escavação | Escolher terra instável ou uma galeria técnica vigiada | Escoras, tubos, marcas de giz e luz portátil |

### Ligações a construir por ordem

1. **Circuito público.** A praça liga-se ao refeitório, biblioteca e recreio. O recreio distribui os jogadores pela loja, estufa e boxe. A loja deixa de ser um corredor obrigatório. O dormitório recebe uma ligação direta à galeria residencial para evitar que os reclusos atravessem a loja de madrugada.
2. **Circuito industrial.** Da praça à estufa, seguir para o vestiário e a pedreira. Uma nova saída liga a pedreira à oficina e daí à praça. A saída do vestiário tem controlo de ferramentas. A da oficina abre durante entregas, tem uma linha de visão longa e inclui um nicho de espera.
3. **Circuito de serviço.** Cozinha → lavandaria → armazém → cais. Exige trabalho, chave ou distração. O acesso entre cozinha e lavandaria nunca permite atravessar o confinamento do refeitório sem uma evasão deliberada.
4. **Circuito subterrâneo.** Cela → fundações → bifurcação → coletor → costa. A entrada de manutenção serve de ponto para o parceiro entregar escoras. A saída não termina a partida enquanto faltar o segundo jogador.

**Regras de construção.** Corredores principais com três quadrículas livres, portas de fluxo coletivo com duas e portas individuais com uma. Reservar uma posição de interação livre em frente a cada objeto. Qualquer sala com duas saídas deve oferecer uma diferença verificável de risco, tempo ou permissão. Nenhum ponto de aparecimento, entrega ou escolta fica na trajetória de uma folha de porta.

## 3. Um dia jogável

A proposta mantém cerca de 15 minutos como referência inicial. As chamadas terminam mais cedo se a dupla chegar e os acessos estiverem desimpedidos. Os dois podem concordar em dormir. O relógio de jogo avança até à fase seguinte quando houver antecipação.

| Duração real máxima | Fase | Ações e mudanças no espaço |
|---|---|---|
| 45 s | Abertura e contagem | Destrancar celas, indicar a ronda e permitir selecionar tarefas junto ao quadro. No primeiro dia, começar aqui após o reencontro. |
| 3 min 30 s | Manhã | Empregos, biblioteca, treino, visitas e exploração. Uma entrega anunciada abre a oficina. |
| 35 s | Chamada para almoço | Abrir percursos legais, sinalizar a fila e aproximar os guardas. Últimos 10 s com aviso visível. |
| 1 min 15 s | Almoço | Fechar acessos após a passagem. Comer, servir, trocar rumores, devolver tabuleiros ou aproveitar uma distração. |
| 4 min | Tarde | Reabrir o pátio. Entregas industriais, compras, favores e preparação das rotas. |
| 1 min 30 s | Recreio e troca de turno | Encerrar novos turnos de trabalho, manter devoluções abertas, acender projetores e mudar patrulhas. |
| 45 s | Recolher | Escoltar cada personagem até à sua ala. O dormitório recebe os restantes reclusos. |
| 2 min 40 s | Noite | Trancar celas, reduzir iluminação e alternar rondas. Esconder, escavar ou votar para dormir. |

**Total máximo de 15 minutos.** A contagem inicial do tutorial não consome tempo de trabalho. Uma dupla experiente pode fugir no primeiro dia. O segundo dia serve para recuperar, aproveitar outra janela ou mudar de plano.

### Como a escolta deve funcionar

- O guarda aproxima-se, indica o destino e passa a liderar. Segurar a interação até preencher o indicador ativa o acompanhamento. Qualquer movimento manual cancela-o. A dupla pode seguir a pé sem o automatismo.
- Uma porta de grupo espera que a passagem fique livre. Se houver congestionamento, os NPCs cedem passagem e o servidor volta a calcular a fila. O guarda fica do lado de fora das celas.
- Quem ficar para trás, visível e sem autorização, recebe ordem de regresso e escolta individual. Se estiver oculto, a ausência inicia uma busca localizada. Uma fuga já em curso continua jogável. Reposicionamento automático fica reservado a falhas de navegação confirmadas.
- Começar uma chamada não rouba uma ferramenta ao jogador. O guarda oferece devolução no posto móvel. Esconder uma ferramenta ou evitar a fila conta como tentativa de desvio. Mostrar a consequência antes de confirmar.
- No almoço, os dois acessos do salão fecham. A passagem de tabuleiros permite trocar objetos, sem passagem de personagens. Uma exceção de serviço tem de constar no quadro de turno.

## 4. Como tornar a cooperação necessária

| Situação | Navigator | Smuggler | Decisão em conjunto |
|---|---|---|---|
| Pedreira | Lê o sinal da próxima entrega e observa a ronda | Trabalha ou leva a ferramenta até à saída | Devolver, sair pela revista ou arriscar a janela da oficina |
| Refeitório | Identifica o funcionário que recolhe os talheres | Troca o tabuleiro ou esconde a colher | Gastar um favor para criar uma distração ou esperar pela fila |
| Noite | Escava, marca o ponto fraco ou coloca uma escora | Escuta a ronda da outra ala e envia sinais pela tubagem | Fazer outro golpe ou repor a cobertura |
| Cais | Lê a pressão do motor do lado do painel | Ajusta a válvula do lado do casco | Testar com ruído agora ou aguardar pelo gerador |

Os papéis aproveitam vantagens diferentes. Qualquer um pode trabalhar, transportar ou escavar. A interação de cada rota deve permitir trocar de função entre tentativas. Se a voz falhar, sinais visuais curtos permitem comunicar “agora”, “espera” e “guarda”. Um sinal enviado por tubagem só chega aos pontos ligados.

### Exemplo de uma partida

De manhã, um jogador aceita o turno da pedreira enquanto o outro visita a biblioteca. A planta indica uma parede fina sob a lavandaria. A dupla ouve o anúncio de inspeção e devolve a picareta. Ao almoço, obtém uma colher. À tarde, decide gastar o salário numa reparação ou comprar um favor para desviar madeira. À noite, abre a entrada com a colher. O parceiro dá o aviso da ronda e ambos escondem os vestígios. Na manhã seguinte podem retomar a escavação ou aproveitar a entrega do cais. Uma decisão prudente no primeiro turno continua a ser útil.

## 5. Progressão, risco e minijogos

### Economia inicial a testar

- Preservar os salários atuais de 8 a 18 moedas por tarefa e o bónus de quota. A picareta emprestada continua gratuita. Manter pelo menos um trabalho sem ferramentas e uma forma gratuita de recuperar energia.
- Fora das atividades, recuperar 1 ponto de energia por segundo até 40. Refeição completa recupera 35, descanso no banco recupera até 65 e sono recupera 100. Com energia baixa continuam disponíveis movimento, devolução, alimentação e comunicação.
- Manter fita a 18 e pá de jardim a 45. Acrescentar um favor por 25 para atrasar uma ronda durante 12 s. O quadro de turno mostra o pagamento, o custo, o requisito em falta e onde o obter.
- A loja mostra preço, saldo após compra, durabilidade e risco de revista. Se o inventário estiver cheio, indicar o motivo antes de aceitar o clique. Não retirar dinheiro em compras recusadas.

### O que muda em cada atividade

| Atividade | Desafio e decisão | Consequência |
|---|---|---|
| Pedreira | Manter o mostrador circular. Depois de três acertos, escolher entre entregar ou tentar uma extração adicional num arco estreito. | Entrega garante salário. A tentativa extra vale mais 5 moedas e arrisca desgaste e ruído, preservando o salário base. |
| Jardinagem e estufa | A horta mantém o controlo de caudal. Na estufa, encaminhar água entre dois canteiros com necessidades diferentes. | Regar demais deixa pegadas. A terra pode ser escondida num canteiro preparado. |
| Cozinha e oficina | A cozinha pede doses de tamanhos diferentes conforme a fila. A prensa usa pressão, temperatura e uma escolha de material. | A cozinha dá acesso ao circuito de tabuleiros. A oficina permite reparar ou fabricar uma escora. |
| Sinuca | Apontar diretamente na mesa com rato ou teclado, puxar para controlar força, mostrar apenas a primeira colisão provável. | Ganhar dá um favor. Uma aposta é opcional e limitada ao saldo. |
| Boxe e ginásio | No boxe, ler movimentos e alternar bloqueio, esquiva e golpe. No banco, controlar a subida e a descida. | O treino melhora atributos com ganhos decrescentes por dia. |
| Biblioteca | Usar a memória já implementada para reconstruir três partes de uma planta. | Escolher uma pista da rota do túnel ou do cais. Repetir não acumula mapas idênticos. |
| Fechaduras e trocas | Mostrar ferramenta, altura do pino e risco de ruído. Numa troca, mostrar as duas mãos, o item e o espaço disponível. | Falhar faz ruído. Uma entrega recusada mantém o item no lado de origem. |

### Falhar sem destruir a partida

1. **Suspeita individual.** Um guarda viu ou ouviu algo. Mostrar a causa e a direção. O jogador ainda pode parar, guardar ou devolver.
2. **Revista.** Confiscar apenas o contrabando detetado no revistado. Registar o destino no depósito de apreensões. O parceiro mantém o inventário.
3. **Alerta de setor.** Durante 45 s, reforçar a saída relevante e mostrar a alternativa disponível. Preservar a saída legal para a rotina.
4. **Bloqueio geral.** Reservar para tentativa de fuga confirmada. Duração inicial de 90 s. Nunca apagar simultaneamente o progresso do túnel, a madeira instalada e os esconderijos.

Se uma ferramenta única for perdida, deve existir recuperação por depósito, novo empréstimo ou fabrico. Se os dois forem apanhados em lados diferentes de uma porta, cada um deve conseguir voltar ao circuito público.

## 6. Direção visual e leitura

- **Celas.** Manter as camas e os objetos ilustrados. Dar espessura à parede posterior, colocar o número sobre a abertura real e recolher a grade para um bolso lateral. Atenuar a parede frontal quando ocultar o jogador.
- **Percursos.** Faixa branca para circulação comum, âmbar para serviço e vermelha para restrições. Combinar cor com setas, pictogramas e o nome do setor. No chão, usar a mesma simbologia do minimapa.
- **Atividades.** Mostrar nomes completos e tecla apenas na estação mais próxima. À distância, distinguir o objeto pela silhueta. Na aproximação, mostrar requisito, recompensa e consequência de sair. Reservar o centro do ecrã para a ação.
- **Luz e relógio.** Luz lateral na manhã, iluminação interior reforçada ao almoço, sombras longas na troca de turno e focos móveis à noite. A mudança inclui comportamento de NPCs e portas. Garantir legibilidade sem depender da cor ou do som.
- **Interface.** Um objetivo por jogador, próxima chamada, relógio, estado do parceiro e inventário. Agrupar mensagens repetidas. Usar português consistente nos textos visíveis e manter identificadores técnicos estáveis. Reservar uma opção de contraste elevado e tolerância ampliada nos desafios.

## 7. Ordem de implementação

| Entrega | Alterações | Critério de conclusão |
|---|---|---|
| 0 · Referência | Registar em testes a duração das rotas, inventários, captura e portas. Preservar a versão 8 para comparação. | Duas instâncias completam o tutorial e ambas as fugas atuais em partidas separadas. |
| 1 · Planta em protótipo | Trabalhar numa cópia da planta. Construir a praça, segundo acesso industrial, balcão da Segurança e percurso de regresso. Usar arte existente. | Chegar à pedreira por dois caminhos em horário de entrega. Uma porta bloqueada não isola a dupla. |
| 2 · Dia completo | Implementar fila, escolta voluntária, passagem por chegada, busca de ausentes e voto de sono. | Simular três dias sem bloqueios. Testar atraso, ocultação, carga, jogador em minijogo e porta ocupada. |
| 3 · Trabalho e consequências | Ligar quadro, controlo de ferramentas, empréstimo, revista individual, recuperação e economia. | Uma dupla consegue trabalhar, devolver ou desviar a picareta e recuperar de uma revista sem reiniciar. |
| 4 · Túnel | Criar o piso inferior, escoras, terra, passagem de recursos e sinais. | Escapar por duas variantes subterrâneas. Uma escora em falta permite recuar. |
| 5 · Barco | Ligar lavandaria, transporte de madeira, oficina, teste assimétrico e patrulha do cais. | Ambos os jogadores participam na reparação e embarcam. Falhar o teste permite repetir. |
| 6 · Acabamento | Diferenciar atividades ainda semelhantes, finalizar cenários, poses, sinalização, acessibilidade e desempenho. | Duplas novas distinguem os setores e explicam por que foram detetadas. |

**Primeira versão para jogar com pessoas** — concluir as entregas 0 a 3 com as fugas atuais ainda disponíveis. Só avançar para o subsolo depois de confirmar que a rotina, o trabalho e a circulação já geram decisões interessantes.

### Integração no projeto

- [Mapa](../game/maps/cell_block.json) — guardar ligações, destinos de fila, horários, capacidade e posições utilizáveis nos dados. Para a alteração de planta, incrementar a versão e validar as duas aplicações contra a mesma versão.
- [Servidor](../server/cell_block.py) — manter a autoridade sobre portas, tempo, pagamento e deteção. Separar horários e permissões em módulos testáveis. Usar uma única decisão de acesso para colisão, IA, minimapa e indicações. Preservar os atalhos de debug independentes.
- [Trabalho](../server/sim/work.py), [economia](../server/sim/economy.py) e [catálogo](../game/data/catalog.json) — definir requisitos, desgaste, valores e recuperação no mesmo conjunto de dados. Revalidar inventário antes de concluir uma ação.
- [Cenário](../game/scripts/world/cell_block_map.gd) — substituir gradualmente as posições fixas de carris, canteiros, ringue, luzes e decoração por pontos da planta. Mover uma sala deve mover o seu conteúdo, sem corrigir coordenadas à mão em vários ficheiros.
- [Testes](../server/tests/test_cell_block.py) e [percurso Godot](../game/tests/cell_block_playthrough.gd) — preservar a abertura em três atos, acrescentar testes com caminhos alternativos, interrupções e duas posições de câmara. Testar também com voz desligada.

## 8. Como decidir se a nova versão é melhor

Fazer uma primeira ronda com cinco duplas novas. Observar uma partida sem instruções externas e outra com os papéis trocados. Registar a primeira escolha, minutos parados, tentativas por atividade, objeto perdido, causa de captura e reação da dupla. Estes limiares são metas de protótipo.

| Pergunta | Meta inicial | Se falhar |
|---|---|---|
| Sabem onde começar depois de Y? | 4 de 5 duplas escolhem um trabalho ou uma pista em 90 s. | Reposicionar quadro e sinais antes de acrescentar tutoriais. |
| A rotina interrompe demasiado? | Espera obrigatória inferior a 15 s por chamada depois de ambos chegarem. | Rever filas e condições de fecho. |
| O risco é compreensível? | 4 de 5 explicam a última revista e como evitá-la. | Mostrar o motivo, testemunha e opção de devolução mais cedo. |
| Os dois têm decisões? | Cada jogador toma pelo menos uma decisão que altera o plano da dupla por fase livre. | Dividir informação e criar outra tarefa simultânea. |
| Há mais de uma estratégia? | Pelo menos duas duplas experimentam cada rota ao longo das dez partidas. | Comparar acessibilidade, tempo, risco e recompensa das pistas. |
| Uma falha é recuperável? | Zero bloqueios permanentes e uma ação útil disponível em 30 s após captura. | Corrigir acessos e reposição antes de produzir mais salas. |

### Limites da primeira versão

Adiar uma segunda prisão, transporte ferroviário, combates complexos, árvore extensa de receitas e narrativa cinematográfica. O primeiro investimento deve provar que dois jogadores conseguem explorar a mesma prisão, adaptar-se a uma mudança de turno e chegar à noite com um plano que escolheram juntos.
