import SwiftUI
import SceneKit

struct PlayView: View {
    let game: GameInfo
    @Environment(\.dismiss) private var dismiss
    @StateObject private var world = WorldController()
    @State private var buildMode = false
    @EnvironmentObject var store: GameStore
    @State private var message = ""
    @AppStorage("showChat") private var showChat = true
    @AppStorage("look") private var lookData = Data()
    @StateObject private var room = Room()
    @State private var shop = false
    @State private var owned: [String] = []
    @AppStorage("sensitivity") private var sensitivity = 1.0
    @AppStorage("shadows") private var shadows = true
    @State private var lastDrag: CGFloat = 0

    private let palette: [UIColor] = [.systemRed, .systemOrange, .systemYellow,
                                      .systemGreen, .systemBlue, .systemPurple]

    var body: some View {
        ZStack {
            SceneContainer(world: world).ignoresSafeArea()

            // Swipe on empty space to turn the camera.
            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
                .gesture(DragGesture()
                    .onChanged { v in
                        world.camYaw -= Float(v.translation.width - lastDrag) * 0.01 * Float(sensitivity)
                        lastDrag = v.translation.width
                    }
                    .onEnded { _ in lastDrag = 0 })

            VStack {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.title)
                    }
                    Text(game.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Spacer()
                    Button(buildMode ? "ساختن: کارا" : "ساختن") {
                        buildMode.toggle()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding()

                Text(room.status).font(.caption).foregroundStyle(.white)
                if showChat { chatBox }

                Spacer()

                HStack(alignment: .bottom) {
                    JoystickView { world.move = $0 }
                    Spacer()
                    VStack(spacing: 12) {
                        CircleButton(title: "لێدان", systemImage: "arrow.up") {
                            world.jumpRequested = true
                        }
                        if buildMode {
                            HStack(spacing: 8) {
                                ForEach(palette.indices, id: \.self) { i in
                                    Circle()
                                        .fill(Color(palette[i]))
                                        .frame(width: 26, height: 26)
                                        .onTapGesture { world.buildColor = palette[i] }
                                }
                            }
                            CircleButton(title: "دانان", systemImage: "plus") {
                                world.placeBlock()
                            }
                            CircleButton(title: "سڕینەوە", systemImage: "minus") {
                                world.removeBlock()
                            }
                        }
                    }
                }
                .padding()
            }
        }
        .onAppear {
            if game.cells.isEmpty {
                room.join(game.name, world, store)
            } else {
                world.load(game.cells)
                room.status = "Studio (تاقیکردنەوە)"
            }
            world.playerNode.geometry = nil
            let model = makeCharacter(Look.load(lookData))
            model.position.y = -0.8
            world.playerNode.addChildNode(model)
        }
        .overlay(alignment: .trailing) { itemButtons }
        .sheet(isPresented: $shop) { ShopView(world: world, owned: $owned) }
        .onAppear {
            world.setShadows(shadows)
            runScript(game.start, world) { shop = true }
        }
        .onDisappear { if game.cells.isEmpty { room.leave() } }
        .alert("بردتەوە! 🎉", isPresented: $world.won) {
            Button("دووبارە") { world.reset() }
        }
    }

    private var itemButtons: some View {
            VStack(spacing: 10) {
                ForEach(game.buttons) { b in
                    Button(b.title) { runScript(b.script, world) { shop = true } }
                }
                // Items bought in the shop can be used again.
                ForEach(owned.filter { $0 == "gun" || $0 == "car" }, id: \.self) { item in
                    Button(item == "gun" ? "🔫" : "🚗") { runScript(item, world) {} }
                }
                if game.cells.isEmpty { Button("🛒") { shop = true } }
            }
            .buttonStyle(.borderedProminent)
            .padding()
    }

    private var chatBox: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(store.messages.suffix(4)) { m in
                    Text("\(m.user): \(m.text)").font(.caption).foregroundStyle(.white)
                        .contextMenu {
                            Button("Block") { room.block(m.user) }
                            Button("Report", role: .destructive) { room.report(m) }
                        }
                }
                HStack {
                    TextField("چات...", text: $message)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { sendMessage() }
                    Button("ناردن") { sendMessage() }
                }
            }
            .padding(8)
            .frame(width: 260)
            .background(Color.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
            Spacer()
        }
        .padding(.horizontal)
    }

    private func sendMessage() {
        let t = message.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty { world.say(t); room.chat(String(t.prefix(100))) }
        store.send(message)
        message = ""
    }
}

struct SceneContainer: UIViewRepresentable {
    let world: WorldController

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = world.scene
        view.pointOfView = world.cameraNode
        view.delegate = world
        view.isPlaying = true
        view.preferredFramesPerSecond = 60
        view.antialiasingMode = .multisampling4X
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}
}

struct JoystickView: View {
    var onChange: (CGPoint) -> Void
    @State private var knob: CGSize = .zero
    private let radius: CGFloat = 60

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.15))
                .frame(width: 150, height: 150)
            Circle()
                .fill(Color.white.opacity(0.5))
                .frame(width: 60, height: 60)
                .offset(knob)
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    var t = value.translation
                    let d = hypot(t.width, t.height)
                    if d > radius {
                        t = CGSize(width: t.width / d * radius, height: t.height / d * radius)
                    }
                    knob = t
                    onChange(CGPoint(x: t.width / radius, y: -t.height / radius))
                }
                .onEnded { _ in
                    knob = .zero
                    onChange(.zero)
                }
        )
    }
}

struct CircleButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemImage).font(.title2)
                Text(title).font(.caption2)
            }
            .foregroundStyle(.white)
            .frame(width: 70, height: 70)
            .background(Color.white.opacity(0.2), in: Circle())
        }
    }
}
