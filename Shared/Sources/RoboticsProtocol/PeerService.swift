#if canImport(MultipeerConnectivity)
import Foundation
@preconcurrency import MultipeerConnectivity

public enum PeerRole: Sendable {
    case transmitter
    case receiver
}

public enum PeerEvent: @unchecked Sendable {
    case peerDiscovered(MCPeerID)
    case peerLost(MCPeerID)
    case peerConnected(MCPeerID)
    case peerDisconnected(MCPeerID)
    case envelopeReceived(Envelope, from: MCPeerID)
    case decodeFailed(any Error, from: MCPeerID)
}

public enum PeerServiceError: Error {
    case oversizedPayload
}

/// Wraps MultipeerConnectivity for both apps. UI never touches MCSession directly —
/// it consumes `events` and calls `send(_:)`.
public final class PeerService: NSObject, @unchecked Sendable {
    public let role: PeerRole
    public let localPeerID: MCPeerID

    private let session: MCSession
    private var browser: MCNearbyServiceBrowser?
    private var advertiser: MCNearbyServiceAdvertiser?

    private let continuation: AsyncStream<PeerEvent>.Continuation
    public let events: AsyncStream<PeerEvent>

    public init(role: PeerRole, displayName: String) {
        self.role = role
        self.localPeerID = MCPeerID(displayName: displayName)
        self.session = MCSession(peer: localPeerID, securityIdentity: nil, encryptionPreference: .required)

        var cont: AsyncStream<PeerEvent>.Continuation!
        self.events = AsyncStream { c in cont = c }
        self.continuation = cont

        super.init()
        session.delegate = self
    }

    public func start() {
        switch role {
        case .transmitter:
            AppLogger.shared.log(.network, "Transmitter starting browser for service: \(RoboticsProtocolConstants.serviceType)")
            let b = MCNearbyServiceBrowser(peer: localPeerID, serviceType: RoboticsProtocolConstants.serviceType)
            b.delegate = self
            b.startBrowsingForPeers()
            browser = b
        case .receiver:
            AppLogger.shared.log(.network, "Receiver starting advertiser for service: \(RoboticsProtocolConstants.serviceType)")
            let a = MCNearbyServiceAdvertiser(peer: localPeerID, discoveryInfo: nil, serviceType: RoboticsProtocolConstants.serviceType)
            a.delegate = self
            a.startAdvertisingPeer()
            advertiser = a
        }
    }

    public func stop() {
        AppLogger.shared.log(.network, "Stopping PeerService (role: \(role))")
        browser?.stopBrowsingForPeers()
        advertiser?.stopAdvertisingPeer()
        session.disconnect()
        continuation.finish()
    }

    public func invite(_ peerID: MCPeerID, timeout: TimeInterval = 15) {
        AppLogger.shared.log(.network, "Inviting peer: \(peerID.displayName)")
        browser?.invitePeer(peerID, to: session, withContext: nil, timeout: timeout)
    }

    public func send(_ envelope: Envelope, reliability: MCSessionSendDataMode = .reliable) throws {
        guard !session.connectedPeers.isEmpty else {
            AppLogger.shared.log(.network, "Cannot send envelope; no peers connected")
            return
        }
        let data = try EnvelopeCoder.encode(envelope)
        AppLogger.shared.log(.network, "Sending envelope (mode: \(envelope.mode.rawValue), bytes: \(data.count), reliability: \(reliability == .reliable ? "reliable" : "unreliable")) to \(session.connectedPeers.count) peer(s)")
        try session.send(data, toPeers: session.connectedPeers, with: reliability)
    }

    public var connectedPeers: [MCPeerID] { session.connectedPeers }
}

extension PeerService: MCSessionDelegate {
    public func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        switch state {
        case .connected:
            AppLogger.shared.log(.network, "Peer connected: \(peerID.displayName)")
            continuation.yield(.peerConnected(peerID))
        case .notConnected:
            AppLogger.shared.log(.network, "Peer disconnected: \(peerID.displayName)")
            continuation.yield(.peerDisconnected(peerID))
        case .connecting:
            AppLogger.shared.log(.network, "Peer connecting: \(peerID.displayName)")
        @unknown default:
            break
        }
    }

    public func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        AppLogger.shared.log(.network, "Received \(data.count) bytes from peer: \(peerID.displayName)")
        guard data.count <= RoboticsProtocolConstants.maxImagePayloadBytes else {
            AppLogger.shared.log(.network, "Received oversized payload (\(data.count) bytes > \(RoboticsProtocolConstants.maxImagePayloadBytes)) from \(peerID.displayName)")
            continuation.yield(.decodeFailed(PeerServiceError.oversizedPayload, from: peerID))
            return
        }
        do {
            let env = try EnvelopeCoder.decode(data)
            AppLogger.shared.log(.network, "Successfully decoded envelope: mode=\(env.mode.rawValue)")
            continuation.yield(.envelopeReceived(env, from: peerID))
        } catch {
            AppLogger.shared.log(.network, "Failed to decode envelope from \(peerID.displayName): \(error.localizedDescription)")
            continuation.yield(.decodeFailed(error, from: peerID))
        }
    }

    public func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    public func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    public func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: (any Error)?) {}
}

extension PeerService: MCNearbyServiceBrowserDelegate {
    public func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        AppLogger.shared.log(.network, "Browser found peer: \(peerID.displayName)")
        continuation.yield(.peerDiscovered(peerID))
    }

    public func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        AppLogger.shared.log(.network, "Browser lost peer: \(peerID.displayName)")
        continuation.yield(.peerLost(peerID))
    }
}

extension PeerService: MCNearbyServiceAdvertiserDelegate {
    public func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        AppLogger.shared.log(.network, "Advertiser received invitation from \(peerID.displayName). Accepting.")
        invitationHandler(true, session)
    }
}
#endif
