//
//  ConsoleHome.swift
//  Console
//
//  Cérebro do app: guarda os ajustes travados, acha o PC, pareia e abre o
//  Big Picture sozinho. O motor de transmissão continua sendo o do Moonbeam.
//  Este arquivo não importa SwiftUI de propósito: os nomes State, App e
//  Settings do motor entram em conflito com os do SwiftUI.
//

#if os(iOS)
import UIKit
import Combine
import GameController

struct ConsolePC: Identifiable, Equatable {
    let id: String
    let name: String
}

enum ConsolePhase: Equatable {
    case searching
    case choosing
    case pairing(pin: String)
    case connecting
    case idle
    case failed(title: String, message: String)
}

/// Os únicos ajustes que aparecem para a pessoa.
enum ConsoleResolution: Int, CaseIterable, Identifiable {
    case full, wide, light

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .full: return "Tela cheia"
        case .wide: return "16:9"
        case .light: return "Leve"
        }
    }

    /// Tamanho em pixels, sempre par, com o iPhone deitado.
    /// No iPhone 18 Pro Max: 2868 x 1320, 2346 x 1320 e 1920 x 1080.
    var size: (width: Int, height: Int) {
        let native = UIScreen.main.nativeBounds.size
        let long = Int(max(native.width, native.height)) & ~1
        let short = Int(min(native.width, native.height)) & ~1
        switch self {
        case .full: return (long, short)
        case .wide: return ((short * 16 / 9) & ~1, short)
        case .light: return (1920, 1080)
        }
    }

    var detail: String { "\(size.width) × \(size.height)" }
}

@objcMembers
final class ConsoleHome: NSObject, ObservableObject {
    static let shared = ConsoleHome()

    private enum Key {
        static let hostID = "console.hostID"
        static let resolution = "console.resolution"
        static let fps = "console.fps"
    }

    @nonobjc @Published private(set) var phase = ConsolePhase.searching
    @nonobjc @Published private(set) var pcs: [ConsolePC] = []
    /// A busca está demorando: oferece digitar o endereço.
    @nonobjc @Published private(set) var searchIsSlow = false
    @nonobjc @Published var resolution: ConsoleResolution {
        didSet { defaults.set(resolution.rawValue, forKey: Key.resolution) }
    }
    @nonobjc @Published var fps: Int {
        didSet { defaults.set(fps, forKey: Key.fps) }
    }

    private let defaults = UserDefaults.standard
    private weak var mainFrame: MainFrameViewController?
    private weak var overlay: UIView?
    private var timer: Timer?
    /// Muda a cada tentativa, para respostas atrasadas serem ignoradas.
    private var attempt = 0
    private var startedAt = Date()
    private var launching = false
    private var streaming = false
    private var quitting = false
    private var startAfterQuit = false
    private var forceAppRefresh = false
    private var wasInBackground = false
    private var returnedAt = Date.distantPast
    private var lastStall = Date.distantPast
    private var controllerButtonWasDown = false

    private override init() {
        resolution = ConsoleResolution(rawValue: UserDefaults.standard.integer(forKey: Key.resolution)) ?? .full
        let savedFPS = UserDefaults.standard.integer(forKey: Key.fps)
        fps = savedFPS == 60 ? 60 : 120
        super.init()
    }

    var hasPC: Bool { defaults.string(forKey: Key.hostID) != nil }

    // MARK: Ajustes travados

    /// Chamado ao abrir o app, antes de qualquer tela.
    static func prepare() {
        let defaults = UserDefaults.standard
        // Avisos e dicas em inglês da base, que não fazem sentido aqui.
        for key in ["needPopupAboutView20260215", "hasStreamedBefore", "hasConnectedHardwareKeyboardOrMouse",
                    "isFirstOpeningNewToolbox6", "isFirstConnectingGamepad20260730", "isFirstConnectingG8PlusMFi",
                    "isFirstSettingHighBitrate123", "MBDisplayRotationDefaultApplied",
                    "MBFloatingKeyboardButtonDefaultApplied"] {
            defaults.set(true, forKey: key)
        }
        defaults.set(false, forKey: "matchAppIconToTheme")
        shared.applySettings()
    }

