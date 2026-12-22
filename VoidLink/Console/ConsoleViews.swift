//
//  ConsoleViews.swift
//  Console
//
//  Telas do app: abertura, primeira vez, erros, ajustes e o menu da transmissão.
//

#if os(iOS)
import SwiftUI
import UIKit

enum ConsoleViews {
    static func makeHome(_ home: ConsoleHome) -> UIViewController {
        ConsoleHostingController(rootView: AnyView(ConsoleHomeView(home: home).modifier(DarkLook())))
    }

#if FOTOS
    static func makeSettings(_ home: ConsoleHome) -> UIViewController {
        ConsoleHostingController(rootView: AnyView(ConsoleSettingsView(home: home)))
    }
#endif

    static func makeMenu(_ home: ConsoleHome, stream: StreamFrameViewController) -> UIViewController {
        let controller = ConsoleHostingController(rootView: AnyView(EmptyView()))
        let close: (@escaping () -> Void) -> Void = { [weak controller] action in
            guard let controller = controller else { return }
            controller.dismiss(animated: true, completion: action)
        }
        controller.rootView = AnyView(
            ConsoleMenuView(home: home, stream: stream, close: close,
                            initialResolution: home.resolution, initialFPS: home.fps)
                .modifier(DarkLook()))
        controller.view.backgroundColor = .clear
        controller.modalPresentationStyle = .overCurrentContext
        controller.modalTransitionStyle = .crossDissolve
        return controller
    }
}

private final class ConsoleHostingController: UIHostingController<AnyView> {
    // O tema claro da base não pode escurecer os textos daqui.
    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
    }

    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
}

private enum Look {
    static let accent = Color(red: 0.36, green: 0.62, blue: 1.0)
    static let panel = Color.white.opacity(0.08)
    static let background = LinearGradient(colors: [Color(red: 0.05, green: 0.07, blue: 0.13), .black],
                                           startPoint: .top, endPoint: .bottom)
}

private struct DarkLook: ViewModifier {
    func body(content: Content) -> some View {
        content.foregroundColor(.white).environment(\.colorScheme, .dark).preferredColorScheme(.dark)
    }
}

private struct MainButton: ButtonStyle {
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundColor(filled ? .black : .white)
            .padding(.horizontal, 28)
            .frame(minHeight: 50)
            .background(Capsule().fill(filled ? Color.white : Look.panel))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: Tela inicial

private struct ConsoleHomeView: View {
    @ObservedObject var home: ConsoleHome
    @SwiftUI.State private var showSettings = false
    @SwiftUI.State private var askAddress = false

    var body: some View {
        ZStack {
            Look.background.ignoresSafeArea()
            content
                .foregroundColor(.white)
                .frame(maxWidth: 560)
                .padding(24)
            if showsGear {
                VStack {
                    HStack {
                        Spacer()
                        Button { showSettings = true } label: {
                            Image(systemName: "gearshape.fill").font(.title2)
                                .foregroundColor(.white.opacity(0.8))
                                .frame(width: 48, height: 48)
                        }
                        .accessibilityLabel("Ajustes")
                    }
                    Spacer()
                }
                .padding(12)
            }
        }
        .sheet(isPresented: $showSettings) { ConsoleSettingsView(home: home) }
        .sheet(isPresented: $askAddress) { ConsoleAddressView(home: home) }
    }

    private var showsGear: Bool {
        switch home.phase {
        case .idle, .failed, .choosing, .searching: return true
        case .pairing, .connecting: return false
        }
    }

    @ViewBuilder private var content: some View {
        switch home.phase {
        case .connecting:
            VStack(spacing: 22) {
                Image(systemName: "gamecontroller.fill").font(.system(size: 64)).foregroundColor(Look.accent)
                ProgressView().tint(.white)
                Text("Abrindo a Steam").foregroundColor(.white.opacity(0.7))
            }
        case .searching:
            VStack(spacing: 18) {
                ProgressView().tint(.white)
                Text("Procurando o seu PC").font(.title2.bold())
                Text(home.searchIsSlow
                     ? "Nada ainda. Confira se o Vibepollo está aberto no PC, se os dois estão na mesma rede e se o app pode usar a Rede Local nos Ajustes do iPhone."
                     : "O PC precisa estar ligado e na mesma rede.")
                    .multilineTextAlignment(.center).foregroundColor(.white.opacity(0.7))
                if home.searchIsSlow {
                    Button("Digitar o endereço") { askAddress = true }.buttonStyle(MainButton(filled: false))
                }
            }
        case .choosing:
            VStack(spacing: 16) {
                Text("Qual é o seu PC?").font(.title2.bold())
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(home.pcs) { pc in
                            Button { home.choose(pc.id) } label: {
                                HStack {
                                    Image(systemName: "desktopcomputer")
                                    Text(pc.name)
                                    Spacer()
                                    Image(systemName: "chevron.right").opacity(0.5)
                                }
                                .font(.headline).foregroundColor(.white).padding(18)
                                .background(RoundedRectangle(cornerRadius: 16).fill(Look.panel))
                            }
                        }
                    }
                }
                .frame(maxHeight: 200)
            }
        case .pairing(let pin):
            VStack(spacing: 14) {
                Text("Digite este código no PC").font(.title3.bold())
                Text(pin).font(.system(size: 72, weight: .bold, design: .monospaced)).foregroundColor(Look.accent)
                Text("No PC, abra o Vibepollo pelo ícone perto do relógio, entre em PIN e digite o código. É só desta vez.")
                    .multilineTextAlignment(.center).foregroundColor(.white.opacity(0.7))
                Button("Cancelar") { home.forgetPC() }.buttonStyle(MainButton(filled: false))
            }
        case .idle:
            VStack(spacing: 22) {
                Image(systemName: "gamecontroller.fill").font(.system(size: 64)).foregroundColor(Look.accent)
                Button("Jogar") { home.start() }.buttonStyle(MainButton())
                Text("Ou aperte A no controle").font(.footnote).foregroundColor(.white.opacity(0.5))
            }
        case .failed(let title, let message):
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 40)).foregroundColor(.orange)
                Text(title).font(.title2.bold()).multilineTextAlignment(.center)
                Text(message).multilineTextAlignment(.center).foregroundColor(.white.opacity(0.7))
                Button("Tentar de novo") { home.start() }.buttonStyle(MainButton())
            }
        }
    }
}

