# Plano de desenvolvimento · Lock’em Up

## Objetivo

Transformar o demo numa fuga cooperativa online em 2D para duas pessoas. Cada jogador abre a sua instância do jogo, controla uma personagem e percorre uma zona própria. As duas zonas fazem parte da mesma prisão e da mesma partida. O que um jogador descobre ou faz altera as possibilidades do outro.

O demo atual já dá a cada jogador uma câmara online e um HUD próprio. Os dois clientes ainda recebem a geometria da mesma ala e o estado público das mesmas personagens. A refatorização começa por dar a cada papel um espaço, uma tarefa e informação próprios. [Cliente atual](../game/scripts/main.gd) · [Envio de estado atual](../server/server.py)

## Primeira fuga jogável

Proposta para validar a cooperação antes de expandir a prisão. Os papéis atuais dão um ponto de partida para testar o ritmo de cada lado.

| Papel | O que vê | O que faz pelo outro jogador |
| --- | --- | --- |
| **Navigator** | Posto de manutenção, esquema parcial das portas e uma sequência de símbolos que só ele conhece. | Envia a sequência e usa o quadro de controlo para abrir uma passagem por tempo limitado. |
| **Smuggler** | Ala de serviço, patrulha local e símbolos nas portas, visíveis ao aproximar-se. | Identifica e comunica a porta ativa, confirma a sequência no painel e aciona a alavanca que liberta a rota do Navigator. |

1. Os dois entram com um código de sala e começam em zonas diferentes, cada um com a sua câmara, HUD e objetivo imediato.
2. O Smuggler identifica a porta ativa e comunica o símbolo ao Navigator. O Navigator cruza o símbolo com o esquema, envia a sequência e abre a passagem no momento certo.
3. O Smuggler atravessa a ala evitando a patrulha e liberta o acesso do Navigator. A vitória acontece quando ambos atingem os respetivos pontos de saída. A fuga inteira tem de funcionar só com sinais.

## Refatorização técnica

- **Servidor Python.** Separar a sessão em áreas identificáveis, com colisões, guardas e interações próprias. Manter no servidor a autoridade sobre entradas, portas, patrulhas, checkpoints e vitória. Uma ação de um papel só pode mudar a outra área através de uma regra explícita da partida.
- **Estado por jogador.** Enviar a área ativa, a personagem local, as entidades visíveis e os objetivos privados daquele papel. Partilhar apenas os eventos que os dois precisam de conhecer, como uma passagem aberta. O código do Navigator fica no servidor até ser enviado ao cliente certo.
- **Cliente Godot.** Construir as duas áreas em `Node2D`, com `TileMapLayer` para o mapa e uma `Camera2D` por cliente. Carregar a cena da área que o servidor atribui. Usar uma única fonte de dados para alinhar limites, portas e estações interativas entre a apresentação e a simulação. [Documentação do TileMapLayer](https://docs.godotengine.org/en/4.8/classes/class_tilemaplayer.html)
- **Ligação e comunicação.** Aproveitar a criação de salas por WebSocket, versionar as mensagens ao trocar o formato de estado e testar pausa, captura e saída. Validar primeiro os sinais entre áreas. Rever o alcance e a oclusão da voz quando a geometria 2D estiver definida.

## Direção visual e substituição dos assets

Usar pixel art vista de cima, com divisões pequenas, pisos e paredes fáceis de distinguir e guardas cuja direção se reconheça à primeira vista. A referência de *The Escapists* é a leitura visual da prisão e o ritmo de observar a patrulha antes de agir. O Lock’em Up terá mapas, personagens, interface e áudio próprios. [Referência visual e temática da Team17](https://www.team17.com/games/the-escapists)

Começar com uma grelha de 16 × 16 píxeis para testar a escala e usar filtragem `Nearest` no protótipo. A lista seguinte é uma seleção para prototipagem. A licença e a origem de cada ficheiro efetivamente integrado serão registadas nos [créditos do projeto](../references.md#references-for-the-multiplayer-2d-plan).

| Candidato | Uso proposto | Fonte e licença |
| --- | --- | --- |
| **Roguelike Modern City**, Kenney | Base para pisos, superfícies e elementos do posto de manutenção. Desenhar peças próprias para grades, beliches, alavancas e painéis. | [Pack oficial](https://kenney.nl/assets/roguelike-modern-city) · [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| **Roguelike Characters**, Kenney | Base para prototipar as silhuetas dos dois jogadores e do guarda. Criar os uniformes e as poses de movimento para a versão do jogo. | [Pack oficial](https://kenney.nl/assets/roguelike-characters) · [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

Substituir o conjunto completo da versão atual, incluindo os modelos 3D da Quaternius e Prison Complex Builder, as respetivas texturas, o ícone, a interface e os sons do demo. Retirar os ficheiros antigos e as referências de importação quando a fuga 2D arrancar e o pacote de distribuição for verificado. O commit do demo serve de ponto de recuperação durante a migração.

## Ordem de desenvolvimento

1. **Separar as duas perspetivas.** Criar duas áreas simples sem arte final, atribuir a área pelo servidor e renderizar apenas a área local em dois clientes Godot.
2. **Ligar as ações dos papéis.** Implementar o primeiro circuito completo de pistas, sinais, porta temporizada, patrulha e saída em dupla. Confirmar que os dois têm ações úteis durante a fuga.
3. **Aplicar a nova direção visual.** Integrar os tiles e sprites selecionados, desenhar os elementos próprios da prisão e substituir interface, ícone e sons. Remover os recursos e cenas 3D do fluxo novo e dos pacotes.
4. **Validar e preparar a build.** Adaptar os testes automatizados para os dois papéis, testar uma partida entre computadores em redes diferentes e atualizar o README com o fluxo final.

## Critérios de aceitação da primeira build 2D

- Dois clientes entram na mesma sala e começam em cenas diferentes. Cada um controla apenas a sua personagem e recebe apenas os dados privados do próprio papel.
- Uma ação válida de cada jogador muda o estado visível ao outro. A fuga exige ações de ambos e a vitória só é comunicada depois das duas saídas.
- A fuga pode ser concluída com o microfone desligado. Captura, pausa e saída da sala produzem resultados coerentes nos dois clientes.
- O cliente abre a área certa, usa arte 2D e corre a fuga sem carregar modelos, texturas, interface ou áudio do demo anterior. Todos os recursos externos da build têm origem e licença registadas.
- Um par em duas redes consegue criar a sala, entrar pelo endereço público e completar a fuga. Registar o tempo até à primeira colaboração e os pontos em que um jogador fica sem uma ação clara.
