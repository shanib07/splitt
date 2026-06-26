import Foundation

typealias TripID = UUID
typealias TripMemberID = UUID
typealias ExpenseID = UUID
typealias BudgetID = UUID
typealias SettlementID = UUID
typealias TripInviteID = UUID
typealias ExpenseCategoryID = UUID
typealias ExpensePayerID = UUID
typealias ReceiptPlaceholderID = UUID

struct AuthUser: Equatable, Sendable {
    let id: UUID
    let email: String?
}

struct UserSession: Equatable, Sendable, Codable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
    let userID: UUID
    let email: String?

    var isExpired: Bool {
        Date() >= expiresAt
    }
}

enum AuthenticationResult: Equatable, Sendable {
    case signedIn(UserSession)
    case confirmationRequired(email: String?)
}

enum BackendError: Error, Equatable {
    case missingConfiguration(String)
    case invalidResponse
    case unauthorized
    case notImplemented(String)
    case validation(String)
    case forbidden(String)
}

struct RealtimeChannelDescriptor: Equatable, Sendable {
    let topic: String
    let schema: String
    let table: String
    let filter: String?
}

struct ReceiptImageUploadRequest: Equatable, Sendable {
    let tripID: TripID
    let expenseID: ExpenseID
    let imageData: Data
    let contentType: String
}

struct StoredReceiptImage: Equatable, Sendable {
    let storagePath: String
    let publicURL: URL?
}

enum TripStatus: String, CaseIterable, Codable, Equatable, Sendable {
    case upcoming
    case active
    case completed
    case archived
}

enum TripMemberRole: String, Codable, Equatable, Sendable {
    case owner
    case admin
    case member
}

struct TripMember: Identifiable, Equatable, Sendable {
    let id: TripMemberID
    let tripID: TripID
    let userID: UUID?
    let displayName: String
    let role: TripMemberRole
    let invitedBy: UUID?
    let joinedAt: Date?
    let removedAt: Date?
    let createdAt: Date
    let updatedAt: Date

    var isActive: Bool {
        removedAt == nil
    }
}

struct Trip: Identifiable, Equatable, Sendable {
    let id: TripID
    let ownerID: UUID
    let name: String
    let destination: String?
    let startsOn: Date?
    let endsOn: Date?
    let defaultCurrencyCode: String
    let coverImageURL: URL?
    let initialBudget: Decimal?
    let archivedAt: Date?
    let createdAt: Date
    let updatedAt: Date
    let members: [TripMember]

    var status: TripStatus {
        if archivedAt != nil {
            return .archived
        }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        if let startsOn, calendar.startOfDay(for: startsOn) > today {
            return .upcoming
        }

        if let endsOn, calendar.startOfDay(for: endsOn) < today {
            return .completed
        }

        return .active
    }

    func currentUserRole(userID: UUID) -> TripMemberRole? {
        members.first { $0.userID == userID && $0.isActive }?.role
    }

    func currentUserMember(userID: UUID) -> TripMember? {
        members.first { $0.userID == userID && $0.isActive }
    }
}

struct TripBudgetSummary: Equatable, Sendable {
    let tripID: TripID
    let currencyCode: String
    let budgetPerPerson: Decimal
    let activeMemberCount: Int
    let totalBudget: Decimal
    let totalSpent: Decimal
    let remainingBudget: Decimal
    let utilization: Decimal
    let members: [MemberBudgetSummary]
}

struct MemberBudgetSummary: Identifiable, Equatable, Sendable {
    let id: TripMemberID
    let memberID: TripMemberID
    let displayName: String
    let budget: Decimal
    let spent: Decimal
    let remaining: Decimal
    let utilization: Decimal

    init(memberID: TripMemberID, displayName: String, budget: Decimal, spent: Decimal, remaining: Decimal, utilization: Decimal) {
        self.id = memberID
        self.memberID = memberID
        self.displayName = displayName
        self.budget = budget
        self.spent = spent
        self.remaining = remaining
        self.utilization = utilization
    }
}

enum SettlementStatus: String, Codable, Equatable, Sendable {
    case pending
    case completed
}

struct Settlement: Identifiable, Equatable, Sendable {
    let id: SettlementID
    let tripID: TripID
    let fromMemberID: TripMemberID
    let toMemberID: TripMemberID
    let amount: Decimal
    let currencyCode: String
    let status: SettlementStatus
    let createdBy: UUID
    let createdAt: Date
    let updatedAt: Date
    let completedAt: Date?
}