    func applySettings() {
        let data = DataManager()
        guard let settings = data.retrieveSettings() else { return }
        let size = resolution.size
        settings.width = NSNumber(value: size.width)
        settings.height = NSNumber(value: size.height)
        settings.framerate = NSNumber(value: fps)
        // Acima de 15 Mbps o som também vai na qualidade alta do Opus.
        settings.bitrate = NSNumber(value: 150_000)
        // AV1 primeiro; o motor cai para HEVC sozinho se o PC ou o iPhone não aceitar.
        settings.preferredCodec = Int32(TemporarySettingsCodecPreference.av1.rawValue)
        settings.enableHdr = true
        settings.enableYUV444 = false
        settings.audioConfig = NSNumber(value: AudioConfig.stereo.rawValue)
        settings.playAudioOnPC = false
        settings.optimizeGames = true
        settings.multiController = true
        settings.enablePIP = false
        settings.unlockDisplayOrientation = false
        settings.floatingKeyboardButton = false
        settings.enableControllerNavigation = false
        settings.onscreenControls = 0
        settings.statsOverlayEnabled = false
        settings.statsOverlayLevel = NSNumber(value: StatsOverlayLevel.detailed.rawValue)
        settings.graphOpacity = 80
        // Fora do app por até 5 minutos, a transmissão continua de onde estava.
        settings.backgroundSessionTimer = 5
        data.saveData()
    }

    // MARK: Tela

    func install(in root: UIViewController, mainFrame: MainFrameViewController) {
        self.mainFrame = mainFrame
        let home = ConsoleViews.makeHome(self)
        root.addChild(home)
        home.view.frame = root.view.bounds
        home.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        home.view.backgroundColor = .black
        root.view.addSubview(home.view)
        home.didMove(toParent: root)
        overlay = home.view

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(enteredBackground),
                           name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(becameActive),
                           name: UIApplication.didBecomeActiveNotification, object: nil)
#if DEBUG
        if let screen = defaults.string(forKey: "tela") {
            showSample(screen, in: home)
            return
        }
#endif
        start()
    }

#if DEBUG
    /// Só para as fotos do simulador: abre com "-tela nome".
    private func showSample(_ screen: String, in home: UIViewController) {
        switch screen {
        case "escolher":
            pcs = [ConsolePC(id: "a", name: "PC-DA-SALA"), ConsolePC(id: "b", name: "NOTEBOOK")]
            phase = .choosing
        case "codigo": phase = .pairing(pin: "4821")
        case "abrindo": phase = .connecting
        case "erro":
            phase = .failed(title: "Não achei o seu PC",
                            message: "Confira se ele está ligado, com a sessão do Windows aberta e na mesma rede do iPhone. O Vibepollo também precisa estar rodando.")
        case "menu":
            phase = .idle
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                home.present(ConsoleViews.makeMenu(self, stream: StreamFrameViewController()), animated: false)
            }
        case "ajustes":
            phase = .idle
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                home.present(ConsoleViews.makeSettings(self), animated: false)
            }
        default: phase = .idle
        }
    }
