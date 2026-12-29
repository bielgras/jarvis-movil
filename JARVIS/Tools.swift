import Foundation
import FoundationModels
import EventKit
import Contacts
import MediaPlayer
import UserNotifications
import UIKit

// The things JARVIS can do on the iPhone. Each one is a Tool that the on-device model can call.
// Rules: nothing is ever sent for him. Calls, SMS and WhatsApps open with the text ready, and he presses send.
// Events and reminders are added straight away, and every card has an Undo button.

enum Phone {
    static let events = EKEventStore()

    static func date(_ s: String) -> Date? {
        let fmts = ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm", "yyyy-MM-dd"]
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        for fmt in fmts {
            f.dateFormat = fmt
            if let d = f.date(from: s.trimmingCharacters(in: .whitespaces)) { return d }
        }
        return nil
    }

    static func human(_ d: Date, time: Bool = true) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = time ? "EEEE d 'de' MMMM, HH:mm" : "EEEE d 'de' MMMM"
        return f.string(from: d)
    }

    @MainActor static func open(_ url: URL) { UIApplication.shared.open(url) }

    static func number(for name: String) async -> (String, String)? {
        let store = CNContactStore()
        guard (try? await store.requestAccess(for: .contacts)) == true else { return nil }
        let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactPhoneNumbersKey] as [CNKeyDescriptor]
        let pred = CNContact.predicateForContacts(matchingName: name)
        guard let c = try? store.unifiedContacts(matching: pred, keysToFetch: keys).first(where: { !$0.phoneNumbers.isEmpty }),
              let n = c.phoneNumbers.first?.value.stringValue else { return nil }
        return ("\(c.givenName) \(c.familyName)".trimmingCharacters(in: .whitespaces), n)
    }
}

// MARK: - Calendar

struct ReadCalendarTool: Tool {
    let name = "leer_agenda"
    let description = "Lee los eventos de su calendario entre dos fechas."

    @Generable
    struct Arguments {
        @Guide(description: "Inicio, formato 2026-12-30T00:00")
        var desde: String
        @Guide(description: "Fin, formato 2026-12-31T00:00")
        var hasta: String
    }

    func call(arguments: Arguments) async throws -> String {
        guard (try? await Phone.events.requestFullAccessToEvents()) == true else { return "Sin permiso para leer el calendario. Debe activarlo en Ajustes > JARVIS." }
        let from = Phone.date(arguments.desde) ?? Calendar.current.startOfDay(for: Date())
        let to = Phone.date(arguments.hasta) ?? from.addingTimeInterval(86400)
        let pred = Phone.events.predicateForEvents(withStart: from, end: to, calendars: nil)
        let list = Phone.events.events(matching: pred).sorted { $0.startDate < $1.startDate }.prefix(15)
        let lines = list.map { e in
            (e.isAllDay ? "Todo el día" : Phone.human(e.startDate)) + " · " + (e.title ?? "(sin título)") + ((e.location ?? "").isEmpty ? "" : " · \(e.location!)")
        }
        await Brain.shared.post(Card(title: "AGENDA", lines: lines.isEmpty ? ["Sin eventos en esas fechas."] : Array(lines)))
        return lines.isEmpty ? "No hay eventos." : lines.joined(separator: "\n")
    }
}

struct AddEventTool: Tool {
    let name = "crear_evento"
    let description = "Añade un evento a su calendario, sin invitados."

    @Generable
    struct Arguments {
        var titulo: String
        @Guide(description: "Inicio, formato 2026-12-30T11:00")
        var inicio: String
        @Guide(description: "Duración en minutos")
        var minutos: Int
        var lugar: String?
    }