struct MemberBalance: Identifiable, Equatable, Sendable {
    let id: TripMemberID
    let memberID: TripMemberID
    let displayName: String
    let amount: Decimal

    init(memberID: TripMemberID, displayName: String, amount: Decimal) {
        self.id = memberID
        self.memberID = memberID
        self.displayName = displayName
        self.amount = amount
    }
}

struct SettlementRecommendation: Identifiable, Equatable, Sendable {
    let fromMemberID: TripMemberID
    let fromDisplayName: String
    let toMemberID: TripMemberID
    let toDisplayName: String
    let amount: Decimal
    let currencyCode: String
    let status: SettlementStatus

    var id: String {
        "\(fromMemberID.uuidString)-\(toMemberID.uuidString)-\(NSDecimalNumber(decimal: amount).stringValue)-\(currencyCode)"
    }
}

struct TripSettlementSummary: Equatable, Sendable {
    let tripID: TripID
    let currencyCode: String
    let totalOutstanding: Decimal
    let balances: [MemberBalance]
    let recommendations: [SettlementRecommendation]
    let completedSettlements: [Settlement]
}

enum BudgetEngine {
    static func summary(trip: Trip, expenses: [Expense], customTotalBudget: Decimal? = nil) -> TripBudgetSummary {
        let activeMembers = trip.members.filter(\.isActive)
        let budgetPerPerson = (trip.initialBudget ?? 0).budgetRounded
        let calculatedTotalBudget = (budgetPerPerson * Decimal(activeMembers.count)).budgetRounded
        let totalBudget = (customTotalBudget ?? calculatedTotalBudget).budgetRounded
        let spentByMemberID = spendingByMemberID(expenses: expenses)
        let totalSpent = spentByMemberID.values.reduce(Decimal(0), +).budgetRounded

        let memberSummaries = activeMembers.map { member in
            let spent = (spentByMemberID[member.id] ?? 0).budgetRounded
            return MemberBudgetSummary(
                memberID: member.id,
                displayName: member.displayName,
                budget: budgetPerPerson,
                spent: spent,
                remaining: (budgetPerPerson - spent).budgetRounded,
                utilization: utilization(spent: spent, budget: budgetPerPerson)
            )
        }

        return TripBudgetSummary(
            tripID: trip.id,
            currencyCode: trip.defaultCurrencyCode,
            budgetPerPerson: budgetPerPerson,
            activeMemberCount: activeMembers.count,
            totalBudget: totalBudget,
            totalSpent: totalSpent,
            remainingBudget: (totalBudget - totalSpent).budgetRounded,
            utilization: utilization(spent: totalSpent, budget: totalBudget),
            members: memberSummaries
        )
    }

    private static func spendingByMemberID(expenses: [Expense]) -> [TripMemberID: Decimal] {
        expenses.reduce(into: [TripMemberID: Decimal]()) { totals, expense in
            if expense.splits.isEmpty {
                totals[expense.paidByMemberID, default: 0] += expense.amount
            } else {
                for split in expense.splits {
                    totals[split.memberID, default: 0] += split.amount
                }
            }
        }
        .mapValues(\.budgetRounded)
    }

    private static func utilization(spent: Decimal, budget: Decimal) -> Decimal {
        guard budget > 0 else {
            return spent > 0 ? 1 : 0
        }

        return (spent / budget).roundedBudgetScale
    }
}

struct TripInvite: Identifiable, Equatable, Sendable {
    let id: TripInviteID
    let tripID: TripID
    let code: String
    let createdBy: UUID
    let createdAt: Date
    let revokedAt: Date?
}

struct CreateTripInput: Equatable, Sendable {
    let name: String
    let destination: String?
    let defaultCurrencyCode: String
    let startsOn: Date?
    let endsOn: Date?
    let coverImageURL: URL?
    let initialBudget: Decimal?
}

private extension Decimal {
    var budgetRounded: Decimal {
        rounded(scale: 2)
    }

    var roundedBudgetScale: Decimal {
        rounded(scale: 4)
    }

    func rounded(scale: Int) -> Decimal {
        var input = self
        var output = Decimal()
        NSDecimalRound(&output, &input, scale, .plain)
        return output
    }
}

