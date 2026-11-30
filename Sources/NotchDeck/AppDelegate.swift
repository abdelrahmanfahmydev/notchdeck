import AppKit
import NotchDeckCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: NotchPanelController?
    private var metrics: MetricsService?
    private var media: MediaService?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let store = StateStore(url: StateStore.defaultURL())
        let model = AppModel(store: store)
        let controller = NotchPanelController(model: model)
        self.controller = controller
        let environment = ProcessInfo.processInfo.environment
        if environment["NOTCHDECK_START_EXPANDED"] == "1" {
            model.setExpanded(true)
        }
        controller.show()
        if environment["NOTCHDECK_REGULAR"] == "1" {
            // Test mode only: the UI driver reads the frontmost app's accessibility tree,
            // and the non-activating panel never makes the app frontmost on its own.
            NSApp.activate(ignoringOtherApps: true)
        }
        if let readyFile = environment["NOTCHDECK_READY_FILE"], !readyFile.isEmpty {
            FileManager.default.createFile(atPath: readyFile, contents: Data())
        }

        let metrics = MetricsService()
        self.metrics = metrics
        let debug = environment["NOTCHDECK_DEBUG"] == "1"
        var delivered = 0
        metrics.start(interval: model.state.sampleInterval) { snapshot in
            DispatchQueue.main.async {
                model.apply(snapshot: snapshot)
                delivered += 1
                if debug {
                    FileHandle.standardError.write(Data("sample \(delivered) cpu=\(snapshot.cpu.busy) activation=\(NSApp.activationPolicy().rawValue)\n".utf8))
                }
            }
        }

        let media = MediaService()
        self.media = media
        controller.mediaService = media
        media.start { playing in
            DispatchQueue.main.async { model.apply(nowPlaying: playing) }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        metrics?.stop()
        media?.stop()
        controller?.model.flush()
    }
}
