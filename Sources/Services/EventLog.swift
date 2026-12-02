import Foundation
import Observation

/// The measurement output. Every line is timestamped `key=value` text (see `LogFormat`), kept in
/// memory for the Log tab and appended to `Documents/<slug>-events.log` so it survives relaunches
/// and can be exported with ShareLink. The file is only ever appended to; "Clear" in the UI clears
/// the in-memory view and writes a marker line.
@MainActor
@Observable
final class EventLog {

    private(set) var entries: [LogEntry] = []

    /// Scene phase appended to every line as `scene=...` so background behaviour is greppable.
    var scene: AppScenePhase = .unknown

    let fileURL: URL

    @ObservationIgnored private var fileHandle: FileHandle?
    @ObservationIgnored private var nextID = 0
    @ObservationIgnored private let maxInMemory = 5_000

    init(fileName: String = "\(AppConfig.fileSlug)-events.log") {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = documents.appendingPathComponent(fileName)
        openFile()
    }

    /// Main logging entry point.
    ///
    ///     log.log(.player, "state", ["state": "paused", "video": id])
    func log(_ category: LogCategory, _ event: String, _ fields: KeyValuePairs<String, String> = [:]) {
        log(category, event, fields: fields.map { LogField(key: $0.key, value: $0.value) })
    }

    func log(_ category: LogCategory, _ event: String, fields: [LogField]) {
        let now = Date()
        let line = LogFormat.line(
            date: now,
            uptime: ProcessInfo.processInfo.systemUptime,
            category: category,
            event: event,
            fields: fields + [LogField(key: "scene", value: scene.rawValue)]
        )
        nextID += 1
        entries.append(LogEntry(id: nextID, date: now, line: line))
        if entries.count > maxInMemory {
            entries.removeFirst(entries.count - maxInMemory)
        }
        write(line)
        #if DEBUG
        print(line)
        #endif
    }

    /// Clears the on-screen list. The file keeps everything (a marker line is written).
    func clearInMemory() {
        entries.removeAll()
        log(.app, "log_view_cleared")
    }

    // MARK: File

    private func openFile() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: fileURL.path) {
            fm.createFile(atPath: fileURL.path, contents: nil)
        }
        do {
            let handle = try FileHandle(forWritingTo: fileURL)
            try handle.seekToEnd()
            fileHandle = handle
        } catch {
            fileHandle = nil
            print("EventLog: cannot open \(fileURL.path): \(error)")
        }
    }

    private func write(_ line: String) {
        guard let fileHandle, let data = (line + "\n").data(using: .utf8) else { return }
        do {
            try fileHandle.write(contentsOf: data)
        } catch {
            print("EventLog: write failed: \(error)")
        }
    }
}
