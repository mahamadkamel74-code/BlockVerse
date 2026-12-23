import SwiftUI
import SceneKit
import CryptoKit

// Accounts live only on this device. Real online accounts need a server.
final class Session: ObservableObject {
    @Published var user: String? = UserDefaults.standard.string(forKey: "currentUser") {
        didSet { UserDefaults.standard.set(user, forKey: "currentUser") }
    }
    private var users: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "users") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "users") }
    }
    private func hash(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    func signUp(_ name: String, _ pass: String) -> String? {
        if name.count < 3 { return "ناو دەبێت لانیکەم ٣ پیت بێت" }
        if pass.count < 8 { return "وشەی نهێنی دەبێت لانیکەم ٨ پیت بێت" }
        if users[name.lowercased()] != nil { return "ئەم ناوە گیراوە" }
        users[name.lowercased()] = hash(name.lowercased() + pass)
        user = name
        return nil
    }
    func signIn(_ name: String, _ pass: String) -> String? {
        guard users[name.lowercased()] == hash(name.lowercased() + pass) else {
            return "ناو یان وشەی نهێنی هەڵەیە"
        }
        user = name
        return nil
    }
    func deleteAccount() {
        if let u = user { users[u.lowercased()] = nil }
        user = nil
    }
}

struct AuthView: View {
    @EnvironmentObject var session: Session
    @State private var creating = true
    @State private var name = ""
    @State private var pass = ""
    @State private var error = ""

    var body: some View {
        ZStack {
            Color.indigo.ignoresSafeArea()
            VStack(spacing: 14) {
                Text("▣ BlockVerse").font(.largeTitle.bold())
                Picker("", selection: $creating) {
                    Text("هەژماری نوێ").tag(true)
                    Text("چوونەژوورەوە").tag(false)
                }
                .pickerStyle(.segmented)
                TextField("ناوی بەکارهێنەر", text: $name)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("وشەی نهێنی", text: $pass)
                if !error.isEmpty { Text(error).foregroundStyle(.red).font(.footnote) }
                Button(creating ? "دروستکردن" : "بچۆ ژوورەوە") {
                    let n = name.trimmingCharacters(in: .whitespaces)
                    error = (creating ? session.signUp(n, pass) : session.signIn(n, pass)) ?? ""
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
            }
            .textFieldStyle(.roundedBorder)
            .padding(24)
            .frame(maxWidth: 420)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 6))
            .padding()
        }
    }
}

let avatarColors: [UIColor] = [.systemYellow, .systemRed, .systemBlue, .systemGreen,
                               .systemBrown, .systemGray, .black, .white]

func makeCharacter(skin: Int, shirt: Int, pants: Int, hat: Bool) -> SCNNode {
    let root = SCNNode()
    func part(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ x: Float, _ y: Float, _ z: Float, _ c: UIColor) {
        let box = SCNBox(width: w, height: h, length: d, chamferRadius: 0.04)
        box.firstMaterial?.diffuse.contents = c
        let n = SCNNode(geometry: box)
        n.position = SCNVector3(x, y, z)
        root.addChildNode(n)
    }
    for side: Float in [-1, 1] {
        part(0.24, 0.55, 0.28, side * 0.13, -0.525, 0, avatarColors[pants])
        part(0.18, 0.55, 0.24, side * 0.36, 0.06, 0, avatarColors[skin])
        part(0.07, 0.07, 0.02, side * 0.1, 0.62, 0.23, .black)
    }
    part(0.52, 0.6, 0.3, 0, 0.05, 0, avatarColors[shirt])
    part(0.45, 0.43, 0.45, 0, 0.57, 0, avatarColors[skin])
    if hat { part(0.52, 0.14, 0.52, 0, 0.85, 0, .systemRed) }
    return root
}

struct CharacterPreview: UIViewRepresentable {
    let skin: Int, shirt: Int, pants: Int
    let hat: Bool

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.backgroundColor = .clear
        v.autoenablesDefaultLighting = true
        v.allowsCameraControl = true
        return v
    }
    func updateUIView(_ v: SCNView, context: Context) {
        let scene = SCNScene()
        scene.rootNode.addChildNode(makeCharacter(skin: skin, shirt: shirt, pants: pants, hat: hat))
        let cam = SCNNode()
        cam.camera = SCNCamera()
        cam.position = SCNVector3(0, 0.1, 3)
        scene.rootNode.addChildNode(cam)
        v.scene = scene
        v.pointOfView = cam
    }
}

struct AvatarView: View {
    @AppStorage("skin") private var skin = 0
    @AppStorage("shirt") private var shirt = 2
    @AppStorage("pants") private var pants = 3
    @AppStorage("hat") private var hat = false

    var body: some View {
        NavigationStack {
            Form {
                CharacterPreview(skin: skin, shirt: shirt, pants: pants, hat: hat).frame(height: 260)
                row("پێست", $skin)
                row("کراس", $shirt)
                row("پانتۆڵ", $pants)
                Toggle("کڵاو", isOn: $hat)
            }
            .navigationTitle("Avatar")
        }
    }
    func row(_ title: String, _ value: Binding<Int>) -> some View {
        VStack(alignment: .leading) {
            Text(title)
            HStack {
                ForEach(avatarColors.indices, id: \.self) { i in
                    Circle().fill(Color(avatarColors[i]))
                        .frame(width: 30, height: 30)
                        .overlay(Circle().stroke(value.wrappedValue == i ? Color.accentColor : Color.gray,
                                                 lineWidth: value.wrappedValue == i ? 4 : 1))
                        .onTapGesture { value.wrappedValue = i }
                }
            }
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var session: Session
    @AppStorage("dark") private var dark = false
    @AppStorage("showChat") private var showChat = true
    @State private var confirm = false

    var body: some View {
        NavigationStack {
            Form {
                LabeledContent("هەژمار", value: session.user ?? "")
                Toggle("ڕووکاری تاریک", isOn: $dark)
                Toggle("چات لە ناو یاری", isOn: $showChat)
                Button("چوونەدەرەوە") { session.user = nil }
                Button("سڕینەوەی هەژمار", role: .destructive) { confirm = true }
            }
            .navigationTitle("Settings")
            .confirmationDialog("دڵنیایت؟", isPresented: $confirm) {
                Button("سڕینەوە", role: .destructive) { session.deleteAccount() }
            }
        }
    }
}

struct HomeView: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var store: GameStore
    @State private var playing: GameInfo?
    @AppStorage("skin") private var skin = 0
    @AppStorage("shirt") private var shirt = 2
    @AppStorage("pants") private var pants = 3
    @AppStorage("hat") private var hat = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        CharacterPreview(skin: skin, shirt: shirt, pants: pants, hat: hat)
                            .frame(width: 110, height: 130)
                        Text("سڵاو، \(session.user ?? "")!").font(.title2.bold())
                    }
                    Text("یارییەکان").font(.headline)
                    ScrollView(.horizontal) {
                        HStack(spacing: 12) {
                            ForEach(store.games) { g in
                                Button { playing = g } label: {
                                    VStack(alignment: .leading) {
                                        Rectangle().fill(g.color).frame(width: 140, height: 140)
                                        Text(g.name).font(.subheadline)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Home")
        }
        .fullScreenCover(item: $playing) { g in
            PlayView(game: g).environmentObject(store)
        }
    }
}
