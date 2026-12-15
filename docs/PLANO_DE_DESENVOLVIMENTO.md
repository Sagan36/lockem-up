# Plano de desenvolvimento · Lock’em Up

## Objetivo

Construir um jogo cooperativo online em 2D cuja partida decorre numa prisão inteira. Dois amigos começam presos em setores diferentes. Cada jogador abre a sua instância do jogo, controla uma personagem e tem acesso à informação do seu papel. Ao explorar a prisão e observar as patrulhas, os dois descobrem como preparar uma saída comum.

**A única fuga da partida acontece quando os dois atravessam o perímetro da prisão e chegam à mesma zona exterior. Nesse momento, a partida termina para ambos.** As portas e os puzzles alteram os acessos dentro da prisão e ajudam a preparar esse desfecho.

O documento de design da equipa descreve uma ala de demonstração para validar a cooperação e a comunicação limitada (*Lock’em Up — Game Design Document*, pp. 1–3). O demo atual implementa essa ala. O mapa da prisão inteira é o ponto de partida desta refatorização. [Cliente atual](../game/scripts/main.gd) · [Envio de estado atual](../server/server.py)

## A prisão

Proposta de planta jogável, com setores ligados num único mapa. Cada setor tem uma função na preparação da fuga. A dupla pode voltar a áreas já visitadas para procurar informação, usar um acesso entretanto aberto ou esperar pela patrulha.

| Setor | Função na partida |
| --- | --- |
| **Bloco de celas** | Posições iniciais separadas e uma interação em segurança para ensinar a comunicar com símbolos. |
| **Pátio e corredores comuns** | Ligações entre setores, pontos de contacto visual e oportunidades para observar as rotinas dos guardas. |
| **Manutenção** | Informação sobre os acessos de serviço e mecanismos que um jogador pode operar para ajudar o outro. |
| **Segurança e perímetro** | Acesso vigiado ao limite da prisão. As duas rotas convergem numa saída comum para o exterior. |

## Desenvolvimento da partida

| Papel | O que vê | O que faz pelo outro jogador |
| --- | --- | --- |
| **Navigator** | Os setores onde circula e as pistas que lê no mapa tatuado no braço. | Identifica ligações e acessos úteis, transmite pistas e opera mecanismos que exigem coordenação. |
| **Smuggler** | Os setores onde circula, os mecanismos ao seu alcance e os objetos que pode usar. | Comunica o que encontra, usa o clipe nos obstáculos previstos e opera os controlos que o Navigator não consegue alcançar. |

1. **Reconhecer a prisão.** Os jogadores começam separados, exploram os setores acessíveis, descobrem por onde circulam os guardas e identificam o que os impede de chegar ao perímetro. O bloco de celas ensina uma troca simples de sinais enquanto ainda estão a aprender a jogar.
2. **Preparar a fuga.** Cada papel descobre informação ou obtém acesso de que o outro precisa. Cruzam pistas, abrem passagens e escolhem por onde avançar e quando agir. O Service Gate é um exemplo de obstáculo interno. O Navigator transmite a sequência, o Smuggler introduz os símbolos e os dois acionam as alavancas em simultâneo para criar uma ligação entre setores.
3. **Executar a fuga e terminar a partida.** Com o percurso preparado, os dois convergem no perímetro e escolhem uma abertura na patrulha para atravessar a saída comum. A chegada de um jogador mantém a partida ativa. Quando ambos chegam à zona exterior, o servidor declara a vitória e encerra a partida para os dois clientes.

Toda a fuga pode ser concluída com sinais visuais. A voz de proximidade permite transmitir pistas mais depressa, com o risco de alertar o guarda. Uma captura repõe o puzzle e a patrulha em curso para ambos, enquanto o progresso dos puzzles concluídos é preservado.

## Refatorização técnica