#endif

    private func setOverlayVisible(_ visible: Bool) {
        guard let overlay = overlay else { return }
        if visible {
            overlay.layer.removeAllAnimations()
            overlay.isHidden = false
            overlay.alpha = 1
        } else {
            UIView.animate(withDuration: 0.35, animations: { overlay.alpha = 0 }) { finished in
                if finished { overlay.isHidden = true }
            }
        }
    }

    // MARK: Conexão automática

    func start() {
        guard !streaming else { return }
        if quitting {
            startAfterQuit = true
            phase = .connecting
            return
        }
        beginAttempt()
        phase = hasPC ? .connecting : .searching
        mainFrame?.consoleStartDiscovery()
        startTimer()
    }

    private func beginAttempt() {
        attempt += 1
        launching = false
        startedAt = Date()
        searchIsSlow = false
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.tick() }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard let mainFrame = mainFrame, !streaming else { return }
        checkControllerButton()
        let elapsed = Date().timeIntervalSince(startedAt)
        switch phase {
        case .searching, .choosing:
            let found = mainFrame.consoleHosts().filter { mainFrame.consoleHostIsOnline($0) }
                .map { ConsolePC(id: $0.uuid, name: $0.name) }
            if found != pcs { pcs = found }
            if found.isEmpty {
                if phase != .searching { phase = .searching }
                if elapsed > 12, !searchIsSlow { searchIsSlow = true }
            } else if phase != .choosing {
                phase = .choosing
            }
        case .connecting:
            guard !launching, !quitting, mainFrame.viewIfLoaded?.window != nil, !mainFrame.isStreaming() else { return }
            guard let id = defaults.string(forKey: Key.hostID),
                  let host = mainFrame.consoleHosts().first(where: { $0.uuid == id }) else {
                if elapsed > 3 { forgetPC() }
                return
            }
            if mainFrame.consoleHostIsOnline(host) {
                if mainFrame.consoleHostIsPaired(host) {
                    openBigPicture(on: host)
                } else {
                    pair(host)
                }
            } else if elapsed > 15 {
                fail("Não achei o seu PC",
                     "Confira se ele está ligado, com a sessão do Windows aberta e na mesma rede do iPhone. O Vibepollo também precisa estar rodando.")
            }
        case .pairing, .idle, .failed:
            break
        }
    }

    /// Com o controle na mão, o botão A vale como o botão principal da tela.
    private func checkControllerButton() {
        let down = GCController.controllers().contains { $0.extendedGamepad?.buttonA.isPressed == true }
        defer { controllerButtonWasDown = down }
        guard down, !controllerButtonWasDown else { return }
        switch phase {
        case .idle, .failed: start()
        default: break
        }
    }

    private func openBigPicture(on host: TemporaryHost) {
        guard let mainFrame = mainFrame else { return }
        launching = true
        let token = attempt
        if !forceAppRefresh, let app = bigPicture(in: host) {
            launch(app, on: host, token: token)
            return
        }
        mainFrame.consoleRefreshApps(for: host) { [weak self] success in
            guard let self = self, self.attempt == token else { return }
            guard success else {
                self.fail("O PC não respondeu", "Reinicie o Vibepollo no PC e tente de novo.")
                return
            }
            self.forceAppRefresh = false
            guard let app = self.bigPicture(in: host) else {
                self.fail("Falta o Big Picture no Vibepollo",
                          "Na página do Vibepollo, em Applications, precisa existir o app “Steam Big Picture”.")
                return
            }
            self.launch(app, on: host, token: token)
        }
    }

    private func bigPicture(in host: TemporaryHost) -> TemporaryApp? {
        let apps = (host.appList as? Set<TemporaryApp>) ?? []
        return apps.first { $0.name?.localizedCaseInsensitiveContains("big picture") == true }
    }

    private func launch(_ app: TemporaryApp, on host: TemporaryHost, token: Int) {
        guard let mainFrame = mainFrame else { return }
        // Pergunta ao PC o que está aberto agora: se já for o Big Picture, volta
        // para ele de onde parou; se for outro app, fecha antes.
        mainFrame.queryDeeplinkHost(host) { [weak self] success, busy, runningID in
            guard let self = self, self.attempt == token, let mainFrame = self.mainFrame else { return }
            guard success else {
                self.fail("O PC não respondeu", "Reinicie o Vibepollo no PC e tente de novo.")
                return
            }
            let begin = {
                self.stopTimer()
                self.streaming = true
                self.applySettings()
                mainFrame.launch(app)
            }
            guard busy, runningID != app.id else {
                begin()
                return
            }
            mainFrame.consoleQuitApp(app) { [weak self] quit in
                guard let self = self, self.attempt == token else { return }
                if quit {
                    begin()
                } else {
                    self.fail("O PC está ocupado", "Outro aparelho está usando a transmissão. Encerre por lá e tente de novo.")
                }
            }
        }
    }

    private func fail(_ title: String, _ message: String) {
        attempt += 1
        launching = false
        phase = .failed(title: title, message: message)
        startTimer()
    }

    // MARK: Primeira vez

    func choose(_ id: String) {
        guard let host = mainFrame?.consoleHosts().first(where: { $0.uuid == id }) else { return }
        defaults.set(id, forKey: Key.hostID)
        beginAttempt()
        if mainFrame?.consoleHostIsPaired(host) == true {
            phase = .connecting
        } else {
            pair(host)
        }
    }

    private func pair(_ host: TemporaryHost) {
        launching = true
        phase = .connecting
        mainFrame?.consolePairHost(host)
    }

    func pairingStarted(_ pin: String) {
        phase = .pairing(pin: pin)
    }

    func pairingFinished(_ success: Bool) {
        // A pessoa pode ter cancelado enquanto o PC ainda respondia.
        guard launching else { return }
        launching = false
        if success {
            forceAppRefresh = true
            beginAttempt()
            phase = .connecting
            startTimer()
        } else {
            fail("O pareamento não deu certo", "Confira se o código digitado no Vibepollo é o mesmo que aparece aqui.")
        }
    }

    func addPC(address: String) {
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { return }
        beginAttempt()
        launching = true
        phase = .connecting
        let token = attempt
        mainFrame?.consoleAddHost(address) { [weak self] id in
            guard let self = self, self.attempt == token else { return }
            self.launching = false
            if let id = id {
                self.choose(id)
            } else {
                self.fail("Nenhum PC nesse endereço", "Confira o número e se o Vibepollo está aberto no PC.")
            }
        }
    }

    /// Esquece o PC escolhido e volta para a busca.
    func forgetPC() {
        defaults.removeObject(forKey: Key.hostID)
        mainFrame?.consoleCancelPairing()
        start()
    }

    // MARK: Durante a transmissão

    /// Primeira imagem na tela: tira a abertura da frente.
    func streamShown() {
        setOverlayVisible(false)
    }

    func streamEnded() {
        guard streaming else { return }
        streaming = false
        launching = false
        attempt += 1
        phase = .idle
        setOverlayVisible(true)
        startTimer()
    }

    func streamFailed(_ title: String, message: String) {
        streamEnded()
        // Voltou de outro app e a conexão tinha caído: reconecta sem perguntar.
        if Date().timeIntervalSince(returnedAt) < 20 {
            returnedAt = .distantPast
            restart(after: 3)
            return
        }
        forceAppRefresh = true
        fail(title, message)
    }

    func streamFailed(code: Int) {
        let wide = "Tente de novo. Se continuar, reinicie o Vibepollo no PC."
        switch Int32(code) {
        case ML_ERROR_NO_VIDEO_TRAFFIC:
            streamFailed("A imagem não chegou", message: "O PC respondeu, mas o vídeo não veio. O firewall do Windows pode estar bloqueando o Vibepollo.")
        case ML_ERROR_NO_VIDEO_FRAME:
            streamFailed("A rede não aguentou", message: "Chegue mais perto do roteador ou escolha a resolução Leve nos ajustes.")
        case ML_ERROR_FRAME_CONVERSION:
            streamFailed("O PC não conseguiu gerar o vídeo", message: "Desligue e ligue o HDR do Windows e tente de novo.")
        case ML_ERROR_UNEXPECTED_EARLY_TERMINATION, ML_ERROR_PROTECTED_CONTENT:
            streamFailed("O PC encerrou a transmissão", message: wide)
        default:
            streamFailed("A conexão caiu", message: "\(wide) Código \(code).")
        }
    }

    /// O vídeo parou de chegar. Reconecta uma vez; se repetir logo, avisa.
    func streamStalled() {
        let repeated = Date().timeIntervalSince(lastStall) < 120
        lastStall = Date()
        if repeated {
            streamFailed("O PC parou de enviar imagem", message: "Veja se ele não travou ou entrou em suspensão e tente de novo.")
        } else {
            streamEnded()
            restart(after: 3)
        }
    }

    /// Reconectar na mesma hora costuma falhar no PC, por isso a pausa.
    private func restart(after seconds: Double) {
        attempt += 1
        phase = .connecting
        stopTimer()
        let token = attempt
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self = self, self.attempt == token else { return }
            self.start()
        }
    }

    @objc(showMenuOver:)
    func showMenu(over stream: StreamFrameViewController) {
        guard stream.presentedViewController == nil else { return }
        stream.present(ConsoleViews.makeMenu(self, stream: stream), animated: true)
    }

    /// Encerrar: fecha o Big Picture no PC, e o monitor volta ao normal.
    @nonobjc func end(_ stream: StreamFrameViewController) {
        quitting = true
        stream.returnToMainFrame()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let mainFrame = self?.mainFrame else { return }
            mainFrame.consoleQuitLaunchedApp { [weak self] _ in
                guard let self = self else { return }
                self.quitting = false
                if self.startAfterQuit {
                    self.startAfterQuit = false
                    self.start()
                }
            }
        }
    }

    /// Resolução e quadros só mudam numa conexão nova.
    @nonobjc func reconnect(_ stream: StreamFrameViewController) {
        stream.returnToMainFrame()
        restart(after: 3)
    }

    // MARK: Sair e voltar

    @objc private func enteredBackground() {
        wasInBackground = true
    }

    @objc private func becameActive() {
        guard wasInBackground else { return }
        wasInBackground = false
        returnedAt = Date()
        guard !streaming, !launching else { return }
        switch phase {
        case .idle, .failed, .connecting: start()
        case .searching, .choosing, .pairing: break
        }
    }
}
#endif
