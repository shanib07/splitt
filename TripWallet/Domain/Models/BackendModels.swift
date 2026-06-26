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
