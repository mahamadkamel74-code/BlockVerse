import SwiftUI

// Sorani, Badini, English
func L(_ ckb: String, _ kmr: String, _ en: String) -> String {
    switch UserDefaults.standard.string(forKey: "lang") {
    case "kmr": return kmr
    case "en": return en
    default: return ckb
    }
}

struct GameButton: Codable, Identifiable {
    var id = UUID()
    var title = "Button"
    var script = "say Hello"
}

// One command per line: say text, speed 8, jump 14, gun, car, shop, reset
@MainActor
func runScript(_ script: String, _ world: WorldController, shop: () -> Void) {
    for line in script.split(separator: "\n").prefix(20) {
        let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
        guard let cmd = parts.first?.lowercased() else { continue }
        let arg = parts.count > 1 ? parts[1] : ""
        switch cmd {
        case "say": world.say(String(arg.prefix(100)))
        case "speed": world.speed = min(max(Float(arg) ?? 4.5, 1), 15)
        case "jump": world.jumpV = min(max(Float(arg) ?? 8.5, 3), 20)
        case "gun": world.shoot()
        case "car": world.toggleCar()
        case "shop": shop()
        case "reset": world.reset()
        default: world.say("? " + cmd)
        }
    }
}

struct ShopView: View {
    let world: WorldController
    @Binding var owned: [String]
    @State private var coins = 100
    @Environment(\.dismiss) private var dismiss
    private let items = [("⚡ Speed", "speed 9", 30), ("🦘 Jump", "jump 13", 30),
                         ("🔫 Gun", "gun", 40), ("🚗 Car", "car", 60)]

    var body: some View {
        NavigationStack {
            List(items, id: \.0) { item in
                HStack {
                    Text(item.0).font(.title3)
                    Spacer()
                    Button(owned.contains(item.1) ? "✓" : "🪙 \(item.2)") {
                        coins -= item.2
                        owned.append(item.1)
                        runScript(item.1, world) {}
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(owned.contains(item.1) || coins < item.2)
                }
            }
            .navigationTitle("Shop  🪙 \(coins)")
            .toolbar { Button("✕") { dismiss() } }
        }
    }
}

struct ScriptEditor: View {
    @Binding var start: String
    @Binding var buttons: [GameButton]

    var body: some View {
        Form {
            Section("say / speed / jump / gun / car / shop / reset") {
                TextEditor(text: $start).frame(height: 90)
            }
            ForEach($buttons) { $b in
                Section("UI Button") {
                    TextField("Title", text: $b.title)
                    TextEditor(text: $b.script).frame(height: 60)
                }
            }
            .onDelete { buttons.remove(atOffsets: $0) }
            Button("➕ Button") { buttons.append(GameButton()) }
            Button("➕ Shop") { buttons.append(GameButton(title: "🛒 Shop", script: "shop")) }
            Button("➕ Gun") { buttons.append(GameButton(title: "🔫", script: "gun")) }
            Button("➕ Car") { buttons.append(GameButton(title: "🚗", script: "car")) }
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
    }
}

struct SettingsView: View {
    @EnvironmentObject var session: Session
    @AppStorage("lang") private var lang = "ckb"
    @AppStorage("dark") private var dark = false
    @AppStorage("showChat") private var showChat = true
    @AppStorage("mute") private var mute = false
    @AppStorage("sensitivity") private var sensitivity = 1.0
    @AppStorage("shadows") private var shadows = true
    @State private var blocked = UserDefaults.standard.stringArray(forKey: "blocked") ?? []
    @State private var confirm = false

    var body: some View {
        NavigationStack {
            Form {
                Section(session.user ?? "") {
                    NavigationLink(L("گۆڕینی وشەی نهێنی", "گوهۆڕینا پەیڤا نهێنی", "Change password")) { PasswordView() }
                }
                Picker(L("زمان", "زمان", "Language"), selection: $lang) {
                    Text("سۆرانی").tag("ckb")
                    Text("بادینی").tag("kmr")
                    Text("English").tag("en")
                }
                Toggle(L("ڕووکاری تاریک", "ڕووکارێ تاری", "Dark mode"), isOn: $dark)
                Toggle(L("چات لە ناو یاری", "چات ل ناڤ یاریێ", "In-game chat"), isOn: $showChat)
                Toggle(L("بێدەنگ", "بێدەنگ", "Mute sounds"), isOn: $mute)
                Toggle(L("سێبەر", "سیبەر", "Shadows"), isOn: $shadows)
                Section(L("خێرایی کامێرا", "لەزا کامێرایێ", "Camera speed")) {
                    Slider(value: $sensitivity, in: 0.3...2)
                }
                if !blocked.isEmpty {
                    Section(L("بلۆککراوەکان", "بلۆککری", "Blocked players")) {
                        ForEach(blocked, id: \.self) { Text($0) }
                            .onDelete {
                                blocked.remove(atOffsets: $0)
                                UserDefaults.standard.set(blocked, forKey: "blocked")
                            }
                    }
                }
                Button(L("چوونەدەرەوە", "دەرکەفتن", "Sign out")) { session.user = nil }
                Button(L("سڕینەوەی هەژمار", "ژێبرنا ئەکاونتی", "Delete account"), role: .destructive) { confirm = true }
            }
            .navigationTitle(L("ڕێکخستن", "ڕێکخستن", "Settings"))
            .confirmationDialog("?", isPresented: $confirm) {
                Button(L("سڕینەوە", "ژێبرن", "Delete"), role: .destructive) { session.deleteAccount() }
            }
        }
    }
}
