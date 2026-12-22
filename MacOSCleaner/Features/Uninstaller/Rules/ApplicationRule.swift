import Foundation

public protocol ApplicationRule: Sendable {
    var displayName: String { get }
    var supportedBundleIDs: Set<String> { get }
    var supportedTeamIDs: Set<String> { get }
    var supportedAppNames: Set<String> { get }
    func matches(identity: AppIdentity) -> Bool
    func evidence(for candidate: URL, identity: AppIdentity) -> [ArtifactEvidence]
}

extension ApplicationRule {
    public func matches(identity: AppIdentity) -> Bool {
        if supportedBundleIDs.contains(where: { $0.caseInsensitiveCompare(identity.bundleID) == .orderedSame }) { return true }
        if let tid = identity.teamID, supportedTeamIDs.contains(tid) { return true }
        if supportedAppNames.contains(identity.appName) { return true }
        return supportedAppNames.contains {
            EvidenceProbe.wordBoundaryMatch(identity.appName, $0)
        }
    }
}
