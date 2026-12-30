import Foundation
import SwiftUI

/// Единственный источник правды: хранит состояние ученика и записывает его в файл.
@MainActor
final class AppStore: ObservableObject {
    @Published private(set) var study: Study
    @Published var loadProblem: String?
    let library = Library.shared
    private var saveTask: Task<Void, Never>?

    init() {
        var state = StudyState()
        var problem: String?
        if let data = try? Data(contentsOf: Self.fileURL) {
            do { state = try StudyState.decode(data) }
            catch {
                let copy = Self.fileURL.deletingLastPathComponent().appendingPathComponent("state-broken.json")
                try? FileManager.default.removeItem(at: copy)
                try? FileManager.default.copyItem(at: Self.fileURL, to: copy)
                problem = "Не удалось прочитать сохранённый прогресс. Копия файла сохранена, занятия начаты заново."
            }
        }
        study = Study(state: state, words: Library.shared.words)
        loadProblem = problem
    }

    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Daybook", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("state.json")
    }

    var settings: Settings { study.state.settings }

    func update(_ change: (inout Study) -> Void) {
        change(&study)
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 800_000_000)
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    func save() {
        guard let data = try? JSONEncoder().encode(study.state) else { return }
        try? data.write(to: Self.fileURL, options: .atomic)
    }

    func restore(_ state: StudyState) { update { $0.state = state } }

    func binding<T>(_ path: WritableKeyPath<Settings, T>) -> Binding<T> {
        Binding(get: { self.study.state.settings[keyPath: path] },
                set: { v in self.update { $0.state.settings[keyPath: path] = v } })
    }

    // MARK: Резервная копия

    func exportFile() -> URL? {
        save()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Daybook-backup.json")
        guard let data = try? JSONEncoder().encode(study.state) else { return nil }
        do { try data.write(to: url, options: .atomic); return url } catch { return nil }
    }

    func importFile(_ url: URL) throws {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        restore(try StudyState.decode(Data(contentsOf: url)))
    }
}
