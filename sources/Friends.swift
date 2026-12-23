import SwiftUI

struct Profile: Decodable, Identifiable {
    let id: String
    let username: String
    let created_at: String
    let look: Look?

    // Other players' data is untrusted: keep every value in range.
    var safeLook: Look {
        var l = look ?? Look()
        func c(_ v: Int, _ max: Int) -> Int { min(Swift.max(v, 0), max) }
        l.skin = c(l.skin, 7); l.shirt = c(l.shirt, 7); l.pants = c(l.pants, 7)
        l.shoes = c(l.shoes, 7); l.hairColor = c(l.hairColor, 7)
        l.hair = c(l.hair, 2); l.hat = c(l.hat, 2); l.tshirt = c(l.tshirt, 3)
        l.height = min(max(l.height, 0.8), 1.2); l.width = min(max(l.width, 0.8), 1.2)
        return l
    }
}

struct Friendship: Decodable {
    let from_id: String
    let to_id: String
    let accepted: Bool
    let sender: Profile
    let receiver: Profile
    var other: Profile { from_id == API.userID ? receiver : sender }
}

@MainActor
final class Friends: ObservableObject {
    @Published var links: [Friendship] = []
    @Published var results: [Profile] = []
    @Published var error = ""
    @Published var playing: [String: String] = [:]

    func load() async {
        await run {
            let p = "id,username,created_at,look"
            let data = try await API.send("GET", "/rest/v1/friends?select=from_id,to_id,accepted,sender:profiles!friends_from_id_fkey(\(p)),receiver:profiles!friends_to_id_fkey(\(p))")
            self.links = try JSONDecoder().decode([Friendship].self, from: data)
            struct Presence: Decodable { let user_id: String; let game: String? }
            let since = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-60))
            let now = try await API.send("GET", "/rest/v1/presence?select=user_id,game&seen_at=gt.\(since)")
            let rows = try JSONDecoder().decode([Presence].self, from: now)
            self.playing = Dictionary(rows.compactMap { r in r.game.map { (r.user_id, $0) } },
                                      uniquingKeysWith: { a, _ in a })
        }
    }

    func search(_ text: String) async {
        let q = text.lowercased().filter { "abcdefghijklmnopqrstuvwxyz0123456789_".contains($0) }
        if q.isEmpty { results = []; return }
        await run {
            let data = try await API.send("GET", "/rest/v1/profiles?username=ilike.*\(q)*&id=neq.\(API.userID)&limit=20")
            self.results = try JSONDecoder().decode([Profile].self, from: data)
        }
    }

    func add(_ p: Profile) async {
        await run { try await API.send("POST", "/rest/v1/friends", ["to_id": p.id]) }
        await load()
    }
    func accept(_ l: Friendship) async {
        await run {
            try await API.send("PATCH", "/rest/v1/friends?from_id=eq.\(l.from_id)&to_id=eq.\(l.to_id)", ["accepted": true])
        }
        await load()
    }
    func remove(_ l: Friendship) async {
        await run {
            try await API.send("DELETE", "/rest/v1/friends?from_id=eq.\(l.from_id)&to_id=eq.\(l.to_id)")
        }
        await load()
    }

    // Save my avatar so others can see it on my profile.
    func uploadLook() async {
        let data = UserDefaults.standard.data(forKey: "look") ?? Data()
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return }
        await run { try await API.send("PATCH", "/rest/v1/profiles?id=eq.\(API.userID)", ["look": json]) }
    }

    private func run(_ work: () async throws -> Void) async {
        do { try await work(); error = "" }
        catch let e as API.Failure { error = "هەڵە \(e.status): \(e.text.prefix(150))" }
        catch { self.error = "پەیوەندی ئینتەرنێت نییە" }
    }
}

struct FriendsView: View {
    @StateObject private var model = Friends()
    @State private var query = ""
    @State private var joining: GameInfo?
    @EnvironmentObject var store: GameStore
    @AppStorage("look") private var lookData = Data()
    @AppStorage("sb_user") private var me = ""

    var body: some View {
        NavigationStack {
            List {
                if !model.error.isEmpty { Text(model.error).foregroundStyle(.red) }
                Section {
                    CharacterPreview(look: Look.load(lookData)).frame(height: 220)
                    LabeledContent(me, value: "\(model.links.filter { $0.accepted }.count) هاوڕێ")
                }
                if !model.results.isEmpty {
                    Section("ئەنجامی گەڕان") {
                        ForEach(model.results) { row($0) }
                    }
                }
                Section("داواکارییەکان") {
                    ForEach(model.links.filter { !$0.accepted && $0.to_id == API.userID }, id: \.from_id) { l in
                        HStack {
                            row(l.other)
                            Button("قبوڵ") { Task { await model.accept(l) } }
                            Button("ڕەت", role: .destructive) { Task { await model.remove(l) } }
                        }
                        .buttonStyle(.borderless)
                    }
                }
                Section("هاوڕێکان") {
                    ForEach(model.links.filter { $0.accepted }, id: \.other.id) { l in
                        HStack {
                            row(l.other)
                            if let name = model.playing[l.other.id] {
                                Text("● \(name)").font(.caption).foregroundStyle(.green)
                                Button("Join") { joining = store.games.first { $0.name == name } }
                                    .buttonStyle(.borderedProminent)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Profile")
            .fullScreenCover(item: $joining) { g in
                PlayView(game: g).environmentObject(store)
            }
            .searchable(text: $query, prompt: "گەڕان بە username")
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .onSubmit(of: .search) { Task { await model.search(query) } }
            .refreshable { await model.load() }
            .task {
                await model.uploadLook()
                while !Task.isCancelled {
                    await model.load()
                    try? await Task.sleep(nanoseconds: 10_000_000_000)
                }
            }
        }
    }

    private func row(_ p: Profile) -> some View {
        NavigationLink {
            ProfileView(profile: p, model: model)
        } label: {
            Label(p.username, systemImage: "person.crop.circle.fill")
        }
    }
}

struct ProfileView: View {
    let profile: Profile
    @ObservedObject var model: Friends

    var body: some View {
        let link = model.links.first { $0.other.id == profile.id }
        Form {
            CharacterPreview(look: profile.safeLook).frame(height: 280)
            LabeledContent("Username", value: profile.username)
            LabeledContent("بەشداربووە لە", value: String(profile.created_at.prefix(10)))
            if let link {
                if link.accepted {
                    Button("لابردنی هاوڕێ", role: .destructive) { Task { await model.remove(link) } }
                } else {
                    Text(link.from_id == API.userID ? "داواکاری نێردرا" : "داواکاری بۆت ناردووە")
                }
            } else {
                Button("Add Friend") { Task { await model.add(profile) } }
            }
            if !model.error.isEmpty { Text(model.error).foregroundStyle(.red) }
        }
        .navigationTitle(profile.username)
    }
}
