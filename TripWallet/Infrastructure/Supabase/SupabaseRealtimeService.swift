import Foundation

final class SupabaseRealtimeService: RealtimeSubscriptionService {
    private let configuration: SupabaseConfiguration
    private let urlSession: URLSession

    init(configuration: SupabaseConfiguration, urlSession: URLSession = .shared) {
        self.configuration = configuration
        self.urlSession = urlSession
    }

    func subscribe(to descriptors: [RealtimeChannelDescriptor], accessToken: String) -> AsyncStream<Void> {
        AsyncStream { continuation in
            let client = SupabaseRealtimeClient(
                configuration: configuration,
                urlSession: urlSession,
                descriptors: descriptors,
                accessToken: accessToken,
                onChange: {
                    continuation.yield(())
                },
                onFinish: {
                    continuation.finish()
                }
            )

            client.start()

            continuation.onTermination = { _ in
                client.stop()
            }
        }
    }

    func tripUpdatesDescriptor(tripID: TripID) -> RealtimeChannelDescriptor {
        RealtimeChannelDescriptor(topic: "trip:\(tripID):updates", schema: "public", table: "trips", filter: "id=eq.\(tripID)")
    }

    func memberChangesDescriptor(tripID: TripID) -> RealtimeChannelDescriptor {
        RealtimeChannelDescriptor(topic: "trip:\(tripID):members", schema: "public", table: "trip_members", filter: "trip_id=eq.\(tripID)")
    }

    func expenseCreationDescriptor(tripID: TripID) -> RealtimeChannelDescriptor {
        RealtimeChannelDescriptor(topic: "trip:\(tripID):expense-creations", schema: "public", table: "expenses", filter: "trip_id=eq.\(tripID)")
    }

    func expenseUpdatesDescriptor(tripID: TripID) -> RealtimeChannelDescriptor {
        RealtimeChannelDescriptor(topic: "trip:\(tripID):expense-updates", schema: "public", table: "expenses", filter: "trip_id=eq.\(tripID)")
    }

    func settlementUpdatesDescriptor(tripID: TripID) -> RealtimeChannelDescriptor {
        RealtimeChannelDescriptor(topic: "trip:\(tripID):settlements", schema: "public", table: "settlements", filter: "trip_id=eq.\(tripID)")
    }

    func budgetUpdatesDescriptor(tripID: TripID) -> RealtimeChannelDescriptor {
        RealtimeChannelDescriptor(topic: "trip:\(tripID):budget", schema: "public", table: "budgets", filter: "trip_id=eq.\(tripID)")
    }
}

private final class SupabaseRealtimeClient {
    private let configuration: SupabaseConfiguration
    private let urlSession: URLSession
    private let descriptors: [RealtimeChannelDescriptor]
    private let accessToken: String
    private let onChange: () -> Void
    private let onFinish: () -> Void
    private var task: URLSessionWebSocketTask?
    private var heartbeatTask: Task<Void, Never>?
    private var receiveTask: Task<Void, Never>?
    private var ref = 0

    init(
        configuration: SupabaseConfiguration,
        urlSession: URLSession,
        descriptors: [RealtimeChannelDescriptor],
        accessToken: String,
        onChange: @escaping () -> Void,
        onFinish: @escaping () -> Void
    ) {
        self.configuration = configuration
        self.urlSession = urlSession
        self.descriptors = descriptors
        self.accessToken = accessToken
        self.onChange = onChange
        self.onFinish = onFinish
    }

    func start() {
        guard task == nil, let url = realtimeURL() else {
            return
        }

        var request = URLRequest(url: url)
        request.setValue(configuration.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let webSocketTask = urlSession.webSocketTask(with: request)
        task = webSocketTask
        webSocketTask.resume()

        receiveTask = Task { [weak self] in
            await self?.receiveLoop()
        }

        heartbeatTask = Task { [weak self] in
            await self?.heartbeatLoop()
        }

        sendJoin()
    }

    func stop() {
        heartbeatTask?.cancel()
        receiveTask?.cancel()
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
    }

    private func realtimeURL() -> URL? {
        var components = URLComponents(url: configuration.projectURL, resolvingAgainstBaseURL: false)
        components?.scheme = configuration.projectURL.scheme == "https" ? "wss" : "ws"
        components?.path = "/realtime/v1/websocket"
        components?.queryItems = [
            URLQueryItem(name: "apikey", value: configuration.anonKey),
            URLQueryItem(name: "vsn", value: "1.0.0")
        ]
        return components?.url
    }

    private func sendJoin() {
        let postgresChanges = descriptors.map {
            RealtimePostgresChange(event: "*", schema: $0.schema, table: $0.table, filter: $0.filter)
        }
        send(
            RealtimeMessage(
                topic: "realtime:trip-wallet:lifecycle",
                event: "phx_join",
                payload: RealtimeJoinPayload(
                    config: RealtimeJoinConfiguration(
                        broadcast: RealtimeBroadcastConfiguration(selfEvent: false),
                        postgresChanges: postgresChanges
                    ),
                    accessToken: accessToken
                ),
                ref: nextRef()
            )
        )
    }

    private func heartbeatLoop() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 25_000_000_000)
            send(
                RealtimeHeartbeatMessage(
                    topic: "phoenix",
                    event: "heartbeat",
                    payload: EmptyRealtimePayload(),
                    ref: nextRef()
                )
            )
        }
    }

    private func receiveLoop() async {
        guard let task else {
            return
        }

        do {
            while !Task.isCancelled {
                let message = try await task.receive()
                switch message {
                case .string(let text):
                    handle(text)
                case .data(let data):
                    if let text = String(data: data, encoding: .utf8) {
                        handle(text)
                    }
                @unknown default:
                    break
                }
            }
        } catch {
            onFinish()
        }
    }

    private func handle(_ text: String) {
        guard let data = text.data(using: .utf8),
              let event = try? JSONDecoder().decode(RealtimeInboundMessage.self, from: data)
        else {
            return
        }

        if event.event == "postgres_changes" {
            onChange()
        }
    }

    private func send(_ message: some Encodable) {
        guard let task,
              let data = try? JSONEncoder.supabase.encode(message),
              let text = String(data: data, encoding: .utf8)
        else {
            return
        }

        task.send(.string(text)) { _ in }
    }

    private func nextRef() -> String {
        ref += 1
        return "\(ref)"
    }
}

private struct RealtimeMessage: Encodable {
    let topic: String
    let event: String
    let payload: RealtimeJoinPayload
    let ref: String
}

private struct RealtimeHeartbeatMessage: Encodable {
    let topic: String
    let event: String
    let payload: EmptyRealtimePayload
    let ref: String
}

private struct RealtimeJoinPayload: Encodable {
    let config: RealtimeJoinConfiguration
    let accessToken: String
}

private struct RealtimeJoinConfiguration: Encodable {
    let broadcast: RealtimeBroadcastConfiguration
    let postgresChanges: [RealtimePostgresChange]
}

private struct RealtimeBroadcastConfiguration: Encodable {
    let selfEvent: Bool

    enum CodingKeys: String, CodingKey {
        case selfEvent = "self"
    }
}

private struct RealtimePostgresChange: Encodable {
    let event: String
    let schema: String
    let table: String
    let filter: String?
}

private struct EmptyRealtimePayload: Encodable {}

private struct RealtimeInboundMessage: Decodable {
    let event: String
}
