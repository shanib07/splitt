import Foundation

struct AuthenticationUseCases {
    let repository: AuthenticationRepository

    func restoreSession() async throws -> UserSession? {
        try await repository.restoreSession()
    }

    func signIn(email: String, password: String) async throws -> UserSession {
        try validate(email: email, password: password, isSignUp: false)
        return try await repository.signIn(email: normalizedEmail(email), password: password)
    }

    func signUp(email: String, password: String) async throws -> AuthenticationResult {
        try validate(email: email, password: password, isSignUp: true)
        return try await repository.signUp(email: normalizedEmail(email), password: password)
    }

    func signOut() async throws {
        try await repository.signOut()
    }

    private func validate(email: String, password: String, isSignUp: Bool) throws {
        guard normalizedEmail(email).contains("@") else {
            throw BackendError.validation("Enter a valid email address.")
        }

        guard !password.isEmpty else {
            throw BackendError.validation("Enter your password.")
        }

        if isSignUp, password.count < 6 {
            throw BackendError.validation("Password must be at least 6 characters.")
        }
    }

    private func normalizedEmail(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

struct TripUseCases {
    let repository: TripRepository
    let realtimeSubscriptionService: RealtimeSubscriptionService

    func listTrips(session: UserSession) async throws -> [Trip] {
        try await repository.listTrips(session: session)
    }

    func createTrip(_ input: CreateTripInput, session: UserSession) async throws -> Trip {
        try await repository.createTrip(input, session: session)
    }

    func updateTrip(id: TripID, input: UpdateTripInput, session: UserSession) async throws -> Trip {
        try await repository.updateTrip(id: id, input: input, session: session)
    }

    func archiveTrip(id: TripID, session: UserSession) async throws -> Trip {
        try await repository.archiveTrip(id: id, session: session)
    }

    func deleteTrip(id: TripID, session: UserSession) async throws {
        try await repository.deleteTrip(id: id, session: session)
    }

    func generateInviteCode(tripID: TripID, session: UserSession) async throws -> TripInvite {
        try await repository.generateInviteCode(tripID: tripID, session: session)
    }

    func joinTrip(inviteCode: String, displayName: String, session: UserSession) async throws -> Trip {
        try await repository.joinTrip(inviteCode: inviteCode, displayName: displayName, session: session)
    }

    func leaveTrip(id: TripID, session: UserSession) async throws {
        try await repository.leaveTrip(id: id, session: session)
    }

    func removeMember(memberID: TripMemberID, session: UserSession) async throws -> TripMember {
        try await repository.removeMember(memberID: memberID, session: session)
    }

    func transferOwnership(tripID: TripID, newOwnerMemberID: TripMemberID, session: UserSession) async throws -> Trip {
        try await repository.transferOwnership(
            tripID: tripID,
            newOwnerMemberID: newOwnerMemberID,
            session: session
        )
    }

    func observeTripLifecycle(session: UserSession) -> AsyncStream<Void> {
        realtimeSubscriptionService.subscribe(
            to: [
                RealtimeChannelDescriptor(topic: "trip-wallet:trips", schema: "public", table: "trips", filter: nil),
                RealtimeChannelDescriptor(topic: "trip-wallet:trip-members", schema: "public", table: "trip_members", filter: nil),
                RealtimeChannelDescriptor(topic: "trip-wallet:budgets", schema: "public", table: "budgets", filter: nil)
            ],
            accessToken: session.accessToken
        )
    }
}

struct ExpenseUseCases {
    let repository: ExpenseRepository
    let realtimeSubscriptionService: RealtimeSubscriptionService

    func listExpenses(tripID: TripID, session: UserSession) async throws -> [Expense] {
        try await repository.listExpenses(tripID: tripID, session: session)
    }

    func listCategories(tripID: TripID, session: UserSession) async throws -> [ExpenseCategory] {
        try await repository.listCategories(tripID: tripID, session: session)
    }

    func createExpense(_ input: CreateExpenseInput, members: [TripMember], session: UserSession) async throws -> Expense {
        let categoryID = try await resolvedCategoryID(
            categoryID: input.categoryID,
            customCategoryName: input.customCategoryName,
            tripID: input.tripID,
            session: session
        )
        let payload = try ExpenseSplitEngine.payload(
            tripID: input.tripID,
            title: input.title,
            amount: input.amount,
            currencyCode: input.currencyCode,
            categoryID: categoryID,
            expenseDate: input.expenseDate,
            payers: input.payers,
            splitMethod: input.splitMethod,
            splitInputs: input.splitInputs,
            notes: input.notes,
            hasReceiptPlaceholder: input.hasReceiptPlaceholder,
            members: members
        )
        return try await repository.createExpense(payload, session: session)
    }

    func updateExpense(id: ExpenseID, input: UpdateExpenseInput, tripID: TripID, members: [TripMember], session: UserSession) async throws -> Expense {
        let categoryID = try await resolvedCategoryID(
            categoryID: input.categoryID,
            customCategoryName: input.customCategoryName,
            tripID: tripID,
            session: session
        )
        let payload = try ExpenseSplitEngine.payload(
            tripID: tripID,
            title: input.title,
            amount: input.amount,
            currencyCode: input.currencyCode,
            categoryID: categoryID,
            expenseDate: input.expenseDate,
            payers: input.payers,
            splitMethod: input.splitMethod,
            splitInputs: input.splitInputs,
            notes: input.notes,
            hasReceiptPlaceholder: input.hasReceiptPlaceholder,
            members: members
        )
        return try await repository.updateExpense(id: id, payload: payload, session: session)
    }

    func deleteExpense(id: ExpenseID, session: UserSession) async throws {
        try await repository.deleteExpense(id: id, session: session)
    }

    func observeExpenseChanges(tripID: TripID, session: UserSession) -> AsyncStream<Void> {
        realtimeSubscriptionService.subscribe(
            to: [
                repository.realtimeDescriptor(for: tripID),
                repository.splitRealtimeDescriptor(for: tripID),
                repository.payerRealtimeDescriptor(for: tripID),
                repository.receiptRealtimeDescriptor(for: tripID),
                repository.categoryRealtimeDescriptor(for: tripID)
            ],
            accessToken: session.accessToken
        )
    }

    private func resolvedCategoryID(
        categoryID: ExpenseCategoryID?,
        customCategoryName: String?,
        tripID: TripID,
        session: UserSession
    ) async throws -> ExpenseCategoryID? {
        guard let customCategoryName = customCategoryName?.nilIfBlank else {
            return categoryID
        }

        return try await repository.createCategory(
            name: customCategoryName,
            tripID: tripID,
            session: session
        ).id
    }
}

struct BudgetUseCases {
    let repository: BudgetRepository
    let realtimeSubscriptionService: RealtimeSubscriptionService

    func fetchBudgetSummary(tripID: TripID, session: UserSession) async throws -> TripBudgetSummary {
        try await repository.fetchBudgetSummary(tripID: tripID, session: session)
    }

    func observeBudgetChanges(tripID: TripID, session: UserSession) -> AsyncStream<Void> {
        realtimeSubscriptionService.subscribe(
            to: repository.realtimeDescriptors(for: tripID),
            accessToken: session.accessToken
        )
    }
}

struct SettlementUseCases {
    let repository: SettlementRepository
    let realtimeSubscriptionService: RealtimeSubscriptionService

    func fetchSettlementSummary(tripID: TripID, session: UserSession) async throws -> TripSettlementSummary {
        try await repository.fetchSettlementSummary(tripID: tripID, session: session)
    }

    func markSettlementCompleted(
        _ recommendation: SettlementRecommendation,
        tripID: TripID,
        session: UserSession
    ) async throws -> Settlement {
        try await repository.markSettlementCompleted(recommendation, tripID: tripID, session: session)
    }

    func observeSettlementChanges(tripID: TripID, session: UserSession) -> AsyncStream<Void> {
        realtimeSubscriptionService.subscribe(
            to: repository.realtimeDescriptors(for: tripID),
            accessToken: session.accessToken
        )
    }
}

private enum ExpenseSplitEngine {
    static func payload(
        tripID: TripID,
        title: String,
        amount: Decimal,
        currencyCode: String,
        categoryID: ExpenseCategoryID?,
        expenseDate: Date,
        payers: [ExpensePayerInput],
        splitMethod: ExpenseSplitMethod,
        splitInputs: [ExpenseSplitInput],
        notes: String?,
        hasReceiptPlaceholder: Bool,
        members: [TripMember]
    ) throws -> PersistedExpensePayload {
        let activeMemberIDs = Set(members.filter(\.isActive).map(\.id))
        let title = title.trimmedForExpenseStorage
        let normalizedAmount = amount.roundedCurrency
        let normalizedCurrency = currencyCode.trimmedForExpenseStorage.uppercased()

        guard !title.isEmpty else {
            throw BackendError.validation("Expense title is required.")
        }
        guard normalizedAmount > 0 else {
            throw BackendError.validation("Expense amount must be greater than zero.")
        }
        guard normalizedCurrency.count == 3 else {
            throw BackendError.validation("Currency must be a three-letter code.")
        }

        let normalizedPayers = try validatePayers(payers, amount: normalizedAmount, activeMemberIDs: activeMemberIDs)
        let persistedSplits = try calculateSplits(
            amount: normalizedAmount,
            method: splitMethod,
            splitInputs: splitInputs,
            activeMemberIDs: activeMemberIDs
        )

        return PersistedExpensePayload(
            tripID: tripID,
            title: title,
            amount: normalizedAmount,
            currencyCode: normalizedCurrency,
            categoryID: categoryID,
            expenseDate: expenseDate,
            primaryPayerMemberID: normalizedPayers[0].memberID,
            payers: normalizedPayers,
            splits: persistedSplits,
            notes: notes?.nilIfBlank,
            hasReceiptPlaceholder: hasReceiptPlaceholder
        )
    }

    private static func validatePayers(
        _ payers: [ExpensePayerInput],
        amount: Decimal,
        activeMemberIDs: Set<TripMemberID>
    ) throws -> [ExpensePayerInput] {
        var seen = Set<TripMemberID>()
        let normalized = try payers.compactMap { payer -> ExpensePayerInput? in
            guard activeMemberIDs.contains(payer.memberID) else {
                throw BackendError.validation("Every payer must be an active trip member.")
            }
            guard seen.insert(payer.memberID).inserted else {
                throw BackendError.validation("Each payer can only appear once.")
            }

            let payerAmount = payer.amount.roundedCurrency
            return payerAmount > 0 ? ExpensePayerInput(memberID: payer.memberID, amount: payerAmount) : nil
        }

        guard !normalized.isEmpty else {
            throw BackendError.validation("At least one payer is required.")
        }
        guard normalized.map(\.amount).sum.roundedCurrency == amount else {
            throw BackendError.validation("Payer amounts must equal the expense amount.")
        }

        return normalized
    }

    private static func calculateSplits(
        amount: Decimal,
        method: ExpenseSplitMethod,
        splitInputs: [ExpenseSplitInput],
        activeMemberIDs: Set<TripMemberID>
    ) throws -> [PersistedExpenseSplitInput] {
        var seen = Set<TripMemberID>()
        let included = try splitInputs.filter { input in
            guard activeMemberIDs.contains(input.memberID) else {
                throw BackendError.validation("Every split member must be active on this trip.")
            }
            guard seen.insert(input.memberID).inserted else {
                throw BackendError.validation("Each member can only appear once in a split.")
            }

            switch method {
            case .equal:
                return true
            case .customAmount:
                return (input.amount ?? 0).roundedCurrency > 0
            case .percentage:
                return (input.percentage ?? 0) > 0
            case .shares:
                return (input.shares ?? 0) > 0
            }
        }

        guard !included.isEmpty else {
            throw BackendError.validation("At least one member must be included in the split.")
        }

        switch method {
        case .equal:
            return allocate(amount: amount, weights: included.map { ($0.memberID, Decimal(1)) })
                .map { PersistedExpenseSplitInput(memberID: $0.memberID, splitMethod: method, amount: $0.amount, percentage: nil, shares: nil) }

        case .customAmount:
            let splits = included.map {
                PersistedExpenseSplitInput(
                    memberID: $0.memberID,
                    splitMethod: method,
                    amount: ($0.amount ?? 0).roundedCurrency,
                    percentage: nil,
                    shares: nil
                )
            }
            guard splits.map(\.amount).sum.roundedCurrency == amount else {
                throw BackendError.validation("Custom split amounts must equal the expense amount.")
            }
            return splits

        case .percentage:
            let totalPercentage = included.map { $0.percentage ?? 0 }.sum
            guard totalPercentage.rounded(scale: 4) == Decimal(100).rounded(scale: 4) else {
                throw BackendError.validation("Percentage splits must total 100%.")
            }
            return allocate(amount: amount, weights: included.map { ($0.memberID, ($0.percentage ?? 0) / 100) }).map { allocation in
                let source = included.first { $0.memberID == allocation.memberID }
                return PersistedExpenseSplitInput(
                    memberID: allocation.memberID,
                    splitMethod: method,
                    amount: allocation.amount,
                    percentage: source?.percentage,
                    shares: nil
                )
            }

        case .shares:
            let weights = included.map { ($0.memberID, $0.shares ?? 0) }
            guard weights.map(\.1).sum > 0 else {
                throw BackendError.validation("Share splits require at least one share.")
            }
            return allocate(amount: amount, weights: weights).map { allocation in
                let source = included.first { $0.memberID == allocation.memberID }
                return PersistedExpenseSplitInput(
                    memberID: allocation.memberID,
                    splitMethod: method,
                    amount: allocation.amount,
                    percentage: nil,
                    shares: source?.shares
                )
            }
        }
    }

    private static func allocate(amount: Decimal, weights: [(memberID: TripMemberID, weight: Decimal)]) -> [(memberID: TripMemberID, amount: Decimal)] {
        let totalWeight = weights.map(\.weight).sum
        guard totalWeight > 0 else {
            return []
        }

        var allocations = weights.map { entry in
            (memberID: entry.memberID, amount: (amount * entry.weight / totalWeight).roundedCurrency)
        }
        let difference = (amount - allocations.map(\.amount).sum).roundedCurrency
        if difference != 0, let index = allocations.indices.last {
            allocations[index].amount = (allocations[index].amount + difference).roundedCurrency
        }
        return allocations
    }
}

private extension Array where Element == Decimal {
    var sum: Decimal {
        reduce(Decimal(0), +)
    }
}

private extension Decimal {
    var roundedCurrency: Decimal {
        rounded(scale: 2)
    }

    func rounded(scale: Int) -> Decimal {
        var input = self
        var output = Decimal()
        NSDecimalRound(&output, &input, scale, .plain)
        return output
    }
}

private extension String {
    var trimmedForExpenseStorage: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var nilIfBlank: String? {
        let value = trimmedForExpenseStorage
        return value.isEmpty ? nil : value
    }
}
