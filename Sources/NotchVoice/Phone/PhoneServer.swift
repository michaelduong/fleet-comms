//  PhoneServer.swift
//  NotchVoice
//
//  Created by Michael Duong on 11/17/26.

import Foundation
import Network

/// Listens for one paired iPhone handset. The link is TLS with a pre-shared key per phone, so a connection
/// only completes for a phone holding its key (or the one-time pairing code); anything else is closed.
@MainActor
final class PhoneServer {
    private var listener: NWListener?
    private var socket: PhoneSocket?
    private var authenticated = false
    private let pairings: PhonePairings
    private var phoneID: String?
    /// The utterance the phone is speaking right now.
    var feed: PhoneFeed?

    /// Hex Push to Talk token the phone last reported, kept so the Mac can wake a locked phone.
    private(set) var pttToken: String?
    private let apns = ApnsPushToTalk.load()

    var canWake: Bool {
        apns != nil && pttToken != nil
    }

    /// Pushes the phone awake and waits for it to reconnect; false when it never does.
    func wake() async -> Bool {
        if isConnected {
            return true
        }
        guard let apns, let pttToken, await apns.wake(token: pttToken) else { return false }
        for _ in 0 ..< 40 where !isConnected {
            try? await Task.sleep(for: .milliseconds(250))
        }
        return isConnected
    }

    var onMessage: ((PhoneMessage) -> Void)?
    var onAudio: (([Float]) -> Void)?
    var onConnectionChange: ((Bool) -> Void)?

    var isConnected: Bool {
        authenticated && socket != nil
    }

    private var port: UInt16
    private var rebuilding = false
    /// True while the listener is bound and accepting; the restart race is checked through this.
    private(set) var isListening = false
    private var restartTask: Task<Void, Never>?

    init(pairings: PhonePairings, port: UInt16 = PhoneLink.port) {
        self.pairings = pairings
        self.port = port
    }

    func start() {
        guard listener == nil else { return }
        let parameters = PhoneTLS.parameters(pairings.credentials)
        guard let listener = try? NWListener(using: parameters, on: NWEndpoint.Port(rawValue: port)!) else {
            Log.speech.error("Phone link could not listen on port \(self.port)")
            return
        }
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor in self?.accept(connection) }
        }
        listener.stateUpdateHandler = { [weak self, weak listener] state in
            Task { @MainActor in
                guard let self, let listener, listener === self.listener else { return }
                self.listenerChanged(state, listener: listener)
            }
        }
        self.listener = listener
        listener.start(queue: .main)
    }

    private func listenerChanged(_ state: NWListener.State, listener: NWListener) {
        if rebuilding {
            guard case .cancelled = state else { return }
            rebuilding = false
            self.listener = nil
            start()
            return
        }
        switch state {
        case .ready:
            // When the system chose the initial port, reuse it on every subsequent bind.
            if let bound = listener.port {
                port = bound.rawValue
            }
            isListening = true
        case let .failed(error):
            Log.speech.error("Phone link listener failed: \(error.localizedDescription)")
            isListening = false
            scheduleRestart()
        default:
            break
        }
    }

    func stop() {
        restartTask?.cancel()
        rebuilding = false
        listener?.cancel()
        listener = nil
        isListening = false
        drop()
    }

    /// Listens again with the current keys. A connected phone stays connected; use `drop(phone:)` to end one.
    /// The old listener must finish cancelling first: starting on the same port while it still holds it fails
    /// with "address already in use".
    func rebuildListener() {
        restartTask?.cancel()
        // Keep ownership until cancellation finishes. Further key changes are folded into
        // the same restart because start() reads the latest credentials.
        guard !rebuilding else { return }
        guard let listener else { return start() }
        rebuilding = true
        isListening = false
        listener.cancel()
    }

    private func scheduleRestart() {
        restartTask?.cancel()
        restartTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.rebuildListener()
        }
    }

    func drop(phone id: String) {
        if phoneID == id {
            drop()
        }
    }

    func send(_ message: PhoneMessage) {
        guard isConnected else { return }
        socket?.send(message)
    }

    func sendAudio(_ samples: [Float]) {
        guard isConnected else { return }
        socket?.sendAudio(samples)
    }

    private func accept(_ connection: NWConnection) {
        drop()
        let socket = PhoneSocket(connection: connection)
        socket.onMessage = { [weak self, weak socket] message in
            Task { @MainActor in
                guard let self, let socket, socket === self.socket else { return }
                self.handle(message)
            }
        }
        socket.onAudio = { [weak self, weak socket] data in
            Task { @MainActor in
                guard let self, let socket, socket === self.socket, self.authenticated else { return }
                self.onAudio?(PhoneLink.samples(data))
            }
        }
        socket.onClose = { [weak self, weak socket] in
            Task { @MainActor in
                guard let self, let socket, socket === self.socket else { return }
                self.drop()
            }
        }
        self.socket = socket
        socket.start()
    }

    private func handle(_ message: PhoneMessage) {
        guard authenticated else {
            switch message.kind {
            case .hello:
                // The TLS handshake already proved a key; the phone names which one so Remove can find it.
                guard let id = message.token, pairings.hasPhone(id) else { return drop() }
                phoneID = id
                authenticated = true
                onConnectionChange?(true)
            case .pair:
                guard let id = message.token, let claimed = pairings.claim(codeID: id) else { return drop() }
                var reply = PhoneMessage(.paired)
                reply.token = claimed.phone.id
                reply.text = Base64URL.encode(claimed.key)
                socket?.send(reply)
            default: drop()
            }
            return
        }
        if message.kind == .pttToken {
            pttToken = message.text
            return
        }
        onMessage?(message)
    }

    private func drop() {
        let wasConnected = isConnected
        socket?.onClose = nil
        socket?.close()
        socket = nil
        authenticated = false
        phoneID = nil
        if wasConnected {
            onConnectionChange?(false)
        }
    }
}
