import Foundation

struct Entitlement: Codable, Equatable, Sendable {
    static let legacyTrialDays = 30
    private static let secondsPerDay: TimeInterval = 86_400
    var firstOpen: Date
    var proStartedAt: Date?
    var trialClaimedAt: Date?
    var purchasedPro: Bool
    var trialDays: Int

    init(firstOpen: Date = .now, proStartedAt: Date? = nil, trialClaimedAt: Date? = nil,
         purchasedPro: Bool = false, trialDays: Int = 0) {
        self.firstOpen = firstOpen
        self.proStartedAt = proStartedAt
        self.trialClaimedAt = trialClaimedAt
        self.purchasedPro = purchasedPro
        self.trialDays = trialDays
    }

    private enum CodingKeys: String, CodingKey { case firstOpen, proStartedAt, trialClaimedAt, purchasedPro, trialDays }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        firstOpen = try values.decode(Date.self, forKey: .firstOpen)
        proStartedAt = try values.decodeIfPresent(Date.self, forKey: .proStartedAt)
        trialClaimedAt = try values.decodeIfPresent(Date.self, forKey: .trialClaimedAt)
        purchasedPro = try values.decode(Bool.self, forKey: .purchasedPro)
        trialDays = try values.decodeIfPresent(Int.self, forKey: .trialDays) ?? Self.legacyTrialDays
    }

    var trialStart: Date { proStartedAt ?? firstOpen }
    var trialEnd: Date { trialStart.addingTimeInterval(Double(trialDays) * Self.secondsPerDay) }

    func hasPro(at now: Date, free: Bool = Launch.isFree) -> Bool {
        free || purchasedPro || remainingDays(at: now) > 0
    }

    func remainingDays(at now: Date) -> Int {
        let remaining = trialEnd.timeIntervalSince(now)
        guard trialDays > 0, now >= trialStart.addingTimeInterval(-600), remaining > 0 else { return 0 }
        return Int(min(Double(trialDays), ceil(remaining / Self.secondsPerDay)))
    }

    mutating func limitStart(to evidence: Date) {
        guard evidence.timeIntervalSinceReferenceDate.isFinite else { return }
        proStartedAt = min(trialStart, evidence)
    }

    mutating func applyVerifiedPurchase(_ active: Bool) { purchasedPro = active }
}

struct AccessRecord: Codable, Sendable {
    var entitlement: Entitlement
    var recoverOriginalDate = false
    var purchaseSignedAt: Date?

    mutating func acceptVerified(productID: String, signedAt: Date, originalDate: Date, revoked: Bool) -> Bool {
        switch productID {
        case Launch.proID:
            if let purchaseSignedAt, purchaseSignedAt > signedAt ||
                (purchaseSignedAt == signedAt && !entitlement.purchasedPro && !revoked) { return true }
            purchaseSignedAt = signedAt
            entitlement.applyVerifiedPurchase(!revoked)
        case Launch.trialID:
            guard !revoked, originalDate.timeIntervalSinceReferenceDate.isFinite else { return true }
            let previousClaim = entitlement.trialClaimedAt ?? originalDate
            entitlement.trialClaimedAt = min(previousClaim, originalDate)
            entitlement.trialDays = max(entitlement.trialDays, Entitlement.legacyTrialDays)
            entitlement.limitStart(to: originalDate)
        default: return false
        }
        return true
    }
}

enum PremiumFeature: String, Codable, Hashable, Sendable {
    case fullHistory, statistics, pdf, images, backup, incoming, theme, widget, lockWidget, advancedReminder
}

struct ReviewProgress: Codable, Sendable {
    var days: Set<CivilDay> = []
    var requestedVersions: Set<String> = []

    mutating func record(_ date: Date, calendar: Calendar = .current) {
        days.insert(CivilDay(date, timeZone: calendar.timeZone))
    }

    func eligible(_ version: String, idle: Bool) -> Bool {
        idle && days.count >= 3 && !requestedVersions.contains(version)
    }
}

struct ReviewOpportunity {
    private(set) var ticket: UUID?

    mutating func saved(eligible: Bool) { ticket = eligible ? UUID() : nil }
    mutating func cancel() { ticket = nil }

    func permits(_ candidate: UUID, unobstructed: Bool) -> Bool {
        ticket == candidate && unobstructed
    }
}
