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
    private let goal = SIMD3<Int>(15, 3, -2)
    private var px: Float = 0, py: Float = 1, pz: Float = 0
    private var vy: Float = 0
    private var grounded = true
    private var facing = SIMD2<Float>(0, -1)
    private var lastTime: TimeInterval = 0
    private let speed: Float = 4.5, gravity: Float = -22, jumpV: Float = 8.5

    override init() {
        super.init()
        scene.background.contents = UIColor(red: 0.55, green: 0.8, blue: 1, alpha: 1)

        playerNode.geometry?.firstMaterial?.diffuse.contents = UIColor.white
        scene.rootNode.addChildNode(playerNode)

        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zFar = 200
        scene.rootNode.addChildNode(cameraNode)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .omni
        sun.position = SCNVector3(5, 20, 10)
        scene.rootNode.addChildNode(sun)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 400
        scene.rootNode.addChildNode(ambient)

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
        box.firstMaterial?.diffuse.contents = color
        let node = SCNNode(geometry: box)
        node.position = SCNVector3(Float(c.x), Float(c.y) + 0.5, Float(c.z))
        scene.rootNode.addChildNode(node)
        blocks[c] = node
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
