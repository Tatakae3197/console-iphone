# ROADMAP: Console

Dois apps feitos um para o outro, para jogar os jogos do PC no iPhone como num console. O do PC deixa tudo no máximo com um clique; o do iPhone abre direto no Big Picture da Steam.

Este arquivo é a fonte da verdade do projeto. Toda conversa nova começa lendo ele e termina atualizando ele.

## Situação atual

- Versões: PC 0.1.0 e iPhone 0.1.1
- Próximo passo: o Henrique testar os dois juntos, começando pelo PC

## Regras do projeto

- **Versões 0.x** durante a construção. A 1.0 só sai quando o Henrique disser que ficou redondo.
- **O Henrique não programa.** Explicações curtas, em português simples.
- **Tudo automático.** Só resolução e quadros por segundo aparecem como ajuste.
- **Repositório público.** Nunca gravar senha, chave, endereço de rede, nome do PC ou dado pessoal.
- **Modificar pouco a base**, para poder receber correções dela depois.
- **Não dizer que funciona no iPhone** o que só foi compilado ou aberto no simulador.
- **Fora do escopo:** estante própria de jogos e som sem perda.

## Equipamento de referência

| Item | Valor |
|---|---|
| iPhone | 18 Pro Max, tela de 2868 × 1320, 120 Hz, HDR com pico de 1.600 nits |
| Placa de vídeo | RX 9070 XT, 16 GB |
| Processador | i9-9900K |
| Sistema | Windows 11 |
| Monitor | 1440p com HDR |

## Decisões

| Tema | Decisão | Motivo |
|---|---|---|
| Base no iPhone | Moonbeam, commit `34ce6d5` | Já tem AV1, HDR, 120 quadros e abertura direta de um app do PC |
| Base no PC | Vibepollo 2.18.9 | Última estável; cria a tela virtual e já traz o Big Picture |
| Vídeo | AV1 10 bits, 150 Mbps, com queda para HEVC | O motor escolhe sozinho o que os dois lados aceitam |
| Brilho do HDR | Pico de 1.600 nits informado pela tela virtual (`rtx_hdr_peak_brightness`) | O protocolo não leva o pico do iPhone; o app do PC grava |
| App do PC | C# em .NET Framework 4.8, um arquivo só, na pasta `pc/` | Já vem no Windows 11; baixa o Vibepollo oficial e confere o SHA-256 |
| Placa AMD | `amd_quality=quality`, `ultralowlatency`, pré-análise desligada | Melhor imagem sem somar atraso |
| Moonlight comum | Também funciona com o PC preparado | O Henrique pode começar por ele |
| Som | Opus estéreo na qualidade alta | O limite do protocolo |
| Controle emulado | Xbox | O mais aceito pelos jogos da Steam |
| Sair do app | A transmissão espera até 5 minutos; depois reconecta sozinha | O jogo continua aberto no PC |
| Instalação | AltStore Classic | O SideStore depende do LocalDevVPN, que saiu da App Store em dezembro de 2026 |

## Como o código está organizado

- `pc/Host.cs`: instala, ajusta e consulta o Vibepollo. A lista de ajustes está em `Ajustes`.
- `pc/Janela.xaml`: a única tela do app do PC.
- `VoidLink/Console/ConsoleHome.swift`: ajustes travados e a lógica de achar o PC, parear, abrir e reconectar.
- `VoidLink/Console/ConsoleViews.swift`: todas as telas em português.
- `MainFrameViewController.m`, bloco Console: a ponte entre as telas novas e o motor.
- `StreamFrameViewController.m`: menu, erros e fim da transmissão passam para o `ConsoleHome`.
- As telas originais, com VNC e RDP, continuam no código, mas ficam cobertas e sem acesso.
- O projeto e o alvo do Xcode ainda se chamam `VoidLink`, como na base.

**Lançar versão:** no iPhone, subir o arquivo `VERSAO`; no PC, a `Version` em `pc/ConsolePC.csproj`. Ao enviar para `main`, o GitHub compila e publica. O do PC é instalado e testado num Windows do GitHub antes; fotos e resultado ficam no ramo `pc-telas`.

## Etapas

### Etapa 1: App do iPhone (0.1.0)

- [x] Perfil travado e tela de ajustes com resolução e quadros
- [x] Achar o PC, parear uma vez e abrir o Big Picture sozinho
- [x] Erros em português com "Tentar de novo"
- [x] Menu com ajustes, informações, teclado e encerrar
- [x] Arquivo para instalar e os dois passo a passos

Marcado significa escrito e compilado. Falta o Henrique confirmar:

- [ ] Instalação pelo AltStore
- [ ] Pareamento e abertura do Big Picture
- [ ] 2868 × 1320 a 120 quadros com HDR, no quadro de Informações
- [ ] Imagem em AV1 sem faixas nem bordas estranhas
- [ ] Controle Bluetooth e toque
- [ ] Monitor do PC voltando ao normal ao encerrar
- [ ] Sair do app e voltar

### Etapa 2: App do PC (PC 0.1.0)

- [x] Instalar o Vibepollo e deixar tudo no máximo com um clique
- [x] Parear pelo código de quatro números
- [x] Mostrar se está tudo certo e, durante o jogo, resolução, quadros, codec, HDR e bitrate
- [x] Botões para devolver o monitor, trocar de iPhone e remover

Marcado significa testado num Windows do GitHub, sem placa AMD e sem iPhone. Falta o Henrique confirmar:

- [ ] Instalação no PC dele
- [ ] Pareamento com o iPhone
- [ ] AV1, HDR e 120 quadros no quadro "Jogando agora"

### Etapa 3: Cara de console (0.3.0)

- [ ] Acordar o PC
- [ ] Bitrate que se adapta à rede
- [ ] Controle na tela para jogar sem controle físico
- [ ] Visual e abertura próprios

### Etapa 4: Fora de casa (0.4.0)

- [ ] Conexão pelo Tailscale
- [ ] Medir a rede antes de começar

## Histórico

| Data | Versão | O que mudou |
|---|---|---|
| 22/12/2026 | 0.1.0 | Primeira versão, sobre o Moonbeam |
| 22/12/2026 | PC 0.1.0 e iPhone 0.1.1 | App do PC, e textos do iPhone apontando para ele |