    func call(arguments: Arguments) async throws -> String {
        guard let start = Phone.date(arguments.inicio) else { return "No entendí la fecha. Pregúntale día y hora." }
        guard (try? await Phone.events.requestFullAccessToEvents()) == true else { return "Sin permiso para el calendario. Debe activarlo en Ajustes > JARVIS." }
        let e = EKEvent(eventStore: Phone.events)
        e.title = arguments.titulo
        e.startDate = start
        e.endDate = start.addingTimeInterval(Double(max(arguments.minutos, 15)) * 60)
        e.location = arguments.lugar
        e.calendar = Phone.events.defaultCalendarForNewEvents
        try Phone.events.save(e, span: .thisEvent)
        let id = e.eventIdentifier
        await Brain.shared.post(Card(title: "EVENTO AÑADIDO", lines: [arguments.titulo, Phone.human(start)], buttons: [
            CardButton(label: "Deshacer") {
                if let id, let ev = Phone.events.event(withIdentifier: id) { try? Phone.events.remove(ev, span: .thisEvent) }
            }
        ]))
        return "Añadido: \(arguments.titulo), \(Phone.human(start))."
    }
}

// MARK: - Reminders and alarms

struct AddReminderTool: Tool {
    let name = "crear_recordatorio"
    let description = "Crea un recordatorio en la app Recordatorios, con hora opcional."

    @Generable
    struct Arguments {
        var texto: String
        @Guide(description: "Hora opcional, formato 2026-12-30T09:00")
        var cuando: String?
    }

    func call(arguments: Arguments) async throws -> String {
        guard (try? await Phone.events.requestFullAccessToReminders()) == true else { return "Sin permiso para Recordatorios. Debe activarlo en Ajustes > JARVIS." }
        let r = EKReminder(eventStore: Phone.events)
        r.title = arguments.texto
        r.calendar = Phone.events.defaultCalendarForNewReminders()
        var when = ""
        if let s = arguments.cuando, let d = Phone.date(s) {
            r.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: d)
            r.addAlarm(EKAlarm(absoluteDate: d))
            when = Phone.human(d)
        }
        try Phone.events.save(r, commit: true)
        let id = r.calendarItemIdentifier
        await Brain.shared.post(Card(title: "RECORDATORIO", lines: [arguments.texto] + (when.isEmpty ? [] : [when]), buttons: [
            CardButton(label: "Deshacer") {
                if let item = Phone.events.calendarItem(withIdentifier: id) as? EKReminder { try? Phone.events.remove(item, commit: true) }
            }
        ]))
        return "Recordatorio creado." + (when.isEmpty ? "" : " Avisará el \(when).")
    }
}

struct ReadRemindersTool: Tool {
    let name = "leer_recordatorios"
    let description = "Lee sus recordatorios pendientes."

    @Generable
    struct Arguments {
        @Guide(description: "Cuántos como máximo")
        var maximo: Int
    }

    func call(arguments: Arguments) async throws -> String {
        guard (try? await Phone.events.requestFullAccessToReminders()) == true else { return "Sin permiso para Recordatorios." }
        let pred = Phone.events.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        let items: [EKReminder] = await withCheckedContinuation { c in Phone.events.fetchReminders(matching: pred) { c.resume(returning: $0 ?? []) } }
        let lines = items.prefix(max(1, min(arguments.maximo, 15))).map { r -> String in
            var s = r.title ?? ""
            if let d = r.dueDateComponents?.date { s += " · " + Phone.human(d) }
            return s
        }
        await Brain.shared.post(Card(title: "RECORDATORIOS", lines: lines.isEmpty ? ["Nada pendiente."] : Array(lines)))
        return lines.isEmpty ? "No hay recordatorios pendientes." : lines.joined(separator: "\n")
    }
}

struct AlarmTool: Tool {
    let name = "poner_aviso"
    let description = "Pone un aviso con sonido a una hora o dentro de unos minutos."

    @Generable
    struct Arguments {
        var texto: String
        @Guide(description: "Hora, formato 2026-12-30T07:30. Vacío si usa minutos.")
        var hora: String?
        @Guide(description: "Dentro de cuántos minutos. 0 si usa hora.")
        var minutos: Int?
    }

