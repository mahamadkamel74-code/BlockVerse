import SwiftUI
import SceneKit

struct Cell: Codable, Hashable {
    var x, y, z, color: Int
}

struct SavedGame: Codable, Identifiable {
    var id = UUID()
    var name: String
    var cells: [Cell]
    var start: String?
    var buttons: [GameButton]?

    static func all() -> [SavedGame] {
        let data = UserDefaults.standard.data(forKey: "games_v1") ?? Data()
        return (try? JSONDecoder().decode([SavedGame].self, from: data)) ?? []
    }
    static func store(_ games: [SavedGame]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(games), forKey: "games_v1")
    }
}

enum Tool: String, CaseIterable {
    case block = "Part", wall = "Wall", tree = "Tree", house = "House", car = "Car"
    case paint = "Paint", delete = "Delete"

    // Ready-made models, as blocks relative to the tapped spot.
    func cells(_ color: Int) -> [Cell] {
        var out: [Cell] = []
        func box(_ xs: ClosedRange<Int>, _ ys: ClosedRange<Int>, _ zs: ClosedRange<Int>, _ c: Int) {
            for x in xs { for y in ys { for z in zs { out.append(Cell(x: x, y: y, z: z, color: c)) } } }
        }
        switch self {
        case .block: box(0...0, 0...0, 0...0, color)
        case .wall: box(-2...2, 0...2, 0...0, color)
        case .tree:
            box(0...0, 0...1, 0...0, 4); box(-1...1, 2...2, -1...1, 3); box(0...0, 3...3, 0...0, 3)
        case .house:
            box(-2...2, 0...2, -2...(-2), color); box(-2...(-2), 0...2, -1...2, color)
            box(2...2, 0...2, -1...2, color); box(-1...(-1), 0...2, 2...2, color)
            box(1...1, 0...2, 2...2, color); box(-2...2, 3...3, -2...2, 1)
        case .car:
            for x in [-1, 1] { for z in [-1, 1] { box(x...x, 0...0, z...z, 6) } }
            box(-1...1, 1...1, -1...1, color); box(0...0, 2...2, 0...0, 7)
        default: break
        }
        return out
    }
}

struct StudioView: View {
    @State private var games = SavedGame.all()
    @State private var editing: SavedGame?

    var body: some View {
        NavigationStack {
            List {
                Button("➕ یاریی نوێ") { editing = SavedGame(name: "My Game \(games.count + 1)", cells: []) }
                ForEach(games) { g in
                    Button("🎮 \(g.name)") { editing = g }
                }
                .onDelete { games.remove(atOffsets: $0); SavedGame.store(games) }
            }
            .navigationTitle("Studio")
        }
        .fullScreenCover(item: $editing, onDismiss: { games = SavedGame.all() }) { g in
            EditorView(game: g)
        }
    }
}

