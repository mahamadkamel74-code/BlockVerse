import SwiftUI
import SceneKit

let avatarColors: [UIColor] = [.systemYellow, .systemRed, .systemBlue, .systemGreen,
                               .systemBrown, .systemGray, .black, .white]

struct Look: Codable, Equatable {
    var r15 = false
    var skin = 0, shirt = 2, pants = 3, shoes = 6, hairColor = 4
    var hair = 1, hat = 0, tshirt = 0
    var height = 1.0, width = 1.0

    static func load(_ data: Data) -> Look {
        (try? JSONDecoder().decode(Look.self, from: data)) ?? Look()
    }
}

// Feet are at y = 0.
func makeCharacter(_ l: Look) -> SCNNode {
    let root = SCNNode()
    @discardableResult
    func box(_ p: SCNNode, _ w: CGFloat, _ h: CGFloat, _ d: CGFloat,
             _ x: Float, _ y: Float, _ z: Float, _ c: UIColor) -> SCNNode {
        let g = SCNBox(width: w, height: h, length: d, chamferRadius: 0.03)
        g.firstMaterial?.diffuse.contents = c
        let n = SCNNode(geometry: g)
        n.position = SCNVector3(x, y, z)
        p.addChildNode(n)
        return n
    }
    func joint(_ p: SCNNode, _ name: String, _ x: Float, _ y: Float) -> SCNNode {
        let n = SCNNode()
        n.name = name
        n.position = SCNVector3(x, y, 0)
        p.addChildNode(n)
        return n
    }
    let skin = avatarColors[l.skin], shirt = avatarColors[l.shirt]
    let pants = avatarColors[l.pants], shoes = avatarColors[l.shoes]
    for (s, side) in [("L", Float(-1)), ("R", Float(1))] {
        let leg = joint(root, "leg" + s, side * 0.142, 0.6)
        let arm = joint(root, "arm" + s, side * 0.425, 1.19)
        if l.r15 {
            box(leg, 0.27, 0.31, 0.29, 0, -0.145, 0, pants)
            let knee = joint(leg, "knee" + s, 0, -0.3)
            box(knee, 0.27, 0.2, 0.29, 0, -0.1, 0, pants)
            box(knee, 0.28, 0.1, 0.33, 0, -0.25, 0.04, shoes)
            box(arm, 0.26, 0.3, 0.29, 0, -0.14, 0, shirt)
            let elbow = joint(arm, "elbow" + s, 0, -0.29)
            box(elbow, 0.25, 0.28, 0.28, 0, -0.14, 0, skin)
        } else {
            box(leg, 0.275, 0.52, 0.29, 0, -0.25, 0, pants)
            box(leg, 0.28, 0.1, 0.33, 0, -0.55, 0.03, shoes)
            box(arm, 0.27, 0.27, 0.29, 0, -0.13, 0, shirt)
            box(arm, 0.26, 0.33, 0.28, 0, -0.43, 0, skin)
        }
    }
    box(root, 0.57, 0.6, 0.3, 0, 0.9, 0, shirt)
    // Rounded head with a drawn face.
    let head = box(root, 0.44, 0.43, 0.43, 0, 1.43, 0, skin)
    (head.geometry as? SCNBox)?.chamferRadius = 0.13
    let face = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128)).image { c in
        UIColor(white: 0.08, alpha: 1).set()
        for x in [38, 76] { c.cgContext.fillEllipse(in: CGRect(x: x, y: 38, width: 14, height: 24)) }
        let smile = UIBezierPath()
        smile.move(to: CGPoint(x: 36, y: 82))
        smile.addQuadCurve(to: CGPoint(x: 92, y: 82), controlPoint: CGPoint(x: 64, y: 112))
        smile.lineWidth = 7
        smile.lineCapStyle = .round
        smile.stroke()
    }
    let facePlane = SCNPlane(width: 0.34, height: 0.34)
    facePlane.firstMaterial?.diffuse.contents = face
    let faceNode = SCNNode(geometry: facePlane)
    faceNode.position = SCNVector3(0, 1.42, 0.218)
    root.addChildNode(faceNode)

    let hair = avatarColors[l.hairColor]
    if l.hair > 0 {
        box(root, 0.46, 0.12, 0.46, 0, 1.67, 0, hair)
        box(root, 0.46, l.hair == 2 ? 0.55 : 0.25, 0.08, 0, l.hair == 2 ? 1.38 : 1.53, -0.23, hair)
    }
    if l.hat == 1 {
        box(root, 0.48, 0.14, 0.48, 0, 1.75, 0, .systemRed)
        box(root, 0.4, 0.04, 0.22, 0, 1.69, 0.32, .systemRed)
    } else if l.hat == 2 {
        box(root, 0.62, 0.05, 0.62, 0, 1.73, 0, .black)
        box(root, 0.38, 0.34, 0.38, 0, 1.92, 0, .black)
    }
    if l.tshirt > 0 {
        let text = ["★", "♥", "⚡"][l.tshirt - 1] as NSString
        let image = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128)).image { _ in
            text.draw(at: CGPoint(x: 20, y: 5), withAttributes: [
                .font: UIFont.systemFont(ofSize: 96), .foregroundColor: UIColor.systemOrange])
        }
        let plane = SCNPlane(width: 0.34, height: 0.34)
        plane.firstMaterial?.diffuse.contents = image
        let n = SCNNode(geometry: plane)
        n.position = SCNVector3(0, 0.92, 0.155)
        root.addChildNode(n)
    }
    root.scale = SCNVector3(Float(l.width), Float(l.height), Float(l.width))
    return root
}

