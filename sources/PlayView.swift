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
    @AppStorage("skin") private var skin = 0
    @AppStorage("shirt") private var shirt = 2
    @AppStorage("pants") private var pants = 3
    @AppStorage("hat") private var hat = false

    private let palette: [UIColor] = [.systemRed, .systemOrange, .systemYellow,
                                      .systemGreen, .systemBlue, .systemPurple]

    var body: some View {
        ZStack {
            SceneContainer(world: world).ignoresSafeArea()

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

                if showChat { chatBox }

                Spacer()

                HStack(alignment: .bottom) {
                    JoystickView { p in
                        world.move = p
                        if p != .zero {
                            world.playerNode.eulerAngles.y = Float(atan2(p.x, -p.y))
                        }
                    }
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
            world.playerNode.geometry = nil
            world.playerNode.addChildNode(makeCharacter(skin: skin, shirt: shirt, pants: pants, hat: hat))
        }
        .alert("بردتەوە! 🎉", isPresented: $world.won) {
            Button("دووبارە") { world.reset() }
        }
    }

    private var chatBox: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(store.messages.suffix(4)) { m in
                    Text("\(m.user): \(m.text)").font(.caption).foregroundStyle(.white)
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