struct UpdateTripInput: Equatable, Sendable {
    let name: String
    let destination: String?
    let defaultCurrencyCode: String
    let startsOn: Date?
    let endsOn: Date?
    let coverImageURL: URL?
    let initialBudget: Decimal?
}

enum ExpenseSplitMethod: String, CaseIterable, Codable, Equatable, Sendable {
    case equal
    case customAmount
    case percentage
    case shares
}

struct ExpenseCategory: Identifiable, Equatable, Sendable {
    let id: ExpenseCategoryID
    let tripID: TripID?
    let name: String
    let systemName: String?
    let iconName: String
    let colorToken: String
    let sortOrder: Int
    let createdBy: UUID?
    let createdAt: Date
    let updatedAt: Date

    var isCustom: Bool {
        tripID != nil
    }
}

struct ExpensePayer: Identifiable, Equatable, Sendable {
    let id: ExpensePayerID
    let expenseID: ExpenseID
    let memberID: TripMemberID
    let amount: Decimal
    let createdAt: Date
    let updatedAt: Date
}

struct ExpenseSplit: Identifiable, Equatable, Sendable {
    let id: UUID
    let expenseID: ExpenseID
    let memberID: TripMemberID
    let splitMethod: ExpenseSplitMethod
    let amount: Decimal
    let percentage: Decimal?
    let shares: Decimal?
    let createdAt: Date
    let updatedAt: Date
}

struct ReceiptPlaceholder: Identifiable, Equatable, Sendable {
    let id: ReceiptPlaceholderID
    let expenseID: ExpenseID
    let tripID: TripID
    let storagePath: String
    let contentType: String
    let uploadedBy: UUID
    let createdAt: Date
    let updatedAt: Date
}

struct Expense: Identifiable, Equatable, Sendable {
    let id: ExpenseID
    let tripID: TripID
    let title: String
    let notes: String?
    let amount: Decimal
    let currencyCode: String
    let category: ExpenseCategory?
    let expenseDate: Date
    let createdBy: UUID
    let paidByMemberID: TripMemberID
    let payers: [ExpensePayer]
    let splits: [ExpenseSplit]
    let receiptPlaceholder: ReceiptPlaceholder?
    let createdAt: Date
    let updatedAt: Date

    var splitMethod: ExpenseSplitMethod {
        splits.first?.splitMethod ?? .equal
    }
}

struct ExpensePayerInput: Equatable, Sendable {
    let memberID: TripMemberID
    let amount: Decimal
}

struct ExpenseSplitInput: Equatable, Sendable {
    let memberID: TripMemberID
    let amount: Decimal?
    let percentage: Decimal?
    let shares: Decimal?
}

struct CreateExpenseInput: Equatable, Sendable {
    let tripID: TripID
    let title: String
    let amount: Decimal
    let currencyCode: String
    let categoryID: ExpenseCategoryID?
    let customCategoryName: String?
    let expenseDate: Date
    let payers: [ExpensePayerInput]
    let splitMethod: ExpenseSplitMethod
    let splitInputs: [ExpenseSplitInput]
    let notes: String?
    let hasReceiptPlaceholder: Bool
}

struct UpdateExpenseInput: Equatable, Sendable {
    let title: String
    let amount: Decimal
    let currencyCode: String
    let categoryID: ExpenseCategoryID?
    let customCategoryName: String?
    let expenseDate: Date
    let payers: [ExpensePayerInput]
    let splitMethod: ExpenseSplitMethod
    let splitInputs: [ExpenseSplitInput]
    let notes: String?
    let hasReceiptPlaceholder: Bool
}

struct PersistedExpenseSplitInput: Equatable, Sendable {
    let memberID: TripMemberID
    let splitMethod: ExpenseSplitMethod
    let amount: Decimal
    let percentage: Decimal?
    let shares: Decimal?
}

struct PersistedExpensePayload: Equatable, Sendable {
    let tripID: TripID
    let title: String
    let amount: Decimal
    let currencyCode: String
    let categoryID: ExpenseCategoryID?
    let expenseDate: Date
    let primaryPayerMemberID: TripMemberID
    let payers: [ExpensePayerInput]
    let splits: [PersistedExpenseSplitInput]
    let notes: String?
    let hasReceiptPlaceholder: Bool
}