struct EditorView: View {
    @State var game: SavedGame
    @StateObject private var world = WorldController()
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    @State private var tool = Tool.block
    @State private var color = 2
    @State private var testing: GameInfo?
    @State private var scripting = false

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button("✕") { save(); dismiss() }.font(.title2)
                TextField("ناو", text: $game.name).textFieldStyle(.roundedBorder)
                Button("📜 Script/UI") { scripting = true }
                Button("Save") { save() }
                Button("▶︎ Play") {
                    save()
                    testing = GameInfo(name: game.name, author: "Studio", color: .purple, cells: game.cells,
                                       buttons: game.buttons ?? [], start: game.start ?? "")
                }
                .buttonStyle(.borderedProminent)
                .disabled(game.cells.isEmpty)
            }
            .padding(.horizontal)

            EditorScene(world: world) { hit, normal in apply(hit, normal) }

            ScrollView(.horizontal) {
                HStack {
                    ForEach(Tool.allCases, id: \.self) { t in
                        Button(t.rawValue) { tool = t }
                            .buttonStyle(.bordered)
                            .tint(tool == t ? .blue : .gray)
                    }
                    ForEach(avatarColors.indices, id: \.self) { i in
                        Circle().fill(Color(avatarColors[i]))
                            .frame(width: 30, height: 30)
                            .overlay(Circle().stroke(color == i ? Color.accentColor : .gray,
                                                     lineWidth: color == i ? 4 : 1))
                            .onTapGesture { color = i }
                    }
                }
                .padding()
            }
        }
        .onAppear {
            world.load(game.cells)
            world.cameraNode.position = SCNVector3(0, 16, 20)
            world.cameraNode.eulerAngles = SCNVector3(-0.65, 0, 0)
        }
        .sheet(isPresented: $scripting, onDismiss: save) {
            ScriptEditor(start: Binding(get: { game.start ?? "" }, set: { game.start = $0 }),
                         buttons: Binding(get: { game.buttons ?? [] }, set: { game.buttons = $0 }))
        }
        .fullScreenCover(item: $testing) { g in
            PlayView(game: g).environmentObject(store)
        }
    }

    private func apply(_ hit: Cell, _ normal: SCNVector3) {
        switch tool {
        case .delete: world.remove(hit)
        case .paint: world.paint(hit, color)
        default:
            for c in tool.cells(color) {
                world.place(Cell(x: c.x + hit.x + Int(normal.x.rounded()),
                                 y: c.y + hit.y + Int(normal.y.rounded()),
                                 z: c.z + hit.z + Int(normal.z.rounded()), color: c.color))
            }
        }
        game.cells = world.export()
    }

    private func save() {
        var all = SavedGame.all()
        if let i = all.firstIndex(where: { $0.id == game.id }) { all[i] = game } else { all.append(game) }
        SavedGame.store(all)
    }
}

// Drag to orbit, pinch to zoom, tap a surface to use the tool.
struct EditorScene: UIViewRepresentable {
    let world: WorldController
    let onTap: (Cell, SCNVector3) -> Void

    final class Coordinator: NSObject {
        var parent: EditorScene
        init(_ parent: EditorScene) { self.parent = parent }
        @objc func tap(_ g: UITapGestureRecognizer) {
            guard let view = g.view as? SCNView else { return }
            let hits = view.hitTest(g.location(in: view),
                                    options: [.searchMode: SCNHitTestSearchMode.all.rawValue])
            for h in hits {
                if let cell = parent.world.cell(of: h.node) {
                    parent.onTap(cell, h.worldNormal)
                    return
                }
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = world.scene
        v.pointOfView = world.cameraNode
        v.allowsCameraControl = true
        v.antialiasingMode = .multisampling4X
        v.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator,
                                                      action: #selector(Coordinator.tap(_:))))
        return v
    }
    func updateUIView(_ v: SCNView, context: Context) { context.coordinator.parent = self }
}

struct PasswordView: View {
    @State private var old = ""
    @State private var new = ""
    @State private var again = ""
    @State private var message = ""

    var body: some View {
        Form {
            SecureField("وشەی نهێنی کۆن", text: $old)
            SecureField("وشەی نهێنی نوێ", text: $new)
            SecureField("دووبارەی نوێ", text: $again)
            Button("گۆڕین") { Task { await change() } }
                .disabled(old.isEmpty || new.count < 8 || new != again)
            if !message.isEmpty { Text(message) }
        }
        .navigationTitle("Password")
    }

    private func change() async {
        let name = UserDefaults.standard.string(forKey: "sb_user") ?? ""
        do {
            // Signing in again proves the old password is correct.
            try await API.signIn("/auth/v1/token?grant_type=password",
                                 ["email": "\(name)@players.blockverse.app", "password": old])
        } catch {
            message = "وشەی نهێنی کۆن هەڵەیە، یان ئینتەرنێت نییە"
            return
        }
        do {
            try await API.send("PUT", "/auth/v1/user", ["password": new])
            message = "گۆڕدرا ✅"
            old = ""; new = ""; again = ""
        } catch {
            message = "نەگۆڕدرا، دووبارە هەوڵ بدە"
        }
    }
}