- **Servidor Python.** Manter uma sessão que abrange toda a prisão e o seu perímetro. O servidor preserva o estado das portas, dos itens, das patrulhas e dos puzzles quando os jogadores mudam de setor. A vitória acontece uma vez por partida, quando ambos estão na zona exterior comum, e o resultado é enviado aos dois clientes.
- **Estado por jogador.** Enviar a área ativa, a personagem local, as entidades visíveis e os objetivos privados daquele papel. Partilhar os eventos de que os dois precisam, como a abertura de um portão ou a chegada do parceiro à saída. A sequência da tatuagem só é enviada ao Navigator.
- **Cliente Godot.** Construir os setores ligados em `Node2D`, com `TileMapLayer` para o mapa e uma `Camera2D` por cliente. Mostrar a zona onde o jogador se encontra e as entidades que consegue ver. Usar uma única fonte de dados para alinhar limites, portas e estações interativas entre a apresentação e a simulação. [Documentação do TileMapLayer](https://docs.godotengine.org/en/4.8/classes/class_tilemaplayer.html)
- **Ligação e comunicação.** Aproveitar a criação de salas por WebSocket e versionar as mensagens ao trocar o formato de estado. Validar os sinais nos pontos com contacto visual entre as zonas e rever o alcance da voz com a geometria 2D. Testar pausa, captura, desconexão e fim da partida.

## Direção visual e substituição dos assets

Usar pixel art vista de cima, com divisões pequenas, pisos e paredes fáceis de distinguir e guardas cuja direção se reconheça à primeira vista. A referência de *The Escapists* é a leitura visual da prisão e o ritmo de observar a patrulha antes de agir. O Lock’em Up terá mapas, personagens, interface e áudio próprios. [Referência visual e temática da Team17](https://www.team17.com/games/the-escapists)

Começar com uma grelha de 16 × 16 píxeis para testar a escala e usar filtragem `Nearest` no protótipo. A lista seguinte é uma seleção para prototipagem. A licença e a origem de cada ficheiro efetivamente integrado serão registadas nos [créditos do projeto](../references.md#references-for-the-multiplayer-2d-plan).

| Candidato | Uso proposto | Fonte e licença |
| --- | --- | --- |
| **Roguelike Modern City**, Kenney | Base para pisos e superfícies dos setores da prisão e do exterior. Desenhar peças próprias para o perímetro, grades, beliches, alavancas e painéis. | [Pack oficial](https://kenney.nl/assets/roguelike-modern-city) · [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| **Roguelike Characters**, Kenney | Base para prototipar as silhuetas dos dois jogadores e do guarda. Criar os uniformes e as poses de movimento para a versão do jogo. | [Pack oficial](https://kenney.nl/assets/roguelike-characters) · [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

Substituir o conjunto completo da versão atual, incluindo os modelos 3D da Quaternius e Prison Complex Builder, as respetivas texturas, o ícone, a interface e os sons do demo. Retirar os ficheiros antigos e as referências de importação quando a fuga 2D arrancar e o pacote de distribuição for verificado. O commit do demo serve de ponto de recuperação durante a migração.

## Ordem de desenvolvimento

1. **Desenhar a planta da prisão.** Definir os setores, as ligações, os pontos de partida, as patrulhas, os acessos condicionados e o perímetro. Construir a planta em 2D com arte provisória e confirmar que os dois conseguem circular e regressar pelos acessos abertos.
2. **Dar utilidade aos setores e aos papéis.** Ligar exploração, recolha de pistas, utilização de objetos e mecanismos. Testar como o estado persistente da prisão e a informação privada de cada jogador criam decisões em conjunto.
3. **Implementar o fim da partida.** Ligar a preparação ao acesso ao perímetro, validar a travessia da saída comum e encerrar a sessão de jogo para ambos no mesmo momento.
4. **Aplicar a nova direção visual.** Integrar os tiles e sprites selecionados, desenhar os elementos próprios da prisão e substituir interface, ícone e sons. Remover os recursos e cenas 3D do fluxo novo e dos pacotes.
5. **Validar a partida completa.** Adaptar os testes automatizados, jogar desde os setores iniciais até ao exterior em computadores de redes diferentes e atualizar o README com o fluxo final.

## Critérios de aceitação do jogo 2D

- Dois clientes entram na mesma sala e começam em setores diferentes da mesma prisão. Cada um controla a sua personagem, recebe a informação privada do próprio papel e consegue ver o parceiro quando existe linha de visão.
- Os jogadores exploram setores com funções distintas, encontram pistas e recursos em mais de um local e usam-nos para preparar a saída. Podem regressar a setores acessíveis com as portas, os itens e os puzzles no estado em que os deixaram.
- Abrir portas e resolver puzzles altera as possibilidades dentro da prisão. A chegada de um único jogador à saída mantém a partida ativa. Quando ambos estão juntos na mesma zona exterior, o servidor encerra a partida uma só vez e mostra aos dois o ecrã final de vitória.
- A fuga pode ser concluída com o microfone desligado. Uma captura repõe o puzzle e a patrulha em curso nos dois clientes e mantém os puzzles já resolvidos. Pausa e saída da sala produzem resultados coerentes nos dois clientes.
- O cliente abre a área certa, usa arte 2D e corre a fuga sem carregar modelos, texturas, interface ou áudio do demo anterior. Todos os recursos externos da build têm origem e licença registadas.
- Um par em duas redes consegue criar a sala, entrar pelo endereço público e completar a fuga. Registar o tempo até à primeira colaboração e os pontos em que um jogador fica sem uma ação clara.
