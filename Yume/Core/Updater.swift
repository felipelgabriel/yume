import Foundation
import Sparkle

/// Uma versão publicada no GitHub.
struct Release: Equatable {
    var version: String
    var notes: [String]

    init(version: String, text: String?) {
        self.version = version
        notes = (text ?? "").split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
            .map { $0.hasPrefix("- ") || $0.hasPrefix("* ") ? String($0.dropFirst(2)) : $0 }
    }
}

/// Busca, baixa e instala versões novas. O Sparkle confere a assinatura e troca o app; aqui fica só o que aparece nos Ajustes.
@MainActor @Observable
final class Updater: NSObject {
    enum Phase: Equatable {
        case idle, checking, upToDate, available
        /// Parte já baixada, de 0 a 1. Nulo enquanto o tamanho não é conhecido.
        case downloading(Double?)
        case preparing(Double)
        case installing
        case failed(String)
    }

    static let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    private(set) var phase = Phase.idle
    private(set) var release: Release?
    private(set) var lastCheck: Date?
    var tab = SettingsTab.appearance
    var hasNews: Bool { phase == .available }

    var checksAutomatically = true {
        didSet { if checksAutomatically != oldValue { sparkle?.automaticallyChecksForUpdates = checksAutomatically } }
    }
    var installsAutomatically = false {
        didSet { if installsAutomatically != oldValue { sparkle?.automaticallyDownloadsUpdates = installsAutomatically } }
    }

    @ObservationIgnored private var sparkle: SPUUpdater?
    @ObservationIgnored private var choose: ((SPUUserUpdateChoice) -> Void)?
    @ObservationIgnored private var stop: (() -> Void)?
    @ObservationIgnored private var expected: UInt64 = 0
    @ObservationIgnored private var received: UInt64 = 0

    func start() {
        guard sparkle == nil else { return }
        let s = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: nil)
        do { try s.start() } catch { return phase = .failed(Self.explain(error)) }
        sparkle = s
        checksAutomatically = s.automaticallyChecksForUpdates
        installsAutomatically = s.automaticallyDownloadsUpdates
        lastCheck = s.lastUpdateCheckDate
        #if UPDATE_DRILL
        check()
        #endif
    }

    func check() {
        guard let sparkle, sparkle.canCheckForUpdates else { return }
        sparkle.checkForUpdates()
    }

    func install() { answer(.install) }
    func later() { answer(.dismiss); phase = .idle; release = nil }
    func cancel() { stop?(); stop = nil }

    #if DEBUG
    func preview(_ phase: Phase, _ release: Release?) { (self.phase, self.release) = (phase, release) }
    #endif

    private func answer(_ choice: SPUUserUpdateChoice) {
        let reply = choose
        choose = nil
        reply?(choice)
    }

    static func explain(_ error: Error) -> String {
        let e = error as NSError
        let network = ([e] + e.underlyingErrors.map { $0 as NSError }).contains { $0.domain == NSURLErrorDomain }
        if network { return String(localized: "Não consegui falar com o GitHub. Confira a internet e tente de novo.") }
        guard e.domain == SUSparkleErrorDomain else { return e.localizedDescription }
        switch e.code {
        case 1000, 1002, 1004, 2001: return String(localized: "A versão nova não pôde ser baixada do GitHub. Tente de novo mais tarde.")
        case 1003: return String(localized: "Mova o Yume para a pasta Aplicativos e abra por lá para poder atualizar.")
        case 3000, 3001, 3002: return String(localized: "O arquivo baixado não passou na conferência de segurança e não foi instalado.")
        case 4012: return String(localized: "Sem permissão para trocar o app na pasta em que ele está.")
        default: return e.localizedDescription
        }
    }
}

extension Updater: SPUUserDriver {
    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: true, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        stop = cancellation
        release = nil
        phase = .checking
    }

    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        lastCheck = .now
        release = Release(version: item.displayVersionString, text: item.itemDescription)
        choose = reply
        phase = .available
        tab = .updates
        #if UPDATE_DRILL
        install()
        #endif
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        lastCheck = .now
        switch ((error as NSError).userInfo[SPUNoUpdateFoundReasonKey] as? NSNumber)?.int32Value {
        case SPUNoUpdateFoundReason.systemIsTooOld.rawValue: phase = .failed(String(localized: "Há uma versão nova, mas ela precisa de um macOS mais recente."))
        default: phase = .upToDate
        }
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        #if UPDATE_DRILL
        NSLog("DRILL erro %@", "\(error)")
        #endif
        phase = .failed(Self.explain(error))
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        stop = cancellation
        (expected, received) = (0, 0)
        phase = .downloading(nil)
    }

    func showDownloadDidReceiveExpectedContentLength(_ length: UInt64) { expected = length }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        received += length
        phase = .downloading(expected > 0 ? min(1, Double(received) / Double(expected)) : nil)
    }

    func showDownloadDidStartExtractingUpdate() { stop = nil; phase = .preparing(0) }
    func showExtractionReceivedProgress(_ progress: Double) { phase = .preparing(min(1, max(0, progress))) }

    // A pessoa já aceitou em "Atualizar": segue direto.
    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        phase = .installing
        reply(.install)
    }

    func showInstallingUpdate(withApplicationTerminated terminated: Bool, retryTerminatingApplication retry: @escaping () -> Void) { phase = .installing }
    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) { acknowledgement() }
    func showUpdateInFocus() { tab = .updates }

    /// O Sparkle encerrou a sessão. O resultado de uma busca continua na tela.
    func dismissUpdateInstallation() {
        (choose, stop) = (nil, nil)
        switch phase {
        case .upToDate, .failed: break
        default: phase = .idle; release = nil
        }
    }
}