    func call(arguments: Arguments) async throws -> String {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return "Sin permiso para avisos." }
        let fire: Date
        if let m = arguments.minutos, m > 0 { fire = Date().addingTimeInterval(Double(m) * 60) }
        else if let h = arguments.hora, let d = Phone.date(h) { fire = d }
        else { return "Falta la hora del aviso." }
        guard fire > Date() else { return "Esa hora ya ha pasado." }
        let content = UNMutableNotificationContent()
        content.title = "JARVIS"
        content.body = arguments.texto
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
        let id = UUID().uuidString
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        await Brain.shared.post(Card(title: "AVISO", lines: [arguments.texto, Phone.human(fire)], buttons: [
            CardButton(label: "Cancelar aviso") { center.removePendingNotificationRequests(withIdentifiers: [id]) }
        ]))
        return "Aviso puesto para \(Phone.human(fire))."
    }
}

// MARK: - Calls and messages (opened ready, never sent)

struct CallTool: Tool {
    let name = "llamar"
    let description = "Prepara una llamada a un contacto o número. Él pulsa llamar."

    @Generable
    struct Arguments {
        @Guide(description: "Nombre del contacto o número")
        var quien: String
    }

    func call(arguments: Arguments) async throws -> String {
        let digits = arguments.quien.filter { $0.isNumber || $0 == "+" }
        var label = arguments.quien, number = digits
        if digits.count < 6 {
            guard let (n, num) = await Phone.number(for: arguments.quien) else { return "No encuentro a \(arguments.quien) en sus contactos." }
            label = n; number = num
        }
        let clean = number.filter { $0.isNumber || $0 == "+" }
        guard let url = URL(string: "tel://\(clean)") else { return "Número no válido." }
        await Brain.shared.post(Card(title: "LLAMAR", lines: [label, number], buttons: [CardButton(label: "Llamar", url: url)]))
        return "Llamada a \(label) preparada en pantalla."
    }
}

struct MessageTool: Tool {
    let name = "escribir_mensaje"
    let description = "Prepara un SMS/iMessage o un WhatsApp con el texto escrito. Él lo envía."

    @Generable
    struct Arguments {
        @Guide(description: "Nombre del contacto o número")
        var quien: String
        var texto: String
        @Guide(description: "true para WhatsApp, false para Mensajes")
        var whatsapp: Bool
    }

    func call(arguments: Arguments) async throws -> String {
        let digits = arguments.quien.filter { $0.isNumber || $0 == "+" }
        var label = arguments.quien, number = digits
        if digits.count < 6 {
            guard let (n, num) = await Phone.number(for: arguments.quien) else { return "No encuentro a \(arguments.quien) en sus contactos." }
            label = n; number = num
        }
        var plain = number.filter { $0.isNumber }
        if arguments.whatsapp && plain.count == 9 { plain = "34" + plain }   // Spanish mobile without prefix
        let text = arguments.texto.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let url = arguments.whatsapp ? URL(string: "whatsapp://send?phone=\(plain)&text=\(text)") : URL(string: "sms:\(number.filter { $0.isNumber || $0 == "+" })&body=\(text)")
        guard let url else { return "No pude preparar el mensaje." }
        await Brain.shared.post(Card(title: arguments.whatsapp ? "WHATSAPP · SIN ENVIAR" : "MENSAJE · SIN ENVIAR", lines: [label, arguments.texto], buttons: [CardButton(label: arguments.whatsapp ? "Abrir WhatsApp" : "Abrir Mensajes", url: url)]))
        return "Mensaje para \(label) preparado; él lo envía."
    }
}

// MARK: - Apps and music

struct OpenAppTool: Tool {
    static let apps: [String: String] = [
        "whatsapp": "whatsapp://", "instagram": "instagram://", "gmail": "googlegmail://", "correo": "message://",
        "calendario": "calshow://", "fotos": "photos-redirect://", "notas": "mobilenotes://", "música": "music://",
        "spotify": "spotify://", "mapas": "maps://", "ajustes": "app-settings:", "youtube": "youtube://", "safari": "x-web-search://",
    ]
    let name = "abrir_app"
    let description = "Abre una app: whatsapp, instagram, gmail, correo, calendario, fotos, notas, música, spotify, mapas, youtube, ajustes."

