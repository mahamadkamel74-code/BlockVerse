import SwiftUI

struct GameInfo: Identifiable {
    let id = UUID()
    let name: String
    let author: String
    let color: Color
    var cells: [Cell] = []
    var buttons: [GameButton] = []
    var start = ""
}

struct ChatMessage: Identifiable {
    let id = UUID()
    let user: String
    let text: String
    var me = false
}

final class GameStore: ObservableObject {
    @Published var games: [GameInfo] = [
        GameInfo(name: "Obby Hill", author: "BlockVerse", color: .green),
        GameInfo(name: "Sky Islands", author: "BlockVerse", color: .blue),
        GameInfo(name: "Lava Run", author: "BlockVerse", color: .orange)
    ]
    @Published var messages: [ChatMessage] = [
        ChatMessage(user: "BlockVerse", text: "بەخێربێیت!")
    ]

    // Local only. Real multiplayer chat needs a server.
    func send(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        messages.append(ChatMessage(user: "تۆ", text: t, me: true))
    }
}

@main
struct BlockVerseApp: App {
    @StateObject private var store = GameStore()
    @StateObject private var session = Session()
    @AppStorage("dark") private var dark = false
    @AppStorage("lang") private var lang = "ckb"

    var body: some Scene {
        WindowGroup {
            Group {
                if session.user == nil {
                    AuthView()
                } else {
                    TabView {
                        HomeView().tabItem { Label(L("سەرەکی", "سەرەکی", "Home"), systemImage: "house.fill") }
                        LobbyView().tabItem { Label(L("یاری", "یاری", "Games"), systemImage: "gamecontroller.fill") }
                        StudioView().tabItem { Label(L("ستودیۆ", "ستودیۆ", "Studio"), systemImage: "hammer.fill") }
                        AvatarView().tabItem { Label(L("کارەکتەر", "کارەکتەر", "Avatar"), systemImage: "person.fill") }
                        FriendsView().tabItem { Label(L("پڕۆفایل", "پڕۆفایل", "Profile"), systemImage: "person.2.fill") }
                        SettingsView().tabItem { Label(L("ڕێکخستن", "ڕێکخستن", "Settings"), systemImage: "gearshape.fill") }
                    }
                }
            }
            .id(lang)
            .tint(.indigo)
            .environmentObject(store)
            .environmentObject(session)
            .preferredColorScheme(dark ? .dark : .light)
        }
    }
}

struct LobbyView: View {
    @EnvironmentObject var store: GameStore
    @State private var playing: GameInfo?
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List(store.games.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }) { g in
                Button {
                    playing = g
                } label: {
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(g.color)
                            .frame(width: 56, height: 56)
                        VStack(alignment: .leading) {
                            Text(g.name).font(.headline)
                            Text("ساز: \(g.author)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "play.fill")
                    }
                }
                .buttonStyle(.plain)
            }
            .navigationTitle("BlockVerse")
            .searchable(text: $query, prompt: "گەڕان بۆ یاری")
        }
        .fullScreenCover(item: $playing) { g in
            PlayView(game: g).environmentObject(store)
        }
    }
}

struct ChatView: View {
    @EnvironmentObject var store: GameStore
    @State private var text = ""

    var body: some View {
        NavigationStack {
            VStack {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            ForEach(store.messages) { m in
                                VStack(alignment: m.me ? .trailing : .leading, spacing: 2) {
                                    Text(m.user)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(m.text)
                                        .padding(10)
                                        .background(
                                            m.me ? Color.blue : Color(.secondarySystemBackground),
                                            in: RoundedRectangle(cornerRadius: 12)
                                        )
                                        .foregroundStyle(m.me ? Color.white : Color.primary)
                                }
                                .frame(maxWidth: .infinity, alignment: m.me ? .trailing : .leading)
                                .id(m.id)
                            }
                        }
                        .padding()
                    }
                    .onChange(of: store.messages.count) { _ in
                        if let last = store.messages.last {
                            proxy.scrollTo(last.id)
                        }
                    }
                }

                HStack {
                    TextField("نامەیەک بنووسە...", text: $text)
                        .textFieldStyle(.roundedBorder)
                    Button("ناردن") {
                        store.send(text)
                        text = ""
                    }
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding()
            }
            .navigationTitle("چات")
        }
    }
}
