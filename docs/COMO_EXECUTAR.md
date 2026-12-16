# Como executar o Lock’em Up

Este guia é para o protótipo 2D da branch `dev`. Cada sala tem dois jogadores, o Navigator e o Smuggler. Se os três quiserem testar juntos, façam rodízio entre as partidas.

## 1. Preparar o projeto

Instale Git, **Godot 4.8 stable (Standard)** e **Python 3.10 ou superior**. Use a mesma versão do Godot que o restante da equipe. A máquina que hospeda as salas precisa do Python para rodar o servidor. Quem só vai abrir o cliente e entrar numa sala já hospedada precisa apenas do jogo.

Para baixar o código pela primeira vez, rode estes comandos no PowerShell ou no terminal:

```sh
git clone --branch dev https://github.com/Sagan36/lockem-up.git
cd lockem-up
```

Se já tiver um clone, rode `git switch dev` e `git pull --ff-only` na raiz do repositório, com as suas alterações locais já guardadas.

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

## 3. Abrir o jogo no Godot

1. Abra o gerenciador de projetos do Godot e escolha **Import**. Selecione `game/project.godot` dentro do clone.
2. Espere a importação terminar e pressione **F5**. O jogo abre no lobby **Cell Block**. O **F5** executa a cena principal do projeto.
3. Para testar no mesmo computador, mantenha a primeira janela aberta e inicie uma segunda instância em outro terminal, na raiz do repositório:

   ```sh
   godot --path game
   ```

   Se `godot` não estiver no PATH, use o caminho completo do executável que você usou para abrir o editor. No PowerShell, por exemplo, `& 'C:\caminho\para\Godot.exe' --path game`. No Linux, coloque o caminho entre aspas.

## 4. Entrar numa partida

1. **No mesmo computador**, use `ws://127.0.0.1:8765` nas duas janelas. **Em computadores diferentes**, quem hospeda inicia um túnel conforme as [instruções de jogo pela internet](../README.md#play-with-a-friend-over-the-internet) e envia a URL pública `https://` ou `wss://` ao outro jogador. Os dois usam essa mesma URL no lobby.
2. O Navigator escolhe **Create room** e passa o código de seis caracteres. O Smuggler digita o código e escolhe **Join room**. A partida começa quando o segundo jogador entra.
3. Usem **WASD** para mover e **E** para abrir as portas das celas. Junto às grades, o Navigator lê a tatuagem com **M** e sinaliza com **C**, seguido de **1**, **2** ou **3**. O Smuggler usa **E** no painel e escolhe o símbolo recebido. Encontrem-se no corredor inferior para abrir a passagem ao pátio.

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

Os comandos de verificação e empacotamento também estão no [README](../README.md#verify-and-package).
