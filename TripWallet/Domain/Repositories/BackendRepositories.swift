import Foundation

protocol TripRepository {
    func listTrips(session: UserSession) async throws -> [Trip]
    func fetchTrip(id: TripID, session: UserSession) async throws -> Trip
    func createTrip(_ input: CreateTripInput, session: UserSession) async throws -> Trip
    func updateTrip(id: TripID, input: UpdateTripInput, session: UserSession) async throws -> Trip
    func archiveTrip(id: TripID, session: UserSession) async throws -> Trip
    func deleteTrip(id: TripID, session: UserSession) async throws
    func generateInviteCode(tripID: TripID, session: UserSession) async throws -> TripInvite
    func joinTrip(inviteCode: String, displayName: String, session: UserSession) async throws -> Trip
    func leaveTrip(id: TripID, session: UserSession) async throws
    func removeMember(memberID: TripMemberID, session: UserSession) async throws -> TripMember
    func transferOwnership(tripID: TripID, newOwnerMemberID: TripMemberID, session: UserSession) async throws -> Trip
    func realtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor
}

protocol ExpenseRepository {
    func listExpenses(tripID: TripID, session: UserSession) async throws -> [Expense]
    func listCategories(tripID: TripID, session: UserSession) async throws -> [ExpenseCategory]
    func createCategory(name: String, tripID: TripID, session: UserSession) async throws -> ExpenseCategory
    func createExpense(_ payload: PersistedExpensePayload, session: UserSession) async throws -> Expense
    func updateExpense(id: ExpenseID, payload: PersistedExpensePayload, session: UserSession) async throws -> Expense
    func deleteExpense(id: ExpenseID, session: UserSession) async throws
    func realtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor
    func splitRealtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor
    func payerRealtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor
    func receiptRealtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor
    func categoryRealtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor
}

protocol BudgetRepository {
    func fetchBudgetSummary(tripID: TripID, session: UserSession) async throws -> TripBudgetSummary
    func realtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor
    func realtimeDescriptors(for tripID: TripID) -> [RealtimeChannelDescriptor]
}

protocol SettlementRepository {
    func fetchSettlementSummary(tripID: TripID, session: UserSession) async throws -> TripSettlementSummary
    func markSettlementCompleted(_ recommendation: SettlementRecommendation, tripID: TripID, session: UserSession) async throws -> Settlement
    func realtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor
    func realtimeDescriptors(for tripID: TripID) -> [RealtimeChannelDescriptor]
}