    @Generable
    struct Arguments { var app: String }

    func call(arguments: Arguments) async throws -> String {
        let key = arguments.app.lowercased().trimmingCharacters(in: .whitespaces)
        guard let s = Self.apps[key] ?? Self.apps.first(where: { key.contains($0.key) })?.value, let url = URL(string: s) else { return "No sé abrir \(arguments.app)." }
        await Phone.open(url)
        return "Abriendo \(key)."
    }
}

struct SearchWebTool: Tool {
    let name = "buscar_en_google"
    let description = "Abre una búsqueda de Google en Safari. Úsalo para noticias, precios o cualquier dato de internet."

    @Generable
    struct Arguments { var consulta: String }

    func call(arguments: Arguments) async throws -> String {
        let q = arguments.consulta.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        guard let url = URL(string: "https://www.google.com/search?q=\(q)") else { return "Consulta no válida." }
        await Brain.shared.post(Card(title: "BUSCAR EN GOOGLE", lines: [arguments.consulta], buttons: [CardButton(label: "Abrir en Safari", url: url)]))
        return "Búsqueda lista en pantalla. Dile que no puedes leer internet tú mismo, solo abrir la búsqueda."
    }
}

struct MusicTool: Tool {
    let name = "musica"
    let description = "Controla la música: reproducir, pausa, siguiente, anterior, o poner una canción o artista de su biblioteca."

    @Generable
    struct Arguments {
        @Guide(.anyOf(["reproducir", "pausa", "siguiente", "anterior", "buscar"]))
        var accion: String
        @Guide(description: "Canción o artista, solo si accion es buscar")
        var que: String?
    }

    func call(arguments: Arguments) async throws -> String {
        let player = MPMusicPlayerController.systemMusicPlayer
        switch arguments.accion {
        case "pausa": player.pause(); return "Música en pausa."
        case "siguiente": player.skipToNextItem(); return "Siguiente canción."
        case "anterior": player.skipToPreviousItem(); return "Canción anterior."
        case "buscar":
            let status = await withCheckedContinuation { c in MPMediaLibrary.requestAuthorization { c.resume(returning: $0) } }
            guard status == .authorized else { return "Sin permiso para la biblioteca de música." }
            let term = arguments.que ?? ""
            let byTitle = MPMediaQuery.songs(); byTitle.addFilterPredicate(MPMediaPropertyPredicate(value: term, forProperty: MPMediaItemPropertyTitle, comparisonType: .contains))
            let byArtist = MPMediaQuery.songs(); byArtist.addFilterPredicate(MPMediaPropertyPredicate(value: term, forProperty: MPMediaItemPropertyArtist, comparisonType: .contains))
            let items = (byTitle.items ?? []) + (byArtist.items ?? [])
            guard !items.isEmpty else { return "No encuentro \(term) en su biblioteca de música." }
            player.setQueue(with: MPMediaItemCollection(items: Array(items.prefix(50))))
            player.play()
            return "Reproduciendo \(term)."
        default: player.play(); return "Reproduciendo."
        }
    }
}

// MARK: - Memory

struct RememberTool: Tool {
    let name = "recordar"
    let description = "Guarda un dato en su memoria, solo si él lo pide. Luego dile qué guardaste."

    @Generable
    struct Arguments { var dato: String }

    func call(arguments: Arguments) async throws -> String {
        let m = MemoryStore.add(arguments.dato)
        await Brain.shared.post(Card(title: "MEMORIA GUARDADA", lines: [m.text], buttons: [CardButton(label: "Deshacer") { _ = MemoryStore.remove(id: m.id) }]))
        return "Guardado."
    }
}

@MainActor
func jarvisTools() -> [any Tool] {
    [ReadCalendarTool(), AddEventTool(), AddReminderTool(), ReadRemindersTool(), AlarmTool(),
     CallTool(), MessageTool(), OpenAppTool(), SearchWebTool(), MusicTool(), RememberTool()]
}