struct CharacterPreview: UIViewRepresentable {
    let look: Look

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.backgroundColor = .clear
        v.autoenablesDefaultLighting = true
        v.allowsCameraControl = true
        return v
    }
    func updateUIView(_ v: SCNView, context: Context) {
        let scene = SCNScene()
        scene.rootNode.addChildNode(makeCharacter(look))
        let cam = SCNNode()
        cam.camera = SCNCamera()
        cam.position = SCNVector3(0, 1.1, 3.8)
        scene.rootNode.addChildNode(cam)
        v.scene = scene
        v.pointOfView = cam
    }
}

struct AvatarView: View {
    @AppStorage("look") private var data = Data()
    @State private var look = Look()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                CharacterPreview(look: look).frame(height: 260)
                Form {
                    Picker("جۆر", selection: $look.r15) {
                        Text("R6").tag(false)
                        Text("R15").tag(true)
                    }.pickerStyle(.segmented)
                    Section("باڵا و پانی") {
                        Slider(value: $look.height, in: 0.8...1.2)
                        Slider(value: $look.width, in: 0.8...1.2)
                    }
                    Picker("Classic T-Shirt", selection: $look.tshirt) {
                        Text("هیچ").tag(0); Text("★").tag(1); Text("♥").tag(2); Text("⚡").tag(3)
                    }
                    Picker("Hair", selection: $look.hair) {
                        Text("هیچ").tag(0); Text("کورت").tag(1); Text("درێژ").tag(2)
                    }
                    Picker("Hat", selection: $look.hat) {
                        Text("هیچ").tag(0); Text("Cap").tag(1); Text("Top hat").tag(2)
                    }
                    row("پێست", $look.skin)
                    row("Shirt", $look.shirt)
                    row("Classic Pants", $look.pants)
                    row("Shoes", $look.shoes)
                    row("ڕەنگی قژ", $look.hairColor)
                }
            }
            .navigationTitle("Avatar")
        }
        .onAppear { look = Look.load(data) }
        .onChange(of: look) { new in
            if let d = try? JSONEncoder().encode(new) { data = d }
        }
    }
    func row(_ title: String, _ value: Binding<Int>) -> some View {
        VStack(alignment: .leading) {
            Text(title)
            HStack {
                ForEach(avatarColors.indices, id: \.self) { i in
                    Circle().fill(Color(avatarColors[i]))
                        .frame(width: 28, height: 28)
                        .overlay(Circle().stroke(value.wrappedValue == i ? Color.accentColor : Color.gray,
                                                 lineWidth: value.wrappedValue == i ? 4 : 1))
                        .onTapGesture { value.wrappedValue = i }
                }
            }
        }
    }
}
