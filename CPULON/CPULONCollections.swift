import UIKit

// MARK: - CPULON Wave 2
//
// Tab groups, sessions and page notes. All Codable, all persisted in
// UserDefaults through CPULONStore (kept in ViewController.swift).

// MARK: - Models

struct CPULONTabGroup: Codable, Equatable {
    var id: String
    var name: String
    var colorHex: String

    /// Colors cycled through when a new group is created.
    static let presetColors: [String] = [
        "#3b82f6", "#ef4444", "#22c55e", "#f59e0b", "#a855f7", "#ec4899",
    ]
}

struct CPULONSession: Codable, Equatable {
    var id: String
    var name: String
    var date: Date
    var urls: [String]
    var titles: [String]
}

struct CPULONNote: Codable, Equatable {
    var id: String
    var url: String
    var title: String
    var text: String
    var date: Date
}

// MARK: - Store (groups / sessions / notes)

extension CPULONStore {
    var tabGroups: [CPULONTabGroup] {
        get { cpulonLoad(key: "cpulon.groups.v1") }
        set { cpulonSave(value: newValue, key: "cpulon.groups.v1") }
    }

    var sessions: [CPULONSession] {
        get { cpulonLoad(key: "cpulon.sessions.v1") }
        set { cpulonSave(value: newValue, key: "cpulon.sessions.v1") }
    }

    var notes: [CPULONNote] {
        get { cpulonLoad(key: "cpulon.notes.v1") }
        set { cpulonSave(value: newValue, key: "cpulon.notes.v1") }
    }

    func note(for url: String) -> CPULONNote? {
        notes.first(where: { $0.url == url })
    }

    /// Saves the note for a page, or deletes it when the text is empty.
    func upsertNote(url: String, title: String, text: String) {
        var current = notes
        if text.isEmpty {
            current.removeAll(where: { $0.url == url })
        } else if let index = current.firstIndex(where: { $0.url == url }) {
            current[index].text = text
            current[index].title = title
            current[index].date = Date()
        } else {
            current.insert(
                CPULONNote(id: UUID().uuidString, url: url, title: title, text: text, date: Date()),
                at: 0)
        }
        notes = current
    }

    func removeNote(id: String) {
        notes = notes.filter { $0.id != id }
    }

    func saveSession(name: String, tabs: [(title: String, url: String)]) {
        var current = sessions
        let session = CPULONSession(
            id: UUID().uuidString,
            name: name,
            date: Date(),
            urls: tabs.map { $0.url },
            titles: tabs.map { $0.title })
        current.insert(session, at: 0)
        sessions = current
    }

    func removeSession(id: String) {
        sessions = sessions.filter { $0.id != id }
    }
}

private func cpulonLoad<T: Decodable>(key: String) -> [T] {
    guard let data = UserDefaults.standard.data(forKey: key),
          let value = try? JSONDecoder().decode([T].self, from: data) else { return [] }
    return value
}

private func cpulonSave<T: Encodable>(value: [T], key: String) {
    if let data = try? JSONEncoder().encode(value) {
        UserDefaults.standard.set(data, forKey: key)
    }
}

// MARK: - Color from hex

extension UIColor {
    /// Parses "#RRGGBB" (the "#" is optional). Returns nil for bad input.
    convenience init?(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else { return nil }
        let red = CGFloat((value >> 16) & 0xFF) / 255.0
        let green = CGFloat((value >> 8) & 0xFF) / 255.0
        let blue = CGFloat(value & 0xFF) / 255.0
        self.init(red: red, green: green, blue: blue, alpha: 1.0)
    }
}
