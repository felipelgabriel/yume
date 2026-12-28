import SwiftUI

struct UpdateSettings: View {
    @Bindable var updater: Updater

    var body: some View {
        Form {
            Section {
                status
                if let release = updater.release, !release.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Novidades").font(.subheadline.weight(.semibold))
                        ForEach(Array(release.notes.enumerated()), id: \.offset) { Text("• \($1)").foregroundStyle(.secondary) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            Section {
                Toggle("Buscar atualizações automaticamente", isOn: $updater.checksAutomatically)
                Toggle("Baixar e instalar sozinho", isOn: $updater.installsAutomatically)
                    .disabled(!updater.checksAutomatically)
            } footer: {
                Text("Com a instalação automática, a versão nova entra quando você fecha o Yume.").foregroundStyle(.secondary)
            }
        }
    }

    private var status: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                switch updater.phase {
                case .downloading(let part): ProgressView(value: part)
                case .preparing(let part): ProgressView(value: part)
                default: EmptyView()
                }
            }
            Spacer(minLength: 0)
            switch updater.phase {
            case .available:
                Button("Depois") { updater.later() }
                Button("Atualizar") { updater.install() }.buttonStyle(.borderedProminent)
            case .downloading: Button("Cancelar") { updater.cancel() }
            case .checking, .preparing, .installing: ProgressView().controlSize(.small)
            case .idle, .upToDate, .failed: Button("Buscar agora") { updater.check() }
            }
        }
        .padding(.vertical, 4)
    }

    private var version: String { updater.release?.version ?? "" }

    private var title: String {
        switch updater.phase {
        case .idle: "Yume \(Updater.current)"
        case .checking: String(localized: "Buscando atualizações…")
        case .upToDate: String(localized: "O Yume está atualizado")
        case .available: String(localized: "Yume \(version) disponível")
        case .downloading: String(localized: "Baixando o Yume \(version)…")
        case .preparing: String(localized: "Preparando a instalação…")
        case .installing: String(localized: "Instalando…")
        case .failed: String(localized: "Não deu para atualizar")
        }
    }

    private var detail: String {
        switch updater.phase {
        case .idle:
            if let date = updater.lastCheck { String(localized: "Última busca: \(date.formatted(date: .abbreviated, time: .shortened))") } else { String(localized: "Nenhuma busca feita ainda") }
        case .checking, .upToDate: String(localized: "Versão \(Updater.current)")
        case .available: String(localized: "Você usa a \(Updater.current). A música para e o app reabre sozinho.")
        case .downloading, .preparing, .installing: String(localized: "O Yume reabre sozinho ao terminar.")
        case .failed(let reason): reason
        }
    }
}
