import Foundation

/// JARVIS's memory: one short fact per entry, kept on this iPhone only.
struct MemoryItem: Codable, Identifiable, Hashable {
    var id: String
    var text: String
    var date: Date
}

enum MemoryStore {
    private static let key = "jarvis.memory"

    static func all() -> [MemoryItem] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let items = try? JSONDecoder().decode([MemoryItem].self, from: data) else { return [] }
        return items
    }

    static func save(_ items: [MemoryItem]) {
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: key) }
    }

    @discardableResult
    static func add(_ text: String) -> MemoryItem {
        var items = all()
        let item = MemoryItem(id: "m\(Int(Date().timeIntervalSince1970))", text: text, date: Date())
        items.append(item)
        save(items)
        return item
    }

    static func remove(id: String) -> MemoryItem? {
        var items = all()
        guard let i = items.firstIndex(where: { $0.id == id }) else { return nil }
        let removed = items.remove(at: i)
        save(items)
        return removed
    }

    static func clear() { save([]) }
}

/// "Sobre mí": what JARVIS should know about its owner. Written in the app's settings.
enum AboutStore {
    private static let key = "jarvis.about"
    static let fallback = """
    Llámale "señor". Habla formal, sereno y preciso. Primero la respuesta, breve. \
    Responde en el idioma en que te habló (español o inglés).
    """
    static var text: String {
        get { UserDefaults.standard.string(forKey: key).flatMap { $0.isEmpty ? nil : $0 } ?? fallback }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}
