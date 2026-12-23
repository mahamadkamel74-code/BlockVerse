import SceneKit
import SwiftUI

final class WorldController: NSObject, ObservableObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let playerNode = SCNNode(geometry: SCNCapsule(capRadius: 0.3, height: 1.6))
    let cameraNode = SCNNode()

    @Published var won = false
    @Published var move = CGPoint.zero          // joystick: x right, y forward
    var jumpRequested = false
    var camYaw: Float = 0
    private var walk: Float = 0
    private var vx: Float = 0, vz: Float = 0
    private var bubble: SCNNode?
    var buildColor: UIColor = .systemBlue

    private var blocks: [SIMD3<Int>: SCNNode] = [:]
    private var goal = SIMD3<Int>(15, 3, -2)
    private var px: Float = 0, py: Float = 1, pz: Float = 0
    private var vy: Float = 0
    private var grounded = true
    private var facing = SIMD2<Float>(0, -1)
    private var lastTime: TimeInterval = 0
    var speed: Float = 4.5, jumpV: Float = 8.5
    private let gravity: Float = -22
    private var car: SCNNode?

    override init() {
        super.init()
        decorate()

        playerNode.geometry?.firstMaterial?.diffuse.contents = UIColor.white
        scene.rootNode.addChildNode(playerNode)

        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zFar = 200
        scene.rootNode.addChildNode(cameraNode)

        buildMap()
    }

    private func buildMap() {
        for x in -10..<10 {
            for z in -10..<10 { addBlock([x, 0, z], .systemGreen) }
        }
        // Simple obstacle course: rising platforms with pillars underneath.
        for i in 0..<6 {
            let x = 3 + i * 2, level = 1 + i / 2
            for y in 0...level { addBlock([x, y, -2], .systemBlue) }
        }
        addBlock(goal, .systemYellow)
        reset()
    }

    // MARK: - Blocks

    private func addBlock(_ c: SIMD3<Int>, _ color: UIColor) {
        guard blocks[c] == nil else { return }
        let box = SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0.03)
        // Ground blocks get grass on top and soil on the sides.
        if c.y == 0 {
            let soil = material(UIColor(red: 0.55, green: 0.38, blue: 0.22, alpha: 1))
            let grass = material(UIColor(red: 0.34, green: 0.68, blue: 0.26, alpha: 1))
            box.materials = [soil, soil, soil, soil, grass, soil]
        } else {
            box.materials = [material(color)]
        }
        let node = SCNNode(geometry: box)
        node.position = SCNVector3(Float(c.x), Float(c.y) + 0.5, Float(c.z))
        scene.rootNode.addChildNode(node)
        blocks[c] = node
    }

    private var materials: [UIColor: SCNMaterial] = [:]

    private func material(_ color: UIColor) -> SCNMaterial {
        if let m = materials[color] { return m }
        let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { c in
            color.setFill()
            c.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            for i in 0..<90 {
                UIColor(white: i % 2 == 0 ? 1 : 0, alpha: 0.07).setFill()
                c.fill(CGRect(x: i * 37 % 61, y: i * 23 % 59, width: 3, height: 3))
            }
        }
        let m = SCNMaterial()
        m.diffuse.contents = image
        materials[color] = m
        return m
    }

    private func decorate() {
        let sky = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 512)).image { c in
            let colors = [UIColor(red: 0.22, green: 0.48, blue: 0.95, alpha: 1).cgColor,
                          UIColor(red: 0.82, green: 0.93, blue: 1, alpha: 1).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: nil, colors: colors, locations: nil) {
                c.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: 512), options: [])
            }
        }
        scene.background.contents = sky
        scene.fogColor = UIColor(red: 0.75, green: 0.88, blue: 1, alpha: 1)
        scene.fogStartDistance = 28
        scene.fogEndDistance = 75

        let sun = SCNNode()
        let light = SCNLight()
        light.type = .directional
        light.intensity = 850
        light.color = UIColor(red: 1, green: 0.96, blue: 0.88, alpha: 1)
        light.castsShadow = true
        light.shadowMapSize = CGSize(width: 2048, height: 2048)
        light.shadowSampleCount = 8
        light.shadowRadius = 4
        light.shadowColor = UIColor(white: 0, alpha: 0.4)
        light.orthographicScale = 22
        sun.light = light
        sun.position = SCNVector3(8, 20, 10)
        sun.eulerAngles = SCNVector3(-1.0, 0.6, 0)
        scene.rootNode.addChildNode(sun)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 450
        scene.rootNode.addChildNode(ambient)

        func add(_ g: SCNGeometry, _ color: UIColor, _ x: Float, _ y: Float, _ z: Float) -> SCNNode {
            g.firstMaterial?.diffuse.contents = color
            let n = SCNNode(geometry: g)
            n.position = SCNVector3(x, y, z)
            scene.rootNode.addChildNode(n)
            return n
        }
        let leaf = UIColor(red: 0.16, green: 0.52, blue: 0.2, alpha: 1)
        for (x, z) in [(-9, -9), (-9, -3), (-9, 5), (-4, -9), (3, -9), (8, 7), (-6, 8), (7, -8)] {
            let fx = Float(x), fz = Float(z)
            _ = add(SCNCylinder(radius: 0.22, height: 1.6), .brown, fx, 1.8, fz)
            _ = add(SCNSphere(radius: 0.95), leaf, fx, 3.0, fz)
            _ = add(SCNSphere(radius: 0.65), leaf, fx + 0.4, 3.6, fz + 0.2)
        }
        for i in 0..<9 {
            let x = Float(i * 13 % 50) - 25, z = Float(i * 29 % 40) - 35
            let cloud = add(SCNSphere(radius: 2), .white, x, 13 + Float(i % 3), z)
            cloud.scale = SCNVector3(1.8, 0.5, 1)
            cloud.geometry?.firstMaterial?.lightingModel = .constant
            cloud.castsShadow = false
        }
    }

    // MARK: - Items

    func setShadows(_ on: Bool) {
        scene.rootNode.childNodes.forEach { if $0.light?.type == .directional { $0.light?.castsShadow = on } }
    }

    // Fires a ball forward and breaks the first built block it meets.
    func shoot() {
        let ball = SCNNode(geometry: SCNSphere(radius: 0.15))
        ball.geometry?.firstMaterial?.emission.contents = UIColor.orange
        ball.position = SCNVector3(px, py + 1, pz)
        scene.rootNode.addChildNode(ball)
        var end = SIMD3<Float>(px, py + 1, pz)
        var hit: SIMD3<Int>?
        for step in 1...24 where hit == nil {
            let d = Float(step) * 0.5
            end = SIMD3(px + facing.x * d, py + 1, pz + facing.y * d)
            let c = SIMD3(Int(round(end.x)), Int(floor(end.y)), Int(round(end.z)))
            if blocks[c] != nil && c.y > 0 && c != goal { hit = c }
        }
        let fly = SCNAction.move(to: SCNVector3(end.x, end.y, end.z), duration: 0.2)
        ball.runAction(.sequence([fly, .removeFromParentNode()])) {
            DispatchQueue.main.async {
                if let hit { self.deleteBlock(hit); self.colorIndex[hit] = nil }
            }
        }
        Sounds.play(Sounds.jump)
    }

    func toggleCar() {
        if let c = car {
            c.removeFromParentNode()
            car = nil
            speed = 4.5
            return
        }
        let root = SCNNode()
        func part(_ g: SCNGeometry, _ color: UIColor, _ x: Float, _ y: Float, _ z: Float) -> SCNNode {
            g.firstMaterial?.diffuse.contents = color
            let n = SCNNode(geometry: g)
            n.position = SCNVector3(x, y, z)
            root.addChildNode(n)
            return n
        }
        _ = part(SCNBox(width: 1.1, height: 0.35, length: 1.8, chamferRadius: 0.15), .systemRed, 0, -0.35, 0)
        _ = part(SCNBox(width: 1, height: 0.2, length: 0.1, chamferRadius: 0.05), .cyan, 0, -0.05, 0.55)
        for x: Float in [-0.6, 0.6] {
            for z: Float in [-0.6, 0.6] {
                part(SCNCylinder(radius: 0.25, height: 0.18), .black, x, -0.55, z).eulerAngles.z = .pi / 2
            }
        }
        playerNode.addChildNode(root)
        car = root
        speed = 11
    }

    // MARK: - Studio

    private var colorIndex: [SIMD3<Int>: Int] = [:]

    func cell(of node: SCNNode) -> Cell? {
        guard let p = blocks.first(where: { $0.value === node })?.key else { return nil }
        return Cell(x: p.x, y: p.y, z: p.z, color: colorIndex[p] ?? 0)
    }
    func place(_ c: Cell) {
        let p = SIMD3(c.x, c.y, c.z)
        guard (-10..<10).contains(c.x), (-10..<10).contains(c.z), (1...12).contains(c.y),
              avatarColors.indices.contains(c.color), colorIndex.count < 1500, blocks[p] == nil else { return }
        addBlock(p, avatarColors[c.color])
        colorIndex[p] = c.color
    }
    func remove(_ c: Cell) {
        guard c.y > 0 else { return }
        deleteBlock(SIMD3(c.x, c.y, c.z))
        colorIndex[SIMD3(c.x, c.y, c.z)] = nil
    }
    func paint(_ c: Cell, _ color: Int) {
        guard c.y > 0 else { return }
        remove(c)
        place(Cell(x: c.x, y: c.y, z: c.z, color: color))
    }
    func export() -> [Cell] {
        colorIndex.map { Cell(x: $0.key.x, y: $0.key.y, z: $0.key.z, color: $0.value) }
    }
    // Replaces the default obstacle course with a Studio map.
    func load(_ cells: [Cell]) {
        for p in Array(blocks.keys) where p.y > 0 { deleteBlock(p) }
        colorIndex = [:]
        goal = SIMD3(0, -999, 0)
        cells.forEach { place($0) }
    }

    private func deleteBlock(_ c: SIMD3<Int>) {
        blocks[c]?.removeFromParentNode()
        blocks[c] = nil
    }

    private func solid(_ x: Int, _ y: Int, _ z: Int) -> Bool {
        blocks[SIMD3(x, y, z)] != nil
    }

    private func frontCell() -> SIMD3<Int> {
        SIMD3(Int(round(px + facing.x * 1.5)),
              Int(floor(py + 0.2)),
              Int(round(pz + facing.y * 1.5)))
    }

    func placeBlock() {
        let c = frontCell()
        // Never place a block on the player's own column.
        guard c.x != Int(round(px)) || c.z != Int(round(pz)) else { return }
        addBlock(c, buildColor)
    }

    func removeBlock() {
        let f = frontCell()
        for y in stride(from: f.y + 1, through: 0, by: -1) {
            let c = SIMD3(f.x, y, f.z)
            if blocks[c] != nil && c != goal {
                deleteBlock(c)
                return
            }
        }
    }

    // MARK: - Physics helpers

    private func cells(_ v: Float) -> [Int] {
        let a = Int(round(v - 0.3)), b = Int(round(v + 0.3))
        return a == b ? [a] : [a, b]
    }

    private func blockedAt(x: Float, z: Float) -> Bool {
        let bodyY = Int(floor(py + 0.2))
        for cx in cells(x) {
            for cz in cells(z) {
                if solid(cx, bodyY, cz) || solid(cx, bodyY + 1, cz) { return true }
            }
        }
        return false
    }

    private func groundY() -> Float {
        var best: Float = -100
        for cx in cells(px) {
            for cz in cells(pz) {
                var y = Int(floor(py - 0.6))
                while y >= 0 {
                    if solid(cx, y, cz) {
                        best = max(best, Float(y + 1))
                        break
                    }
                    y -= 1
                }
            }
        }
        return best
    }

    func reset() {
        px = 0; py = 1; pz = 0
        vy = 0
        vx = 0; vz = 0
        grounded = true
        won = false
    }

    // MARK: - Character

    private func animate(_ s: Float) {
        func turn(_ name: String, _ angle: Float) {
            playerNode.childNode(withName: name, recursively: true)?.eulerAngles.x = angle
        }
        let swing = grounded ? s * 0.8 : 0
        turn("legL", swing); turn("legR", -swing)
        turn("armL", grounded ? -swing : -2.8); turn("armR", grounded ? swing : -2.8)
        turn("kneeL", max(0, -swing)); turn("kneeR", max(0, swing))
        turn("elbowL", -abs(swing) * 0.6); turn("elbowR", -abs(swing) * 0.6)
    }

    func say(_ text: String) {
        bubble?.removeFromParentNode()
        let size = CGSize(width: 512, height: 128)
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            UIColor.white.setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 40).fill()
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            style.lineBreakMode = .byTruncatingTail
            (text as NSString).draw(in: CGRect(x: 20, y: 34, width: 472, height: 64), withAttributes: [
                .font: UIFont.systemFont(ofSize: 44), .foregroundColor: UIColor.black,
                .paragraphStyle: style])
        }
        let plane = SCNPlane(width: 2.4, height: 0.6)
        plane.firstMaterial?.diffuse.contents = image
        plane.firstMaterial?.lightingModel = .constant
        let node = SCNNode(geometry: plane)
        node.position = SCNVector3(0, 1.8, 0)
        node.constraints = [SCNBillboardConstraint()]
        node.runAction(.sequence([.wait(duration: 6), .removeFromParentNode()]))
        playerNode.addChildNode(node)
        bubble = node
    }

    // MARK: - Frame update

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt = lastTime == 0 ? 0 : Float(min(time - lastTime, 0.05))
        lastTime = time
        guard dt > 0 else { return }

        // Joystick input is relative to where the camera looks.
        let ix = Float(move.x), iy = Float(move.y)
        let mx = ix * cos(camYaw) - iy * sin(camYaw)
        let mz = -ix * sin(camYaw) - iy * cos(camYaw)
        let len = sqrt(mx * mx + mz * mz)

        // Momentum: speed up and slow down gradually, with less control in the air.
        let scale = len > 0.1 ? speed * min(len, 1) / len : 0
        let grip = min(1, dt * (grounded ? 14 : 4))
        vx += (mx * scale - vx) * grip
        vz += (mz * scale - vz) * grip
        if len > 0.1 {
            facing = SIMD2(mx / len, mz / len)
            playerNode.eulerAngles.y = atan2(mx, mz)
            let before = Int(walk / .pi)
            walk += dt * 10
            if grounded && Int(walk / .pi) != before { Sounds.play(Sounds.step) }
        }
        let nx = px + vx * dt
        if blockedAt(x: nx, z: pz) { vx = 0 } else { px = nx }
        let nz = pz + vz * dt
        if blockedAt(x: px, z: nz) { vz = 0 } else { pz = nz }

        // Vertical movement: gravity and jumping.
        if jumpRequested && grounded {
            vy = jumpV
            Sounds.play(Sounds.jump)
            grounded = false
        }
        jumpRequested = false
        vy += gravity * dt
        var ny = py + vy * dt
        // Hit your head on a block above.
        let headY = Int(floor(ny + 1.6))
        if vy > 0 && cells(px).contains(where: { x in cells(pz).contains { solid(x, headY, $0) } }) {
            vy = 0
            ny = py
        }
        let g = groundY()
        if vy <= 0 && ny <= g {
            if vy < -5 { Sounds.play(Sounds.land) }
            py = g
            vy = 0
            grounded = true
        } else {
            py = ny
            grounded = false
        }

        if py < -15 {
            Sounds.play(Sounds.fall)
            reset()
        }

        // Win check: standing on the goal block.
        if cells(px).contains(goal.x)
            && Int(round(pz)) == goal.z
            && py >= Float(goal.y + 1) - 0.05
            && !won {
            won = true
        }

        animate(len > 0.1 ? sin(walk) : 0)
        playerNode.position = SCNVector3(px, py + 0.8, pz)
        cameraNode.position = SCNVector3(px + 8 * sin(camYaw), py + 4, pz + 8 * cos(camYaw))
        cameraNode.eulerAngles = SCNVector3(-atan2(3, 8), camYaw, 0)
    }
}
