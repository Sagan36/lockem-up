# Plano de desenvolvimento · Lock’em Up

## Objetivo

Transformar o demo num jogo cooperativo online em 2D sobre dois amigos que se deixam prender e têm de encontrar uma forma de sair juntos. Cada jogador abre a sua instância do jogo, controla uma personagem e começa numa zona diferente da mesma prisão. O que cada um descobre ou faz altera as possibilidades do outro.

A partida tem uma única fuga que encerra o jogo. A dupla vence quando os dois chegam à mesma saída e estão juntos fora do perímetro da prisão. Abrir uma porta, resolver um puzzle ou atravessar o Service Gate permite continuar a preparar a fuga dentro da prisão. O percurso do protótipo segue o documento de design do projeto (*Lock’em Up — Game Design Document*, pp. 1–3).

O demo atual já dá a cada jogador uma câmara online e um HUD próprio. Os dois clientes ainda recebem a geometria da mesma ala e o estado público das mesmas personagens. A refatorização começa por dar a cada papel um espaço, uma tarefa e informação próprios. [Cliente atual](../game/scripts/main.gd) · [Envio de estado atual](../server/server.py)

## Primeira fuga jogável

O protótipo decorre numa ala da prisão, com um tutorial em segurança, um segundo puzzle sob a vigilância de um guarda e uma saída comum para o exterior. As zonas dos jogadores ligam-se fisicamente. As grades permitem contacto visual em pontos do percurso e os dois trajetos convergem antes da fuga final.

| Papel | O que vê | O que faz pelo outro jogador |
| --- | --- | --- |
| **Navigator** | A sua zona da ala e as pistas que lê no mapa tatuado no braço. | Interpreta a pista, transmite os símbolos e aciona a sua alavanca em conjunto com o parceiro. |
| **Smuggler** | A sua zona da ala, o painel de símbolos e os mecanismos ao seu alcance. | Introduz a sequência no painel e aciona a segunda alavanca. O clipe é a sua ferramenta exclusiva de arrombamento, a integrar num obstáculo da preparação da fuga. |

1. **Explorar e aprender a comunicar.** Os dois entram com um código de sala e começam separados. Um puzzle seguro ensina a troca de um símbolo e uma ação simultânea. Ao resolvê-lo, avançam pela mesma ala.
2. **Ultrapassar o Service Gate.** O Navigator lê a sequência no mapa tatuado e o Smuggler introduz os símbolos no painel. Um código errado limpa o painel. O código certo ativa as alavancas. Depois de coordenarem o sinal `NOW`, os dois mantêm as alavancas premidas durante um segundo em simultâneo. Os portões abrem e permitem seguir pelo interior da prisão.
3. **Sair juntos da prisão.** A dupla escolhe quando avançar pelo último corredor com base na patrulha e atravessa o perímetro pela saída comum. Se só um chegar, a partida continua. Quando os dois estiverem na área de saída exterior, o servidor declara a vitória e ambos veem o fim da partida.

Toda a fuga pode ser concluída com sinais visuais. A voz de proximidade permite transmitir pistas mais depressa, com o risco de alertar o guarda. Uma captura repõe o puzzle e a patrulha em curso para ambos, enquanto o progresso dos puzzles concluídos é preservado.

## Refatorização técnica

