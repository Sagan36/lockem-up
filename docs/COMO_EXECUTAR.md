# Como executar o Lock’em Up

Este guia é para o protótipo 2D. Cada sala tem dois jogadores, o Navigator e o Smuggler. Se os três quiserem testar juntos, façam rodízio entre as partidas.

Se você já tem o projeto aberto e o servidor rodando, vá direto para [Jogar sozinho como os dois jogadores](#jogar-sozinho-como-os-dois-jogadores).

## 1. Preparar o projeto

Instale Git, **Godot 4.8 stable (Standard)** e **Python 3.10 ou superior**. Use a mesma versão do Godot que o restante da equipe. A máquina que hospeda as salas precisa do Python para rodar o servidor. Quem só vai abrir o cliente e entrar numa sala já hospedada precisa apenas do jogo.

Para baixar o código pela primeira vez, rode estes comandos no PowerShell ou no terminal:

```sh
git clone --branch dev https://github.com/Sagan36/lockem-up.git
cd lockem-up
```

Se já tiver um clone, rode `git switch dev` e `git pull --ff-only` na raiz do repositório, com as suas alterações locais já guardadas.

Para testar a planta do M1, abra a branch `feat/courtyard-mess-hall` e execute tanto o servidor como os dois clientes a partir dessa branch.

## 2. Iniciar o servidor de salas

Rode os comandos na raiz do repositório, onde ficam as pastas `game/` e `server/`.

**Windows · PowerShell**

```powershell
py -3 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r server/requirements.txt
.\.venv\Scripts\python.exe server/server.py
```

Se `py` não estiver disponível e `python --version` mostrar Python 3.10 ou superior, use `python -m venv .venv` na primeira linha.

**Linux · terminal**

```sh
python3 -m venv .venv
./.venv/bin/python -m pip install -r server/requirements.txt
./.venv/bin/python server/server.py
```

Crie o ambiente e instale as dependências na primeira execução. Nas seguintes, basta rodar o último comando. Quando aparecer `Lock’em Up listening on ws://127.0.0.1:8765`, deixe esse terminal aberto. Para parar o servidor, pressione **Ctrl+C**.

Se o terminal disser que a porta `8765` está ocupada, confira se você já tem um servidor do Lock’em Up aberto. Se precisar subir outro, acrescente `--port 8766` ao comando do servidor e use `ws://127.0.0.1:8766` nos dois lobbies locais.

## 3. Abrir o jogo no Godot

1. Abra o gerenciador de projetos do Godot e escolha **Import**. Selecione `game/project.godot` dentro do clone.
2. Espere a importação terminar e pressione **F5** para executar a cena principal. O jogo abre no lobby **Cell Block**.

## Jogar sozinho como os dois jogadores

Você pode fazer o percurso do bloco de celas até o pátio com **um teclado**, alternando o controle entre duas janelas na mesma máquina.

1. Deixe **um servidor local** rodando conforme a etapa 2. Abra a primeira instância do jogo com **F5**.
2. Mantenha a primeira instância aberta. Em outro terminal, na raiz do repositório, rode `godot --path game` para abrir a segunda janela. Se o comando `godot` não estiver no PATH, use o executável do Godot pelo caminho completo. No PowerShell, com o Godot instalado pela Steam no caminho padrão:

   ```powershell
   & 'C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' --path game
   ```

   Você também pode usar o comando em dois terminais separados para abrir as duas instâncias em janelas independentes do editor.

3. Use **`ws://127.0.0.1:8765`** no campo de endereço dos dois lobbies. Na primeira janela, clique em **Create room** e copie o código de seis caracteres. Essa janela será o **Navigator**. Na segunda, cole o código e clique em **Join room**. Essa janela será o **Smuggler**.
4. Alterne com **Alt+Tab** ou clicando na janela do personagem que quer mover. **WASD** e **E** funcionam na janela em foco. Deixe o outro personagem no lugar enquanto controla o primeiro.

### Percurso solo até o pátio

1. Com o **Navigator**, ande até a porta da cela, abra com **E** e siga até o ponto marcado junto à grade central. Troque para o **Smuggler**, abra a porta da outra cela e leve-o ao ponto marcado do lado oposto da grade.
2. Volte ao **Navigator**. Pressione **M** para ver a tatuagem, depois **C** e **1**, **2** ou **3** para enviar o símbolo correspondente. Mantenha o Smuggler junto à grade até o sinal chegar.
3. Troque para o **Smuggler**, vá até o painel, pressione **E** e escolha o símbolo recebido. Isso abre os dois portões no fim das galerias.
4. Leve um personagem por vez ao corredor inferior. Deixe o primeiro esperando no corredor enquanto traz o segundo. Quando os dois estiverem lá, a porta do pátio abre. Passe os dois pela porta para concluir o percurso.

### Volta completa pela prisão no M1

1. No lado sul do pátio, a biblioteca fica à esquerda, o refeitório ao centro e a segurança à direita. Atravesse a biblioteca para chegar à direção. Use **E** perto dos avisos para ler a nota da biblioteca e a planta da ilha.
2. Entre na manutenção pelo refeitório ou no depósito pela segurança. As duas portas abrem com **E** e ficam abertas para os dois jogadores. A manutenção e o depósito têm uma passagem direta entre si.
3. Saia pelo perímetro e desça por um dos acessos à costa. Siga até ao cais e use **E** junto ao barco para o inspecionar. Os círculos no chão assinalam pontos onde a dupla pode voltar a reunir-se e trocar sinais.
4. Volte por um dos acessos abertos ao pátio e suba pelo corredor até ao bloco de celas. O atalho da biblioteca e a saída de serviço estão marcados como restritos.

## Jogar em computadores diferentes

Quem hospeda inicia o servidor e um túnel, conforme as [instruções de jogo pela internet](../README.md#play-with-a-friend-over-the-internet), e envia a URL pública `https://` ou `wss://` ao outro jogador. Os dois usam essa mesma URL no lobby. O Navigator escolhe **Create room** e compartilha o código. O Smuggler digita o código e escolhe **Join room**.

Se a conexão falhar, confirme se o servidor ainda está rodando e se os dois clientes usam o mesmo endereço. `127.0.0.1` aponta para o próprio computador de quem o digita. Se alguém sair ou o convite expirar, crie outra sala e compartilhe o novo código.

## Teste rápido depois de uma mudança

Para testar o servidor, rode o comando do seu sistema na raiz do repositório. Esses testes iniciam as próprias salas de teste.

**Windows · PowerShell**

```powershell
.\.venv\Scripts\python.exe -m unittest discover -s server/tests -v
```

**Linux · terminal**

```sh
./.venv/bin/python -m unittest discover -s server/tests -v
```

Para testar o jogo com dois clientes automatizados, mantenha o servidor da etapa 2 rodando, importe o projeto no Godot e execute este comando na raiz do repositório:

```sh
godot --headless --path game --script res://tests/cell_block_playthrough.gd
```

Na branch `feat/courtyard-mess-hall`, este teste percorre o mapa v5 com o protocolo `cell-block-1`. Cria uma sala local, abre o pátio pelo tutorial, visita todos os setores com os dois clientes e volta ao bloco. Também verifica sinalização, oclusão, abertura de portas, acesso restrito e leitura de avisos.

A verificação do M1 em Windows com Godot 4.8 passou este percurso e os 23 testes Python. A visita ao cais termina com o regresso à prisão. A interação com o barco nesta versão apresenta o estado do casco e a pista sobre a madeira.

Os comandos de verificação e empacotamento também estão no [README](../README.md#verify-and-package).
