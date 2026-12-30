import Cocoa
import Carbon

// Where each letter and number sits on the current keyboard layout, so a shortcut follows the
// letter printed on the key (AZERTY, QWERTZ, Dvorak) and not its place on a US keyboard.
enum KeyLayout {
    static private(set) var codes = Binding.keys
    // The same map for the page: WebKit's physical key name to the letter it types.
    static private(set) var page: [String:String] = [:]
    private static let punctuation = [
        10:"IntlBackslash",24:"Equal",27:"Minus",30:"BracketRight",33:"BracketLeft",39:"Quote",
        41:"Semicolon",42:"Backslash",43:"Comma",44:"Slash",47:"Period",50:"Backquote"
    ]
    static func apply(_ letters: [Int:String]) {
        var found: [String:Int] = [:]
        for (code, letter) in letters.sorted(by: { $0.key < $1.key }) where Binding.keys[letter] != nil && found[letter] == nil {
            found[letter] = code
        }
        // Layouts that need Shift for numbers keep the number's usual place.
        codes = Binding.keys.merging(found) { _, new in new }
        var physical: [Int:String] = punctuation
        for (name, code) in Binding.keys {
            let isNumber = name.first?.isNumber ?? false
            physical[code] = (isNumber ? "Digit" : "Key") + name
        }
        page = [:]
        for (letter, code) in found { if let name = physical[code] { page[name] = letter } }
    }
    // Input methods without Latin letters report the Latin layout macOS pairs with them.
    static func refresh() {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        let keyboard = UInt32(LMGetKbdType())
        var letters: [Int:String] = [:]
        for code in 0...50 {
            var dead: UInt32 = 0, length = 0
            var characters = [UniChar](repeating: 0, count: 4)
            let status = data.withUnsafeBytes { bytes -> OSStatus in
                guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return OSStatus(paramErr) }
                return UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDisplay), 0, keyboard,
                                      OptionBits(1 << kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &characters)
            }
            if status == noErr, length == 1 { letters[code] = String(utf16CodeUnits: characters, count: 1).uppercased() }
        }
        apply(letters)
    }
}

// Letters and numbers a shortcut may use, with their key codes on a US keyboard.
struct Binding: Codable, Equatable {
    static let keys = [
        "A":0,"S":1,"D":2,"F":3,"H":4,"G":5,"Z":6,"X":7,"C":8,"V":9,"B":11,
        "Q":12,"W":13,"E":14,"R":15,"Y":16,"T":17,"1":18,"2":19,"3":20,"4":21,
        "6":22,"5":23,"9":25,"7":26,"8":28,"0":29,"O":31,"U":32,"I":34,"P":35,
        "L":37,"J":38,"K":40,"N":45,"M":46
    ]
    let key: String
    let flags: Int
    var valid: Bool {
        guard Self.keys[key] != nil, (1...15).contains(flags), flags & 7 != 0 else { return false }
        return !(flags == 1 && "ACVXZQ".contains(key))
    }
    var carbon: UInt32 {
        var mask = 0
        if flags & 1 != 0 { mask |= cmdKey }
        if flags & 2 != 0 { mask |= optionKey }
        if flags & 4 != 0 { mask |= controlKey }
        if flags & 8 != 0 { mask |= shiftKey }
        return UInt32(mask)
    }
    func matches(_ event:NSEvent) -> Bool {
        let f = event.modifierFlags
        let bits = (f.contains(.command) ? 1 : 0) | (f.contains(.option) ? 2 : 0) |
            (f.contains(.control) ? 4 : 0) | (f.contains(.shift) ? 8 : 0)
        return flags == bits && KeyLayout.codes[key] == Int(event.keyCode)
    }
}

@MainActor
final class Commands {
    static let shared = Commands()
    // Control-Command-M opens a note. Shift-Command-M is mute in Microsoft Teams.
    static let defaults = ["toggle":Binding(key:"M",flags:5), "search":Binding(key:"K",flags:1),
                           "new":Binding(key:"N",flags:1), "collapse":Binding(key:"M",flags:3),
                           "history":Binding(key:"H",flags:9)]
    private(set) var bindings = defaults
    private var hotKey: EventHotKeyRef?
    private(set) var warning = ""
    var hint: Bool { !UserDefaults.standard.bool(forKey:"usedSearchShortcut") }

    private var registered: Int?

    func start(onLayoutChange: @escaping @MainActor () -> Void = {}) {
        KeyLayout.refresh()
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                Commands.shared.layoutChanged()
                onLayoutChange()
            }
        }
        if let data = UserDefaults.standard.data(forKey:"commands"),
           let saved = try? JSONDecoder().decode([String:Binding].self,from:data) {
            bindings = Self.defaults.merging(saved) { _,new in new }
        }
        do { try apply(bindings) } catch { warning = error.localizedDescription }
    }

    private func layoutChanged() {
        KeyLayout.refresh()
        guard let toggle = bindings["toggle"], KeyLayout.codes[toggle.key] != registered else { return }
        do { try register(toggle); warning = "" } catch { warning = error.localizedDescription }
    }
    private func register(_ toggle: Binding) throws {
        guard let code = KeyLayout.codes[toggle.key] else { return }
        var replacement: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(code),toggle.carbon,
            EventHotKeyID(signature:0x4d415247,id:1),GetApplicationEventTarget(),0,&replacement)
        guard status == noErr else { throw failure("That system shortcut is taken. Choose another.") }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = replacement
        registered = code
    }

    func apply(_ next:[String:Binding]) throws {
        guard next.keys.sorted() == Self.defaults.keys.sorted(), next.values.allSatisfy({$0.valid}),
              let toggle = next["toggle"] else {
            throw failure("Use a modified letter or number. Keep editing and Quit shortcuts available.")
        }
        for (name, binding) in next where next.contains(where: { $0.key != name && $0.value == binding }) {
            throw failure("Two commands use the same shortcut.")
        }
        let data = try JSONEncoder().encode(next)
        if hotKey == nil || toggle != bindings["toggle"] {
            try register(toggle)
        }
        warning = ""
        bindings = next
        UserDefaults.standard.set(data,forKey:"commands")
    }
}