- **Servidor Python.** Modelar as zonas como partes ligadas de uma prisão, com regras comuns para circulação, linhas de visão, patrulha e reinício do puzzle ativo. O servidor distingue a progressão interna da condição de vitória. Só declara a partida concluída quando ambos estão na área da mesma saída exterior e envia o resultado aos dois clientes.
- **Estado por jogador.** Enviar a área ativa, a personagem local, as entidades visíveis e os objetivos privados daquele papel. Partilhar os eventos de que os dois precisam, como a abertura de um portão ou a chegada do parceiro à saída. A sequência da tatuagem só é enviada ao Navigator.
- **Cliente Godot.** Construir as duas áreas em `Node2D`, com `TileMapLayer` para o mapa e uma `Camera2D` por cliente. Carregar a cena da área que o servidor atribui. Usar uma única fonte de dados para alinhar limites, portas e estações interativas entre a apresentação e a simulação. [Documentação do TileMapLayer](https://docs.godotengine.org/en/4.8/classes/class_tilemaplayer.html)
- **Ligação e comunicação.** Aproveitar a criação de salas por WebSocket e versionar as mensagens ao trocar o formato de estado. Validar os sinais nos pontos com contacto visual entre as zonas e rever o alcance da voz com a geometria 2D. Testar pausa, captura, desconexão e fim da partida.

## Direção visual e substituição dos assets

Usar pixel art vista de cima, com divisões pequenas, pisos e paredes fáceis de distinguir e guardas cuja direção se reconheça à primeira vista. A referência de *The Escapists* é a leitura visual da prisão e o ritmo de observar a patrulha antes de agir. O Lock’em Up terá mapas, personagens, interface e áudio próprios. [Referência visual e temática da Team17](https://www.team17.com/games/the-escapists)

Começar com uma grelha de 16 × 16 píxeis para testar a escala e usar filtragem `Nearest` no protótipo. A lista seguinte é uma seleção para prototipagem. A licença e a origem de cada ficheiro efetivamente integrado serão registadas nos [créditos do projeto](../references.md#references-for-the-multiplayer-2d-plan).

| Candidato | Uso proposto | Fonte e licença |
| --- | --- | --- |
| **Roguelike Modern City**, Kenney | Base para pisos e superfícies da ala e do exterior. Desenhar peças próprias para o perímetro, grades, beliches, alavancas e painéis. | [Pack oficial](https://kenney.nl/assets/roguelike-modern-city) · [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| **Roguelike Characters**, Kenney | Base para prototipar as silhuetas dos dois jogadores e do guarda. Criar os uniformes e as poses de movimento para a versão do jogo. | [Pack oficial](https://kenney.nl/assets/roguelike-characters) · [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

Substituir o conjunto completo da versão atual, incluindo os modelos 3D da Quaternius e Prison Complex Builder, as respetivas texturas, o ícone, a interface e os sons do demo. Retirar os ficheiros antigos e as referências de importação quando a fuga 2D arrancar e o pacote de distribuição for verificado. O commit do demo serve de ponto de recuperação durante a migração.

## Ordem de desenvolvimento

1. **Separar as duas perspetivas.** Criar duas zonas da mesma ala, ligadas por pontos de contacto visual e por um trajeto que converge na saída. Atribuir a zona inicial pelo servidor e dar uma câmara e um HUD próprios a cada cliente Godot.
2. **Fechar o percurso de fuga.** Implementar o tutorial, o Service Gate com patrulha e a travessia final para o exterior. Validar as contribuições dos dois papéis, a recuperação depois de uma captura e o fim sincronizado da partida.
3. **Aplicar a nova direção visual.** Integrar os tiles e sprites selecionados, desenhar os elementos próprios da prisão e substituir interface, ícone e sons. Remover os recursos e cenas 3D do fluxo novo e dos pacotes.
4. **Validar e preparar a build.** Adaptar os testes automatizados para os dois papéis, testar uma partida entre computadores em redes diferentes e atualizar o README com o fluxo final.

## Critérios de aceitação da primeira build 2D

- Dois clientes entram na mesma sala e começam em zonas diferentes da mesma prisão. Cada um controla a sua personagem, recebe apenas os dados privados do próprio papel e consegue ver o parceiro quando existe linha de visão.
- Resolver o tutorial e abrir o Service Gate muda o progresso da partida. Ao abrir os portões, os dois clientes permanecem em jogo e podem seguir para a saída exterior.
- A chegada de um único jogador à saída mantém a partida ativa. Quando ambos estão juntos na mesma zona exterior, o servidor encerra a partida e mostra aos dois o ecrã final de vitória.
- A fuga pode ser concluída com o microfone desligado. Uma captura repõe o puzzle e a patrulha em curso nos dois clientes e mantém os puzzles já resolvidos. Pausa e saída da sala produzem resultados coerentes nos dois clientes.
- O cliente abre a área certa, usa arte 2D e corre a fuga sem carregar modelos, texturas, interface ou áudio do demo anterior. Todos os recursos externos da build têm origem e licença registadas.
- Um par em duas redes consegue criar a sala, entrar pelo endereço público e completar a fuga. Registar o tempo até à primeira colaboração e os pontos em que um jogador fica sem uma ação clara.
