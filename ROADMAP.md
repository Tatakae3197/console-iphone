# ROADMAP: Console

App de iPhone para jogar os jogos do PC como num console: tocar no ícone e cair no Big Picture da Steam, sem configurar nada.

Este arquivo é a fonte da verdade do projeto. Toda conversa nova começa lendo ele e termina atualizando ele.

## Situação atual

- Versão: 0.1.0, código da Etapa 1
- Próximo passo: o Henrique instalar e testar no iPhone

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
| Brilho do HDR | Vem da calibração HDR do Windows | O protocolo não leva o pico de brilho do iPhone para o PC |
| Som | Opus estéreo na qualidade alta | O limite do protocolo |
| Controle emulado | Xbox | O mais aceito pelos jogos da Steam |
| Sair do app | A transmissão espera até 5 minutos; depois reconecta sozinha | O jogo continua aberto no PC |
| Instalação | AltStore Classic | O SideStore depende do LocalDevVPN, que saiu da App Store em dezembro de 2026 |

## Como o código está organizado

- `VoidLink/Console/ConsoleHome.swift`: ajustes travados e a lógica de achar o PC, parear, abrir e reconectar.
- `VoidLink/Console/ConsoleViews.swift`: todas as telas em português.
- `MainFrameViewController.m`, bloco Console: a ponte entre as telas novas e o motor.
- `StreamFrameViewController.m`: menu, erros e fim da transmissão passam para o `ConsoleHome`.
- As telas originais, com VNC e RDP, continuam no código, mas ficam cobertas e sem acesso.
- O projeto e o alvo do Xcode ainda se chamam `VoidLink`, como na base.

**Lançar versão:** subir o número no arquivo `VERSAO` e enviar para `main`. O GitHub compila e publica o `Console.ipa`.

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

### Etapa 2: App do PC (0.2.0)

- [ ] Instalar e configurar o Vibepollo sozinho, em repositório privado próprio
- [ ] Parear com o iPhone por QR code
- [ ] Conferir se está tudo certo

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
