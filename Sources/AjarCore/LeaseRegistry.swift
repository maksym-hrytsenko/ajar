import Foundation

/// Tracks which clients currently ask for sleep to stay disabled. A lease dies with its client or when not renewed.
public struct LeaseRegistry<Client: Hashable> {
    public let timeToLive: TimeInterval
    private var expirations: [Client: TimeInterval] = [:]

    public init(timeToLive: TimeInterval) { self.timeToLive = timeToLive }

    public var isActive: Bool { !expirations.isEmpty }

    public mutating func acquire(_ client: Client, now: TimeInterval) {
        expirations[client] = now + timeToLive
    }

    /// Returns false when the client holds no live lease; an expired lease is never revived.
    public mutating func renew(_ client: Client, now: TimeInterval) -> Bool {
        guard let expiration = expirations[client], expiration > now else { return false }
        expirations[client] = now + timeToLive
        return true
    }

    public mutating func release(_ client: Client) { expirations[client] = nil }

    public mutating func removeExpired(now: TimeInterval) {
        expirations = expirations.filter { $0.value > now }
    }
}
