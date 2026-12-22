import Foundation
import Combine

/// Session history (extra G): JSON file in Application Support,
/// capped at the most recent 500 sessions.
final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()

    @Published private(set) var records: [SessionRecord] = []

    private let maxRecords = 500
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private init() {
        load()
    }

    func append(_ record: SessionRecord) {
        records.append(record)
        if records.count > maxRecords {
            records.removeFirst(records.count - maxRecords)
        }
        save()
    }

    func clear() {
        records = []
        save()
    }

    var lastSession: SessionRecord? { records.last }

    /// Total kept-awake time for sessions that started since `date`.
    func totalDuration(since date: Date) -> TimeInterval {
        records
            .filter { $0.startedAt >= date }
            .reduce(0) { $0 + $1.duration }
    }

    var totalToday: TimeInterval {
        totalDuration(since: Calendar.current.startOfDay(for: Date()))
    }

    var totalThisWeek: TimeInterval {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .weekOfYear, for: Date())?.start
            ?? cal.startOfDay(for: Date())
        return totalDuration(since: start)
    }

    var totalAllTime: TimeInterval {
        records.reduce(0) { $0 + $1.duration }
    }

    private func load() {
        guard let data = try? Data(contentsOf: AppPaths.historyFile),
              let decoded = try? decoder.decode([SessionRecord].self, from: data)
        else { return }
        records = decoded
    }

    private func save() {
        guard let data = try? encoder.encode(records) else { return }
        try? data.write(to: AppPaths.historyFile, options: .atomic)
    }
}