enum SettlementEngine {
    static func summary(trip: Trip, expenses: [Expense], settlements: [Settlement]) -> TripSettlementSummary {
        let balancesByMemberID = calculateBalances(
            members: trip.members,
            expenses: expenses,
            completedSettlements: settlements.filter { $0.status == .completed }
        )
        let memberNames = Dictionary(uniqueKeysWithValues: trip.members.map { ($0.id, $0.displayName) })

        let balances = balancesByMemberID
            .map { memberID, amount in
                MemberBalance(
                    memberID: memberID,
                    displayName: memberNames[memberID] ?? "Member",
                    amount: amount.settlementRounded
                )
            }
            .sorted { lhs, rhs in
                if lhs.amount == rhs.amount {
                    return lhs.displayName < rhs.displayName
                }
                return lhs.amount > rhs.amount
            }

        let recommendations = optimizedRecommendations(
            balances: balances,
            currencyCode: trip.defaultCurrencyCode
        )
        let totalOutstanding = recommendations.map(\.amount).reduce(Decimal(0), +).settlementRounded

        return TripSettlementSummary(
            tripID: trip.id,
            currencyCode: trip.defaultCurrencyCode,
            totalOutstanding: totalOutstanding,
            balances: balances,
            recommendations: recommendations,
            completedSettlements: settlements
                .filter { $0.status == .completed }
                .sorted { ($0.completedAt ?? $0.updatedAt) > ($1.completedAt ?? $1.updatedAt) }
        )
    }

    private static func calculateBalances(
        members: [TripMember],
        expenses: [Expense],
        completedSettlements: [Settlement]
    ) -> [TripMemberID: Decimal] {
        var balances = Dictionary(uniqueKeysWithValues: members.map { ($0.id, Decimal(0)) })

        for expense in expenses {
            let payers = expense.payers.isEmpty
                ? [ExpensePayerInput(memberID: expense.paidByMemberID, amount: expense.amount)]
                : expense.payers.map { ExpensePayerInput(memberID: $0.memberID, amount: $0.amount) }

            for payer in payers {
                balances[payer.memberID, default: 0] += payer.amount
            }

            let splits = expense.splits.isEmpty
                ? [ExpenseSplitInput(memberID: expense.paidByMemberID, amount: expense.amount, percentage: nil, shares: nil)]
                : expense.splits.map { ExpenseSplitInput(memberID: $0.memberID, amount: $0.amount, percentage: nil, shares: nil) }

            for split in splits {
                balances[split.memberID, default: 0] -= split.amount ?? 0
            }
        }

        for settlement in completedSettlements {
            balances[settlement.fromMemberID, default: 0] += settlement.amount
            balances[settlement.toMemberID, default: 0] -= settlement.amount
        }

        return balances.mapValues(\.settlementRounded)
    }

    private static func optimizedRecommendations(
        balances: [MemberBalance],
        currencyCode: String
    ) -> [SettlementRecommendation] {
        var debtors = balances
            .filter { $0.amount < 0 }
            .map { (member: $0, remaining: abs($0.amount).settlementRounded) }
            .sorted { $0.remaining > $1.remaining }
        var creditors = balances
            .filter { $0.amount > 0 }
            .map { (member: $0, remaining: $0.amount.settlementRounded) }
            .sorted { $0.remaining > $1.remaining }

        var debtorIndex = 0
        var creditorIndex = 0
        var recommendations: [SettlementRecommendation] = []

        while debtorIndex < debtors.count, creditorIndex < creditors.count {
            let amount = min(debtors[debtorIndex].remaining, creditors[creditorIndex].remaining).settlementRounded

            if amount > 0 {
                recommendations.append(
                    SettlementRecommendation(
                        fromMemberID: debtors[debtorIndex].member.memberID,
                        fromDisplayName: debtors[debtorIndex].member.displayName,
                        toMemberID: creditors[creditorIndex].member.memberID,
                        toDisplayName: creditors[creditorIndex].member.displayName,
                        amount: amount,
                        currencyCode: currencyCode,
                        status: .pending
                    )
                )
            }

            debtors[debtorIndex].remaining = (debtors[debtorIndex].remaining - amount).settlementRounded
            creditors[creditorIndex].remaining = (creditors[creditorIndex].remaining - amount).settlementRounded

            if debtors[debtorIndex].remaining == 0 {
                debtorIndex += 1
            }
            if creditors[creditorIndex].remaining == 0 {
                creditorIndex += 1
            }
        }

        return recommendations
    }
}

private extension Decimal {
    var settlementRounded: Decimal {
        let value = rounded(scale: 2)
        return value == 0 ? 0 : value
    }
}
