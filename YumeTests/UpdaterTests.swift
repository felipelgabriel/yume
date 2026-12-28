import Sparkle
import SwiftUI
import XCTest
@testable import Yume

@MainActor
final class UpdaterTests: XCTestCase {
    func testReleaseNotes() {
        let r = Release(version: "0.4", text: "## Novidades\n\n- Um\n* Dois\r\n  Três  \n")
        XCTAssertEqual(r.notes, ["Um", "Dois", "Três"])
        XCTAssertEqual(Release(version: "0.4", text: nil).notes, [])
    }

    func testConfiguration() throws {
        let info = try XCTUnwrap(Bundle.main.infoDictionary)
        XCTAssertEqual(info["SUFeedURL"] as? String, "https://github.com/felipelgabriel/yume/releases/latest/download/appcast.xml")
        XCTAssertEqual(Data(base64Encoded: try XCTUnwrap(info["SUPublicEDKey"] as? String))?.count, 32)
        XCTAssertEqual(info["SUEnableInstallerLauncherService"] as? Bool, true)
    }

    func testPhases() {
        let u = Updater()
        var cancelled = false
        u.showUserInitiatedUpdateCheck { cancelled = true }
        XCTAssertEqual(u.phase, .checking)
        u.cancel(); XCTAssertTrue(cancelled)
        // Falha continua na tela depois que o Sparkle encerra a sessão.
        u.showUpdaterError(NSError(domain: SUSparkleErrorDomain, code: 3001)) {}
        u.dismissUpdateInstallation()
        guard case .failed(let why) = u.phase else { return XCTFail() }
        XCTAssertTrue(why.contains("segurança") || why.contains("security"))
        u.showDownloadInitiated {}
        XCTAssertEqual(u.phase, .downloading(nil))
        u.showDownloadDidReceiveExpectedContentLength(100)
        u.showDownloadDidReceiveData(ofLength: 40); u.showDownloadDidReceiveData(ofLength: 10)
        XCTAssertEqual(u.phase, .downloading(0.5))
        u.dismissUpdateInstallation()
        XCTAssertEqual(u.phase, .idle)
        var choice: SPUUserUpdateChoice?
        u.showReady { choice = $0 }
        XCTAssertEqual(choice, .install)
        XCTAssertTrue(Updater.explain(NSError(domain: SUSparkleErrorDomain, code: 2001, userInfo: [NSUnderlyingErrorKey: URLError(.notConnectedToInternet)])).contains("internet"))
    }

    func testAppearance() throws {
        let u = Updater()
        for (name, setup) in [("17-atualizacao", {}), ("18-atualizacao-nova", { u.preview(.available, Release(version: "0.4", text: "- Exemplo de novidade desta versão\n- Outra correção")) }),
                              ("19-atualizacao-baixando", { u.preview(.downloading(0.6), Release(version: "0.4", text: nil)) })] as [(String, () -> Void)] {
            setup()
            let host = NSHostingView(rootView: UpdateSettings(updater: u).formStyle(.grouped).frame(width: 480, height: 330).tint(Color.yumeCrimson))
            let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 330), styleMask: [.titled], backing: .buffered, defer: false)
            win.isReleasedWhenClosed = false
            win.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: .now + 0.3)
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            let a = XCTAttachment(data: try XCTUnwrap(rep.representation(using: .png, properties: [:])), uniformTypeIdentifier: "public.png")
            a.name = name; a.lifetime = .keepAlways; add(a)
        }
    }
}