// MARK: Ajustes

private struct QualityPickers: View {
    @ObservedObject var home: ConsoleHome

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Resolução").font(.subheadline).foregroundColor(.white.opacity(0.7))
            Picker("Resolução", selection: $home.resolution) {
                ForEach(ConsoleResolution.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            Text(home.resolution.detail).font(.footnote).foregroundColor(.white.opacity(0.5))
            Text("Quadros por segundo").font(.subheadline).foregroundColor(.white.opacity(0.7)).padding(.top, 8)
            Picker("Quadros por segundo", selection: $home.fps) {
                Text("120").tag(120)
                Text("60").tag(60)
            }
            .pickerStyle(.segmented)
        }
    }
}

private struct ConsoleSettingsView: View {
    @ObservedObject var home: ConsoleHome
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Ajustes").font(.title2.bold())
                    Spacer()
                    Button("Pronto") { dismiss() }.font(.headline)
                }
                QualityPickers(home: home)
                if home.hasPC {
                    Button("Trocar de PC") {
                        dismiss()
                        home.forgetPC()
                    }
                    .foregroundColor(Look.accent)
                }
                Text("Baseado em Moonbeam, VoidLink e Moonlight, com licença GPL v3. O código deste app é público em github.com/Tatakae3197/console-iphone.")
                    .font(.footnote).foregroundColor(.white.opacity(0.5))
            }
            .padding(24)
        }
        .modifier(DarkLook())
    }
}

private struct ConsoleAddressView: View {
    @ObservedObject var home: ConsoleHome
    @Environment(\.dismiss) private var dismiss
    @SwiftUI.State private var address = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Endereço do PC").font(.title2.bold())
            TextField("192.168.0.10", text: $address)
                .keyboardType(.numbersAndPunctuation).disableAutocorrection(true).textInputAutocapitalization(.never)
                .padding(14).background(RoundedRectangle(cornerRadius: 12).fill(Look.panel))
                .onSubmit(connect)
            HStack {
                Button("Cancelar") { dismiss() }.buttonStyle(MainButton(filled: false))
                Button("Conectar", action: connect).buttonStyle(MainButton())
            }
            Spacer()
        }
        .padding(24)
        .modifier(DarkLook())
    }

    private func connect() {
        dismiss()
        home.addPC(address: address)
    }
}

// MARK: Menu durante a transmissão

private struct ConsoleMenuView: View {
    @ObservedObject var home: ConsoleHome
    let stream: StreamFrameViewController
    let close: (@escaping () -> Void) -> Void
    let initialResolution: ConsoleResolution
    let initialFPS: Int

    private var changed: Bool { home.resolution != initialResolution || home.fps != initialFPS }

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea().onTapGesture(perform: resume)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    QualityPickers(home: home)
                    HStack(spacing: 10) {
                        action("Informações", "chart.bar.fill") { stream.toggleConsoleStats() }
                        action("Teclado", "keyboard") { stream.showConsoleKeyboard() }
                        action("Encerrar", "power") { home.end(stream) }
                    }
                    Button(action: resume) {
                        Text(changed ? "Aplicar e voltar" : "Voltar ao jogo").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(MainButton())
                }
                .padding(22)
            }
            .frame(maxWidth: 460, maxHeight: 370)
            .background(RoundedRectangle(cornerRadius: 26).fill(Color(white: 0.11)))
            .padding(12)
        }
    }

    private func action(_ title: String, _ icon: String, _ run: @escaping () -> Void) -> some View {
        Button { close(run) } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title3)
                Text(title).font(.footnote)
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(RoundedRectangle(cornerRadius: 14).fill(Look.panel))
        }
    }

    private func resume() {
        let reconnect = changed
        close { if reconnect { home.reconnect(stream) } }
    }
}
#endif
