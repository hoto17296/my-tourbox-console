import Foundation

/// The part of the Lightroom API that syncing needs.
protocol Adjuster {
    func getValue(_ parameter: String) async throws -> Double?
    func adjust(_ parameter: String, by delta: Double) async throws
}

/// Messages that act on the app rather than on a slider.
enum LightroomCommand: Equatable {
    case showGrid, showLoupe, nextPhoto, previousPhoto, toggleReject
}

/// The part of the Lightroom API that the deck needs.
protocol LightroomConnection: Adjuster, AnyObject {
    var onClose: (() -> Void)? { get set }
    func connect() async throws
    func close()
    func perform(_ command: LightroomCommand) async throws
}

struct LightroomError: LocalizedError {
    let errorDescription: String?
    init(_ message: LocalizedStringResource) { errorDescription = String(localized: message) }
}

/// Minimal client for Lightroom's External Controller WebSocket API.
/// The protocol is undocumented; see AGENTS.md in hoto17296/lightroom-deck.
final class LightroomClient: LightroomConnection {
    var onClose: (() -> Void)?

    private struct Answer {
        let success: Bool
        let value: Double?
    }

    private static let guidKey = "lightroom-client-guid"

    private let socket: URLSessionWebSocketTask
    private var pending: [String: CheckedContinuation<Answer, Error>] = [:]
    private var isClosed = false

    init(url: URL = URL(string: "ws://localhost:7682")!) {
        var request = URLRequest(url: url)
        request.timeoutInterval = 150  // longer than the wait for pairing
        socket = URLSession.shared.webSocketTask(with: request)
    }

    /// Opens the socket and registers (pairs) with Lightroom.
    func connect() async throws {
        socket.resume()
        Task { await receive() }
        // The user may take a while to click "Pair" in Lightroom.
        let params = ["my-tourbox-console", "0.1.0", Self.clientGUID]
        let answer = try await send("register", params, timeout: .seconds(120))
        guard answer.success else { throw LightroomError("Lightroom rejected the pairing") }
    }

    /// Requests still waiting for an answer fail with CancellationError.
    func close() { close(CancellationError()) }

    /// Returns nil when no photo is open for editing (Lightroom answers with `{}`).
    func getValue(_ parameter: String) async throws -> Double? {
        let answer = try await send("getValue", [parameter])
        return answer.success ? answer.value : nil
    }

    /// Changes a parameter by a relative amount. The API has no known absolute setter.
    func adjust(_ parameter: String, by delta: Double) async throws {
        guard delta != 0 else { return }
        let answer = try await send(delta > 0 ? "increment" : "decrement", [parameter, abs(delta)])
        guard answer.success else { throw LightroomError("Could not change \(parameter)") }
    }

    func perform(_ command: LightroomCommand) async throws {
        let (message, params): (String, [Any]) = switch command {
        case .showGrid: ("showView", ["dynamic_grid"])
        case .showLoupe: ("showView", ["loupe"])
        case .nextPhoto: ("nextPhoto", [NSNull()])
        case .previousPhoto: ("previousPhoto", [NSNull()])
        case .toggleReject: ("flagRejectToggle", [NSNull()])
        }
        let answer = try await send(message, params)
        guard answer.success else { throw LightroomError("Lightroom could not do this (\(message))") }
    }

    /// Reused across launches so that Lightroom can remember the pairing.
    private static var clientGUID: String {
        if let saved = UserDefaults.standard.string(forKey: guidKey) { return saved }
        let guid = UUID().uuidString.lowercased()
        UserDefaults.standard.set(guid, forKey: guidKey)
        return guid
    }

    private func send(_ message: String, _ params: [Any], timeout: Duration = .seconds(5)) async throws -> Answer {
        guard !isClosed else { throw LightroomError("Not connected to Lightroom") }
        let id = UUID().uuidString
        let body: [String: Any] = ["requestId": id, "object": NSNull(), "params": params, "message": message]
        let text = String(decoding: try JSONSerialization.data(withJSONObject: body), as: UTF8.self)

        let timer = Task {
            try await Task.sleep(for: timeout)
            pending.removeValue(forKey: id)?.resume(throwing: LightroomError("Lightroom is not responding (\(message))"))
        }
        defer { timer.cancel() }

        return try await withCheckedThrowingContinuation { continuation in
            pending[id] = continuation
            Task {
                do { try await socket.send(.string(text)) } catch { close(error) }
            }
        }
    }

    private func receive() async {
        do {
            while true {
                let data = switch try await socket.receive() {
                case .string(let text): Data(text.utf8)
                case .data(let data): data
                @unknown default: Data()
                }
                handle(data)
            }
        } catch {
            close(error)
        }
    }

    private func handle(_ data: Data) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if json["message"] as? String == "close" {
            return close(LightroomError("The connection to Lightroom was closed"))
        }
        guard let id = json["requestId"] as? String, let continuation = pending.removeValue(forKey: id) else { return }
        let value = (json["response"] as? [Any])?.first as? Double
        continuation.resume(returning: Answer(success: json["success"] as? Bool ?? false, value: value))
    }

    private func close(_ error: Error) {
        guard !isClosed else { return }
        isClosed = true
        socket.cancel(with: .normalClosure, reason: nil)
        let waiting = pending.values
        pending.removeAll()
        for continuation in waiting { continuation.resume(throwing: error) }
        onClose?()
    }
}
