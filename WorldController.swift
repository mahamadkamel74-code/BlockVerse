import SceneKit
import SwiftUI

final class WorldController: NSObject, ObservableObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let playerNode = SCNNode(geometry: SCNCapsule(capRadius: 0.3, height: 1.6))
    let cameraNode = SCNNode()

    @Published var won = false
    @Published var move = CGPoint.zero          // joystick: x right, y forward
    var jumpRequested = false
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
        var best: Float = 0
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
        grounded = true
        won = false
    }

    // MARK: - Frame update

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt = lastTime == 0 ? 0 : Float(min(time - lastTime, 0.05))
        lastTime = time
        guard dt > 0 else { return }

        // Horizontal movement, one axis at a time so walls slide.
        let mx = Float(move.x), mz = -Float(move.y)
        let len = sqrt(mx * mx + mz * mz)
        if len > 0.1 {
            let k = min(len, 1) * speed * dt
            let dx = mx / len, dz = mz / len
            facing = SIMD2(dx, dz)
            let nx = px + dx * k
            if !blockedAt(x: nx, z: pz) { px = nx }
            let nz = pz + dz * k
            if !blockedAt(x: px, z: nz) { pz = nz }
        }

        // Vertical movement: gravity and jumping.
        if jumpRequested && grounded {
            vy = jumpV
            grounded = false
        }
        jumpRequested = false
        vy += gravity * dt
        let ny = py + vy * dt
        let g = groundY()
        if vy <= 0 && ny <= g {
            py = g
            vy = 0
            grounded = true
        } else {
            py = ny
            grounded = false
        }

        if py < -15 { reset() }

        // Win check: standing on the goal block.
        if cells(px).contains(goal.x)
            && Int(round(pz)) == goal.z
            && py >= Float(goal.y + 1) - 0.05
            && !won {
            won = true
        }

        playerNode.position = SCNVector3(px, py + 0.8, pz)
        cameraNode.position = SCNVector3(px, py + 4, pz + 8)
        cameraNode.look(at: SCNVector3(px, py + 1, pz))
    }
}
