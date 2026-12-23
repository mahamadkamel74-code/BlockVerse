import SwiftUI
import SceneKit

@MainActor
final class Room: ObservableObject {
    @Published var status = "پەیوەست دەبێت..."
    private var socket: URLSessionWebSocketTask?
    private var tasks: [Task<Void, Never>] = []
    private var others: [String: (node: SCNNode, seen: Date)] = [:]
    private let sid = UUID().uuidString
    private var topic = "", game = "", ref = 0
    private var failed = false
    private weak var world: WorldController?
    private weak var store: GameStore?
    private var name: String { UserDefaults.standard.string(forKey: "sb_user") ?? "?" }
    private var blocked: [String] { UserDefaults.standard.stringArray(forKey: "blocked") ?? [] }

    func join(_ game: String, _ world: WorldController, _ store: GameStore) {
        self.game = game; self.world = world; self.store = store
        topic = "realtime:game-" + game.replacingOccurrences(of: " ", with: "-")
        tasks.append(Task {
            while !Task.isCancelled {
                // This request also refreshes an expired login token.
                _ = try? await API.send("POST", "/rest/v1/rpc/set_presence", ["g": game])
                if Task.isCancelled { break }
                if socket == nil { connect() } else { push("phoenix", "heartbeat", [:]) }
                try? await Task.sleep(nanoseconds: 20_000_000_000)
            }
        })
        tasks.append(Task {
            while !Task.isCancelled {
                sendState()
                try? await Task.sleep(nanoseconds: 150_000_000)
            }
        })
    }

    func leave() {
        broadcast("bye", ["sid": sid])
        tasks.forEach { $0.cancel() }
        tasks = []
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        Task { _ = try? await API.send("POST", "/rest/v1/rpc/set_presence", ["g": NSNull()]) }
    }

    private func connect() {
        let url = API.base.replacingOccurrences(of: "https", with: "wss")
            + "/realtime/v1/websocket?apikey=\(API.key)&vsn=1.0.0"
        let ws = URLSession.shared.webSocketTask(with: URL(string: url)!)
        socket = ws
        failed = false
        ws.resume()
        push(topic, "phx_join", [
            "config": ["private": true, "broadcast": ["self": false]],
            "access_token": UserDefaults.standard.string(forKey: "sb_token") ?? ""])
        tasks.append(Task {
            while let message = try? await ws.receive() {
                if case .string(let text) = message { handle(text) }
            }
            if socket === ws { socket = nil; status = "پچڕا، دووبارە هەوڵ دەدات..." }
        })
    }

    private func push(_ topic: String, _ event: String, _ payload: [String: Any]) {
        ref += 1
        let m: [String: Any] = ["topic": topic, "event": event, "payload": payload, "ref": "\(ref)"]
        if let d = try? JSONSerialization.data(withJSONObject: m) {
            socket?.send(.string(String(decoding: d, as: UTF8.self))) { _ in }
        }
    }

    private func broadcast(_ event: String, _ data: [String: Any]) {
        push(topic, "broadcast", ["type": "broadcast", "event": event, "payload": data])
    }

    private func sendState() {
        guard let p = world?.playerNode else { return }
        let look = UserDefaults.standard.data(forKey: "look").map { $0.base64EncodedString() } ?? ""
        broadcast("move", ["sid": sid, "name": name, "look": look,
                           "x": p.position.x, "y": p.position.y - 0.8, "z": p.position.z,
                           "a": p.eulerAngles.y])
        for (id, o) in others where Date().timeIntervalSince(o.seen) > 4 { drop(id) }
        let online = "ئۆنلاین: \(others.count + 1) یاریزان"
        if socket != nil && !failed && status != online { status = online }
    }

    func chat(_ text: String) {
        broadcast("chat", ["sid": sid, "name": name, "text": text])
    }

    private func drop(_ id: String) {
        others[id]?.node.removeFromParentNode()
        others[id] = nil
    }

    private func handle(_ text: String) {
        guard let m = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
              let outer = m["payload"] as? [String: Any] else { return }
        if outer["status"] as? String == "error" {
            failed = true
            status = "هەڵەی سێرڤەر: SQL ی نوێ Run بکە"
            return
        }
        guard m["event"] as? String == "broadcast",
              let event = outer["event"] as? String,
              let d = outer["payload"] as? [String: Any],
              let id = d["sid"] as? String else { return }
        if event == "bye" { drop(id); return }
        let who = String((d["name"] as? String ?? "?").prefix(20))
        if blocked.contains(who) { drop(id); return }
        if event == "chat", let t = d["text"] as? String {
            let short = String(t.prefix(100))
            store?.messages.append(ChatMessage(user: who, text: short))
            if let node = others[id]?.node {
                node.childNode(withName: "bubble", recursively: false)?.removeFromParentNode()
                let b = label(short, y: 2.6)
                b.name = "bubble"
                b.runAction(.sequence([.wait(duration: 6), .removeFromParentNode()]))
                node.addChildNode(b)
            }
            return
        }
        guard event == "move", let x = d["x"] as? Double, let y = d["y"] as? Double,
              let z = d["z"] as? Double, let a = d["a"] as? Double else { return }
        let position = SCNVector3(Float(x), Float(y), Float(z))
        if others[id] == nil {
            guard others.count < 20, let scene = world?.scene else { return }
            let data = Data(base64Encoded: d["look"] as? String ?? "") ?? Data()
            let safe = Profile(id: "", username: "", created_at: "", look: Look.load(data)).safeLook
            let node = SCNNode()
            node.addChildNode(makeCharacter(safe))
            node.addChildNode(label(who, y: 2.2))
            node.position = position
            scene.rootNode.addChildNode(node)
            others[id] = (node, Date())
        }
        guard let node = others[id]?.node else { return }
        others[id]?.seen = Date()
        let moving = abs(node.position.x - position.x) + abs(node.position.z - position.z) > 0.03
        let swing = moving ? Float(sin(Date().timeIntervalSince1970 * 10)) * 0.8 : 0
        for (limb, angle) in [("legL", swing), ("legR", -swing), ("armL", -swing), ("armR", swing)] {
            node.childNode(withName: limb, recursively: true)?.eulerAngles.x = angle
        }
        node.childNodes.first?.eulerAngles.y = Float(a)
        node.runAction(.move(to: position, duration: 0.15), forKey: "move")
    }

    private func label(_ text: String, y: Float) -> SCNNode {
        let size = CGSize(width: 512, height: 96)
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            UIColor.black.withAlphaComponent(0.5).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 30).fill()
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            style.lineBreakMode = .byTruncatingTail
            (text as NSString).draw(in: CGRect(x: 16, y: 22, width: 480, height: 60), withAttributes: [
                .font: UIFont.boldSystemFont(ofSize: 40), .foregroundColor: UIColor.white,
                .paragraphStyle: style])
        }
        let plane = SCNPlane(width: 1.8, height: 0.34)
        plane.firstMaterial?.diffuse.contents = image
        plane.firstMaterial?.lightingModel = .constant
        let n = SCNNode(geometry: plane)
        n.position = SCNVector3(0, y, 0)
        n.constraints = [SCNBillboardConstraint()]
        return n
    }

    func block(_ who: String) {
        UserDefaults.standard.set(blocked + [who], forKey: "blocked")
        store?.messages.removeAll { $0.user == who }
    }

    func report(_ m: ChatMessage) {
        Task { _ = try? await API.send("POST", "/rest/v1/reports", ["reported": m.user, "message": m.text]) }
        block(m.user)
    }
}
