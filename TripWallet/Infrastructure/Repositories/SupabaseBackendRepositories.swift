import Foundation

final class SupabaseTripRepository: TripRepository {
    private let httpClient: SupabaseHTTPClient
    private let calendar: Calendar

    init(httpClient: SupabaseHTTPClient, calendar: Calendar = .current) {
        self.httpClient = httpClient
        self.calendar = calendar
    }

    func listTrips(session: UserSession) async throws -> [Trip] {
        async let trips: [TripRow] = httpClient.send(
            path: "rest/v1/trips?select=*&order=starts_on.asc.nullslast",
            method: "GET",
            accessToken: session.accessToken
        )
        async let members: [TripMemberRow] = httpClient.send(
            path: "rest/v1/trip_members?select=*&removed_at=is.null&order=created_at.asc",
            method: "GET",
            accessToken: session.accessToken
        )
        async let budgets: [BudgetRow] = httpClient.send(
            path: "rest/v1/budgets?select=*",
            method: "GET",
            accessToken: session.accessToken
        )

        return try await composeTrips(trips: trips, members: members, budgets: budgets)
    }

    func fetchTrip(id: TripID, session: UserSession) async throws -> Trip {
        async let trips: [TripRow] = httpClient.send(
            path: "rest/v1/trips?select=*&id=eq.\(id.uuidString)",
            method: "GET",
            accessToken: session.accessToken
        )
        async let members: [TripMemberRow] = httpClient.send(
            path: "rest/v1/trip_members?select=*&trip_id=eq.\(id.uuidString)&removed_at=is.null&order=created_at.asc",
            method: "GET",
            accessToken: session.accessToken
        )
        async let budgets: [BudgetRow] = httpClient.send(
            path: "rest/v1/budgets?select=*&trip_id=eq.\(id.uuidString)",
            method: "GET",
            accessToken: session.accessToken
        )

        let composed = try await composeTrips(trips: trips, members: members, budgets: budgets)
        guard let trip = composed.first else {
            throw BackendError.invalidResponse
        }

        return trip
    }

    func createTrip(_ input: CreateTripInput, session: UserSession) async throws -> Trip {
        try validateTripInput(input.name, startsOn: input.startsOn, endsOn: input.endsOn)

        let tripRows: [TripRow] = try await httpClient.send(
            path: "rest/v1/trips",
            method: "POST",
            body: CreateTripRow(
                ownerId: session.userID,
                name: input.name.trimmedForStorage,
                destination: input.destination?.nilIfBlank,
                startsOn: DateOnly.string(from: input.startsOn),
                endsOn: DateOnly.string(from: input.endsOn),
                defaultCurrencyCode: input.defaultCurrencyCode.normalizedCurrencyCode,
                coverImageUrl: input.coverImageURL?.absoluteString
            ),
            accessToken: session.accessToken,
            headers: ["Prefer": "return=representation"]
        )

        guard let createdTrip = tripRows.first else {
            throw BackendError.invalidResponse
        }

        do {
            let _: EmptySupabaseResponse = try await httpClient.send(
                path: "rest/v1/trip_members",
                method: "POST",
                body: CreateTripMemberRow(
                    tripId: createdTrip.id,
                    userId: session.userID,
                    displayName: defaultDisplayName(for: session),
                    role: TripMemberRole.owner.rawValue,
                    invitedBy: nil,
                    joinedAt: Date()
                ),
                accessToken: session.accessToken,
                headers: ["Prefer": "return=minimal"]
            )

            if let initialBudget = input.initialBudget {
                try await upsertBudget(
                    amount: initialBudget,
                    currencyCode: input.defaultCurrencyCode,
                    tripID: createdTrip.id,
                    session: session
                )
            }
        } catch {
            try? await deleteTrip(id: createdTrip.id, session: session)
            throw error
        }

        return try await fetchTrip(id: createdTrip.id, session: session)
    }

    func updateTrip(id: TripID, input: UpdateTripInput, session: UserSession) async throws -> Trip {
        try validateTripInput(input.name, startsOn: input.startsOn, endsOn: input.endsOn)

        let _: [TripRow] = try await httpClient.send(
            path: "rest/v1/trips?id=eq.\(id.uuidString)",
            method: "PATCH",
            body: UpdateTripRow(
                name: input.name.trimmedForStorage,
                destination: input.destination?.nilIfBlank,
                startsOn: DateOnly.string(from: input.startsOn),
                endsOn: DateOnly.string(from: input.endsOn),
                defaultCurrencyCode: input.defaultCurrencyCode.normalizedCurrencyCode,
                coverImageUrl: input.coverImageURL?.absoluteString
            ),
            accessToken: session.accessToken,
            headers: ["Prefer": "return=representation"]
        )

        if let initialBudget = input.initialBudget {
            try await upsertBudget(
                amount: initialBudget,
                currencyCode: input.defaultCurrencyCode,
                tripID: id,
                session: session
            )
        }

        return try await fetchTrip(id: id, session: session)
    }

    func archiveTrip(id: TripID, session: UserSession) async throws -> Trip {
        let _: [TripRow] = try await httpClient.send(
            path: "rest/v1/trips?id=eq.\(id.uuidString)",
            method: "PATCH",
            body: ArchiveTripRow(archivedAt: Date()),
            accessToken: session.accessToken,
            headers: ["Prefer": "return=representation"]
        )

        return try await fetchTrip(id: id, session: session)
    }

    func deleteTrip(id: TripID, session: UserSession) async throws {
        let _: EmptySupabaseResponse = try await httpClient.send(
            path: "rest/v1/trips?id=eq.\(id.uuidString)",
            method: "DELETE",
            accessToken: session.accessToken
        )
    }

    func generateInviteCode(tripID: TripID, session: UserSession) async throws -> TripInvite {
        for _ in 0..<5 {
            let rows: [TripInviteRow] = try await httpClient.send(
                path: "rest/v1/trip_invites",
                method: "POST",
                body: CreateTripInviteRow(
                    tripId: tripID,
                    code: InviteCodeGenerator.makeCode(),
                    createdBy: session.userID
                ),
                accessToken: session.accessToken,
                headers: ["Prefer": "return=representation"]
            )

            if let row = rows.first {
                return row.toDomain()
            }
        }

        throw BackendError.invalidResponse
    }

    func joinTrip(inviteCode: String, displayName: String, session: UserSession) async throws -> Trip {
        let rows: [JoinTripResponseRow] = try await httpClient.send(
            path: "rest/v1/rpc/join_trip_with_invite",
            method: "POST",
            body: JoinTripRequestRow(
                inviteCode: inviteCode.trimmedForStorage.uppercased(),
                memberDisplayName: displayName.nilIfBlank ?? defaultDisplayName(for: session)
            ),
            accessToken: session.accessToken
        )

        guard let tripID = rows.first?.tripId else {
            throw BackendError.invalidResponse
        }

        return try await fetchTrip(id: tripID, session: session)
    }

    func leaveTrip(id: TripID, session: UserSession) async throws {
        let trip = try await fetchTrip(id: id, session: session)
        guard let member = trip.currentUserMember(userID: session.userID) else {
            throw BackendError.forbidden("Current user is not an active trip member.")
        }

        guard member.role != .owner else {
            throw BackendError.forbidden("Transfer ownership before leaving this trip.")
        }

        let _: [TripMemberRow] = try await httpClient.send(
            path: "rest/v1/trip_members?id=eq.\(member.id.uuidString)",
            method: "PATCH",
            body: RemoveTripMemberRow(removedAt: Date()),
            accessToken: session.accessToken,
            headers: ["Prefer": "return=representation"]
        )
    }

    func removeMember(memberID: TripMemberID, session: UserSession) async throws -> TripMember {
        let rows: [TripMemberRow] = try await httpClient.send(
            path: "rest/v1/trip_members?id=eq.\(memberID.uuidString)",
            method: "PATCH",
            body: RemoveTripMemberRow(removedAt: Date()),
            accessToken: session.accessToken,
            headers: ["Prefer": "return=representation"]
        )

        guard let row = rows.first else {
            throw BackendError.invalidResponse
        }

        return try row.toDomain()
    }

    func transferOwnership(tripID: TripID, newOwnerMemberID: TripMemberID, session: UserSession) async throws -> Trip {
        let rows: [TransferOwnershipResponseRow] = try await httpClient.send(
            path: "rest/v1/rpc/transfer_trip_ownership",
            method: "POST",
            body: TransferOwnershipRequestRow(
                targetTripId: tripID,
                newOwnerMemberId: newOwnerMemberID
            ),
            accessToken: session.accessToken
        )

        guard let transferredTripID = rows.first?.tripId else {
            throw BackendError.invalidResponse
        }

        return try await fetchTrip(id: transferredTripID, session: session)
    }

    func realtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor {
        RealtimeChannelDescriptor(topic: "trip:\(tripID)", schema: "public", table: "trips", filter: "id=eq.\(tripID)")
    }

    private func composeTrips(trips: [TripRow], members: [TripMemberRow], budgets: [BudgetRow]) throws -> [Trip] {
        let membersByTripID = Dictionary(grouping: try members.map { try $0.toDomain() }, by: \.tripID)
        let budgetsByTripID = Dictionary(uniqueKeysWithValues: budgets.map { ($0.tripId, $0.amount) })

        return trips.map { row in
            row.toDomain(
                members: membersByTripID[row.id] ?? [],
                initialBudget: budgetsByTripID[row.id]
            )
        }
    }

    private func upsertBudget(amount: Decimal, currencyCode: String, tripID: TripID, session: UserSession) async throws {
        guard amount >= 0 else {
            throw BackendError.validation("Initial budget must be zero or greater.")
        }

        let _: [BudgetRow] = try await httpClient.send(
            path: "rest/v1/budgets?on_conflict=trip_id",
            method: "POST",
            body: UpsertBudgetRow(
                tripId: tripID,
                amount: amount,
                currencyCode: currencyCode.normalizedCurrencyCode,
                createdBy: session.userID
            ),
            accessToken: session.accessToken,
            headers: ["Prefer": "resolution=merge-duplicates,return=representation"]
        )
    }

    private func validateTripInput(_ name: String, startsOn: Date?, endsOn: Date?) throws {
        guard !name.trimmedForStorage.isEmpty else {
            throw BackendError.validation("Trip name is required.")
        }

        if let startsOn, let endsOn, calendar.startOfDay(for: endsOn) < calendar.startOfDay(for: startsOn) {
            throw BackendError.validation("End date cannot be before start date.")
        }
    }

    private func defaultDisplayName(for session: UserSession) -> String {
        session.email?
            .split(separator: "@")
            .first
            .map(String.init)?
            .nilIfBlank ?? "Traveler"
    }
}

final class SupabaseExpenseRepository: ExpenseRepository {
    private let httpClient: SupabaseHTTPClient

    init(httpClient: SupabaseHTTPClient) {
        self.httpClient = httpClient
    }

    func listExpenses(tripID: TripID, session: UserSession) async throws -> [Expense] {
        async let expenses: [ExpenseRow] = httpClient.send(
            path: "rest/v1/expenses?select=*&trip_id=eq.\(tripID.uuidString)&order=spent_on.desc,created_at.desc",
            method: "GET",
            accessToken: session.accessToken
        )
        async let splits: [ExpenseSplitRow] = httpClient.send(
            path: "rest/v1/expense_splits?select=*&order=created_at.asc",
            method: "GET",
            accessToken: session.accessToken
        )
        async let payers: [ExpensePayerRow] = httpClient.send(
            path: "rest/v1/expense_payers?select=*&order=created_at.asc",
            method: "GET",
            accessToken: session.accessToken
        )
        async let categories = listCategories(tripID: tripID, session: session)
        async let receipts: [ReceiptPlaceholderRow] = httpClient.send(
            path: "rest/v1/receipt_images?select=*",
            method: "GET",
            accessToken: session.accessToken
        )

        let expenseRows = try await expenses
        let expenseIDs = Set(expenseRows.map(\.id))
        let splitsByExpenseID = Dictionary(grouping: try await splits.filter { expenseIDs.contains($0.expenseId) }.map { try $0.toDomain() }, by: \.expenseID)
        let payersByExpenseID = Dictionary(grouping: try await payers.filter { expenseIDs.contains($0.expenseId) }.map { $0.toDomain() }, by: \.expenseID)
        let categoriesByID = Dictionary(uniqueKeysWithValues: try await categories.map { ($0.id, $0) })
        let receiptsByExpenseID = Dictionary(uniqueKeysWithValues: try await receipts.filter { expenseIDs.contains($0.expenseId) }.map { ($0.expenseId, $0.toDomain()) })

        return expenseRows.map { row in
            row.toDomain(
                category: row.categoryId.flatMap { categoriesByID[$0] },
                payers: payersByExpenseID[row.id] ?? [],
                splits: splitsByExpenseID[row.id] ?? [],
                receiptPlaceholder: receiptsByExpenseID[row.id]
            )
        }
    }

    func listCategories(tripID: TripID, session: UserSession) async throws -> [ExpenseCategory] {
        let rows: [ExpenseCategoryRow] = try await httpClient.send(
            path: "rest/v1/categories?select=*&or=(trip_id.is.null,trip_id.eq.\(tripID.uuidString))&order=sort_order.asc,name.asc",
            method: "GET",
            accessToken: session.accessToken
        )

        return rows.map { $0.toDomain() }
    }

    func createCategory(name: String, tripID: TripID, session: UserSession) async throws -> ExpenseCategory {
        let cleanedName = name.trimmedForStorage
        guard !cleanedName.isEmpty else {
            throw BackendError.validation("Category name is required.")
        }

        let rows: [ExpenseCategoryRow] = try await httpClient.send(
            path: "rest/v1/categories",
            method: "POST",
            body: CreateExpenseCategoryRow(
                tripId: tripID,
                systemName: nil,
                name: cleanedName,
                iconName: "tag.fill",
                colorToken: "category.custom",
                sortOrder: 1_000,
                createdBy: session.userID
            ),
            accessToken: session.accessToken,
            headers: ["Prefer": "return=representation"]
        )

        guard let row = rows.first else {
            throw BackendError.invalidResponse
        }
        return row.toDomain()
    }

    func createExpense(_ payload: PersistedExpensePayload, session: UserSession) async throws -> Expense {
        let rows: [ExpenseRow] = try await httpClient.send(
            path: "rest/v1/expenses",
            method: "POST",
            body: CreateExpenseRow(
                tripId: payload.tripID,
                payerMemberId: payload.primaryPayerMemberID,
                categoryId: payload.categoryID,
                amount: payload.amount,
                currencyCode: payload.currencyCode,
                spentOn: DateOnly.string(from: payload.expenseDate) ?? "",
                title: payload.title,
                merchant: payload.title,
                note: payload.notes,
                createdBy: session.userID
            ),
            accessToken: session.accessToken,
            headers: ["Prefer": "return=representation"]
        )

        guard let row = rows.first else {
            throw BackendError.invalidResponse
        }

        do {
            try await replaceExpenseChildren(expenseID: row.id, payload: payload, session: session)
            return try await fetchExpense(id: row.id, tripID: payload.tripID, session: session)
        } catch {
            try? await deleteExpense(id: row.id, session: session)
            throw error
        }
    }

    func updateExpense(id: ExpenseID, payload: PersistedExpensePayload, session: UserSession) async throws -> Expense {
        let _: [ExpenseRow] = try await httpClient.send(
            path: "rest/v1/expenses?id=eq.\(id.uuidString)",
            method: "PATCH",
            body: UpdateExpenseRow(
                payerMemberId: payload.primaryPayerMemberID,
                categoryId: payload.categoryID,
                amount: payload.amount,
                currencyCode: payload.currencyCode,
                spentOn: DateOnly.string(from: payload.expenseDate) ?? "",
                title: payload.title,
                merchant: payload.title,
                note: payload.notes
            ),
            accessToken: session.accessToken,
            headers: ["Prefer": "return=representation"]
        )

        try await replaceExpenseChildren(expenseID: id, payload: payload, session: session)
        return try await fetchExpense(id: id, tripID: payload.tripID, session: session)
    }

    func deleteExpense(id: ExpenseID, session: UserSession) async throws {
        let _: EmptySupabaseResponse = try await httpClient.send(
            path: "rest/v1/expenses?id=eq.\(id.uuidString)",
            method: "DELETE",
            accessToken: session.accessToken
        )
    }

    func realtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor {
        RealtimeChannelDescriptor(topic: "trip:\(tripID):expenses", schema: "public", table: "expenses", filter: "trip_id=eq.\(tripID)")
    }

    func splitRealtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor {
        RealtimeChannelDescriptor(topic: "trip:\(tripID):expense-splits", schema: "public", table: "expense_splits", filter: nil)
    }

    func payerRealtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor {
        RealtimeChannelDescriptor(topic: "trip:\(tripID):expense-payers", schema: "public", table: "expense_payers", filter: nil)
    }

    func receiptRealtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor {
        RealtimeChannelDescriptor(topic: "trip:\(tripID):receipt-placeholders", schema: "public", table: "receipt_images", filter: "trip_id=eq.\(tripID)")
    }

    func categoryRealtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor {
        RealtimeChannelDescriptor(topic: "trip:\(tripID):expense-categories", schema: "public", table: "categories", filter: nil)
    }

    private func fetchExpense(id: ExpenseID, tripID: TripID, session: UserSession) async throws -> Expense {
        let expenses = try await listExpenses(tripID: tripID, session: session)
        guard let expense = expenses.first(where: { $0.id == id }) else {
            throw BackendError.invalidResponse
        }
        return expense
    }

    private func replaceExpenseChildren(expenseID: ExpenseID, payload: PersistedExpensePayload, session: UserSession) async throws {
        let _: EmptySupabaseResponse = try await httpClient.send(
            path: "rest/v1/expense_splits?expense_id=eq.\(expenseID.uuidString)",
            method: "DELETE",
            accessToken: session.accessToken
        )
        let _: EmptySupabaseResponse = try await httpClient.send(
            path: "rest/v1/expense_payers?expense_id=eq.\(expenseID.uuidString)",
            method: "DELETE",
            accessToken: session.accessToken
        )

        if !payload.splits.isEmpty {
            let _: [ExpenseSplitRow] = try await httpClient.send(
                path: "rest/v1/expense_splits",
                method: "POST",
                body: payload.splits.map {
                    CreateExpenseSplitRow(
                        expenseId: expenseID,
                        memberId: $0.memberID,
                        splitMethod: $0.splitMethod.databaseValue,
                        amount: $0.amount,
                        percentage: $0.percentage.map { $0 / 100 },
                        shares: $0.shares
                    )
                },
                accessToken: session.accessToken,
                headers: ["Prefer": "return=representation"]
            )
        }

        if !payload.payers.isEmpty {
            let _: [ExpensePayerRow] = try await httpClient.send(
                path: "rest/v1/expense_payers",
                method: "POST",
                body: payload.payers.map {
                    CreateExpensePayerRow(expenseId: expenseID, memberId: $0.memberID, amount: $0.amount)
                },
                accessToken: session.accessToken,
                headers: ["Prefer": "return=representation"]
            )
        }

        let _: EmptySupabaseResponse = try await httpClient.send(
            path: "rest/v1/receipt_images?expense_id=eq.\(expenseID.uuidString)",
            method: "DELETE",
            accessToken: session.accessToken
        )

        if payload.hasReceiptPlaceholder {
            let _: [ReceiptPlaceholderRow] = try await httpClient.send(
                path: "rest/v1/receipt_images",
                method: "POST",
                body: CreateReceiptPlaceholderRow(
                    expenseId: expenseID,
                    tripId: payload.tripID,
                    storageBucket: "receipt-images",
                    storagePath: "placeholder/\(payload.tripID.uuidString.lowercased())/\(expenseID.uuidString.lowercased())",
                    contentType: "application/x-trip-wallet-placeholder",
                    uploadedBy: session.userID
                ),
                accessToken: session.accessToken,
                headers: ["Prefer": "return=representation"]
            )
        }
    }
}

final class SupabaseBudgetRepository: BudgetRepository {
    private let tripRepository: TripRepository
    private let expenseRepository: ExpenseRepository

    init(tripRepository: TripRepository, expenseRepository: ExpenseRepository) {
        self.tripRepository = tripRepository
        self.expenseRepository = expenseRepository
    }

    func fetchBudgetSummary(tripID: TripID, session: UserSession) async throws -> TripBudgetSummary {
        async let trip = tripRepository.fetchTrip(id: tripID, session: session)
        async let expenses = expenseRepository.listExpenses(tripID: tripID, session: session)
        return try await BudgetEngine.summary(trip: trip, expenses: expenses)
    }

    func realtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor {
        RealtimeChannelDescriptor(topic: "trip:\(tripID):budget", schema: "public", table: "budgets", filter: "trip_id=eq.\(tripID)")
    }

    func realtimeDescriptors(for tripID: TripID) -> [RealtimeChannelDescriptor] {
        [
            tripRepository.realtimeDescriptor(for: tripID),
            RealtimeChannelDescriptor(topic: "trip:\(tripID):budget-members", schema: "public", table: "trip_members", filter: "trip_id=eq.\(tripID)"),
            realtimeDescriptor(for: tripID),
            expenseRepository.realtimeDescriptor(for: tripID),
            expenseRepository.splitRealtimeDescriptor(for: tripID),
            expenseRepository.payerRealtimeDescriptor(for: tripID)
        ]
    }
}

final class SupabaseSettlementRepository: SettlementRepository {
    private let httpClient: SupabaseHTTPClient
    private let tripRepository: TripRepository
    private let expenseRepository: ExpenseRepository

    init(httpClient: SupabaseHTTPClient, tripRepository: TripRepository, expenseRepository: ExpenseRepository) {
        self.httpClient = httpClient
        self.tripRepository = tripRepository
        self.expenseRepository = expenseRepository
    }

    func fetchSettlementSummary(tripID: TripID, session: UserSession) async throws -> TripSettlementSummary {
        async let trip = tripRepository.fetchTrip(id: tripID, session: session)
        async let expenses = expenseRepository.listExpenses(tripID: tripID, session: session)
        async let settlements: [SettlementRow] = httpClient.send(
            path: "rest/v1/settlements?select=*&trip_id=eq.\(tripID.uuidString)&order=created_at.desc",
            method: "GET",
            accessToken: session.accessToken
        )

        return try await SettlementEngine.summary(
            trip: trip,
            expenses: expenses,
            settlements: settlements.map { try $0.toDomain() }
        )
    }

    func markSettlementCompleted(
        _ recommendation: SettlementRecommendation,
        tripID: TripID,
        session: UserSession
    ) async throws -> Settlement {
        guard recommendation.amount > 0 else {
            throw BackendError.validation("Settlement amount must be greater than zero.")
        }

        let rows: [SettlementRow] = try await httpClient.send(
            path: "rest/v1/settlements",
            method: "POST",
            body: CreateSettlementRow(
                tripId: tripID,
                fromMemberId: recommendation.fromMemberID,
                toMemberId: recommendation.toMemberID,
                amount: recommendation.amount,
                currencyCode: recommendation.currencyCode,
                status: SettlementStatus.completed.databaseValue,
                createdBy: session.userID,
                completedAt: Date()
            ),
            accessToken: session.accessToken,
            headers: ["Prefer": "return=representation"]
        )

        guard let row = rows.first else {
            throw BackendError.invalidResponse
        }
        return try row.toDomain()
    }

    func realtimeDescriptor(for tripID: TripID) -> RealtimeChannelDescriptor {
        RealtimeChannelDescriptor(topic: "trip:\(tripID):settlements", schema: "public", table: "settlements", filter: "trip_id=eq.\(tripID)")
    }

    func realtimeDescriptors(for tripID: TripID) -> [RealtimeChannelDescriptor] {
        [
            tripRepository.realtimeDescriptor(for: tripID),
            RealtimeChannelDescriptor(topic: "trip:\(tripID):settlement-members", schema: "public", table: "trip_members", filter: "trip_id=eq.\(tripID)"),
            expenseRepository.realtimeDescriptor(for: tripID),
            expenseRepository.splitRealtimeDescriptor(for: tripID),
            expenseRepository.payerRealtimeDescriptor(for: tripID),
            realtimeDescriptor(for: tripID)
        ]
    }
}

private struct TripRow: Codable {
    let id: UUID
    let ownerId: UUID
    let name: String
    let destination: String?
    let startsOn: String?
    let endsOn: String?
    let defaultCurrencyCode: String
    let coverImageUrl: String?
    let archivedAt: Date?
    let createdAt: Date
    let updatedAt: Date

    func toDomain(members: [TripMember], initialBudget: Decimal?) -> Trip {
        Trip(
            id: id,
            ownerID: ownerId,
            name: name,
            destination: destination,
            startsOn: DateOnly.date(from: startsOn),
            endsOn: DateOnly.date(from: endsOn),
            defaultCurrencyCode: defaultCurrencyCode,
            coverImageURL: coverImageUrl.flatMap(URL.init(string:)),
            initialBudget: initialBudget,
            archivedAt: archivedAt,
            createdAt: createdAt,
            updatedAt: updatedAt,
            members: members
        )
    }
}

private struct CreateTripRow: Encodable {
    let ownerId: UUID
    let name: String
    let destination: String?
    let startsOn: String?
    let endsOn: String?
    let defaultCurrencyCode: String
    let coverImageUrl: String?
}

private struct UpdateTripRow: Encodable {
    let name: String
    let destination: String?
    let startsOn: String?
    let endsOn: String?
    let defaultCurrencyCode: String
    let coverImageUrl: String?
}

private struct ArchiveTripRow: Encodable {
    let archivedAt: Date
}

private struct TripMemberRow: Codable {
    let id: UUID
    let tripId: UUID
    let userId: UUID?
    let displayName: String
    let role: String
    let invitedBy: UUID?
    let joinedAt: Date?
    let removedAt: Date?
    let createdAt: Date
    let updatedAt: Date

    func toDomain() throws -> TripMember {
        guard let role = TripMemberRole(rawValue: role) else {
            throw BackendError.invalidResponse
        }

        return TripMember(
            id: id,
            tripID: tripId,
            userID: userId,
            displayName: displayName,
            role: role,
            invitedBy: invitedBy,
            joinedAt: joinedAt,
            removedAt: removedAt,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

private struct CreateTripMemberRow: Encodable {
    let tripId: UUID
    let userId: UUID
    let displayName: String
    let role: String
    let invitedBy: UUID?
    let joinedAt: Date
}

private struct RemoveTripMemberRow: Encodable {
    let removedAt: Date
}

private struct BudgetRow: Codable {
    let id: UUID
    let tripId: UUID
    let amount: Decimal
    let currencyCode: String
    let warningThreshold: Decimal
    let createdBy: UUID
    let createdAt: Date
    let updatedAt: Date
}

private struct UpsertBudgetRow: Encodable {
    let tripId: UUID
    let amount: Decimal
    let currencyCode: String
    let createdBy: UUID
}

private struct TripInviteRow: Codable {
    let id: UUID
    let tripId: UUID
    let code: String
    let createdBy: UUID
    let createdAt: Date
    let revokedAt: Date?

    func toDomain() -> TripInvite {
        TripInvite(
            id: id,
            tripID: tripId,
            code: code,
            createdBy: createdBy,
            createdAt: createdAt,
            revokedAt: revokedAt
        )
    }
}

private struct CreateTripInviteRow: Encodable {
    let tripId: UUID
    let code: String
    let createdBy: UUID
}

private struct JoinTripRequestRow: Encodable {
    let inviteCode: String
    let memberDisplayName: String
}

private struct JoinTripResponseRow: Decodable {
    let tripId: UUID
}

private struct TransferOwnershipRequestRow: Encodable {
    let targetTripId: UUID
    let newOwnerMemberId: UUID
}

private struct TransferOwnershipResponseRow: Decodable {
    let tripId: UUID
}

private struct ExpenseCategoryRow: Codable {
    let id: UUID
    let tripId: UUID?
    let systemName: String?
    let name: String
    let iconName: String
    let colorToken: String
    let sortOrder: Int
    let createdBy: UUID?
    let createdAt: Date
    let updatedAt: Date

    func toDomain() -> ExpenseCategory {
        ExpenseCategory(
            id: id,
            tripID: tripId,
            name: name,
            systemName: systemName,
            iconName: iconName,
            colorToken: colorToken,
            sortOrder: sortOrder,
            createdBy: createdBy,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

private struct CreateExpenseCategoryRow: Encodable {
    let tripId: UUID
    let systemName: String?
    let name: String
    let iconName: String
    let colorToken: String
    let sortOrder: Int
    let createdBy: UUID
}

private struct ExpenseRow: Codable {
    let id: UUID
    let tripId: UUID
    let payerMemberId: UUID
    let categoryId: UUID?
    let amount: Decimal
    let currencyCode: String
    let spentOn: String
    let title: String?
    let merchant: String?
    let note: String?
    let createdBy: UUID
    let createdAt: Date
    let updatedAt: Date

    func toDomain(
        category: ExpenseCategory?,
        payers: [ExpensePayer],
        splits: [ExpenseSplit],
        receiptPlaceholder: ReceiptPlaceholder?
    ) -> Expense {
        Expense(
            id: id,
            tripID: tripId,
            title: title?.nilIfBlank ?? merchant?.nilIfBlank ?? "Expense",
            notes: note,
            amount: amount,
            currencyCode: currencyCode,
            category: category,
            expenseDate: DateOnly.date(from: spentOn) ?? createdAt,
            createdBy: createdBy,
            paidByMemberID: payerMemberId,
            payers: payers,
            splits: splits,
            receiptPlaceholder: receiptPlaceholder,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

private struct CreateExpenseRow: Encodable {
    let tripId: UUID
    let payerMemberId: UUID
    let categoryId: UUID?
    let amount: Decimal
    let currencyCode: String
    let spentOn: String
    let title: String
    let merchant: String
    let note: String?
    let createdBy: UUID
}

private struct UpdateExpenseRow: Encodable {
    let payerMemberId: UUID
    let categoryId: UUID?
    let amount: Decimal
    let currencyCode: String
    let spentOn: String
    let title: String
    let merchant: String
    let note: String?
}

private struct ExpensePayerRow: Codable {
    let id: UUID
    let expenseId: UUID
    let memberId: UUID
    let amount: Decimal
    let createdAt: Date
    let updatedAt: Date

    func toDomain() -> ExpensePayer {
        ExpensePayer(
            id: id,
            expenseID: expenseId,
            memberID: memberId,
            amount: amount,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

private struct CreateExpensePayerRow: Encodable {
    let expenseId: UUID
    let memberId: UUID
    let amount: Decimal
}

private struct ExpenseSplitRow: Codable {
    let id: UUID
    let expenseId: UUID
    let memberId: UUID
    let splitMethod: String
    let amount: Decimal?
    let percentage: Decimal?
    let shares: Decimal?
    let createdAt: Date
    let updatedAt: Date

    func toDomain() throws -> ExpenseSplit {
        guard let method = ExpenseSplitMethod(databaseValue: splitMethod) else {
            throw BackendError.invalidResponse
        }

        return ExpenseSplit(
            id: id,
            expenseID: expenseId,
            memberID: memberId,
            splitMethod: method,
            amount: amount ?? 0,
            percentage: percentage.map { $0 * 100 },
            shares: shares,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

private struct CreateExpenseSplitRow: Encodable {
    let expenseId: UUID
    let memberId: UUID
    let splitMethod: String
    let amount: Decimal
    let percentage: Decimal?
    let shares: Decimal?
}

private struct ReceiptPlaceholderRow: Codable {
    let id: UUID
    let expenseId: UUID
    let tripId: UUID
    let storageBucket: String
    let storagePath: String
    let contentType: String
    let uploadedBy: UUID
    let createdAt: Date
    let updatedAt: Date

    func toDomain() -> ReceiptPlaceholder {
        ReceiptPlaceholder(
            id: id,
            expenseID: expenseId,
            tripID: tripId,
            storagePath: storagePath,
            contentType: contentType,
            uploadedBy: uploadedBy,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

private struct CreateReceiptPlaceholderRow: Encodable {
    let expenseId: UUID
    let tripId: UUID
    let storageBucket: String
    let storagePath: String
    let contentType: String
    let uploadedBy: UUID
}

private struct SettlementRow: Codable {
    let id: UUID
    let tripId: UUID
    let fromMemberId: UUID
    let toMemberId: UUID
    let amount: Decimal
    let currencyCode: String
    let status: String
    let createdBy: UUID
    let completedAt: Date?
    let createdAt: Date
    let updatedAt: Date

    func toDomain() throws -> Settlement {
        guard let status = SettlementStatus(databaseValue: status) else {
            throw BackendError.invalidResponse
        }

        return Settlement(
            id: id,
            tripID: tripId,
            fromMemberID: fromMemberId,
            toMemberID: toMemberId,
            amount: amount,
            currencyCode: currencyCode,
            status: status,
            createdBy: createdBy,
            createdAt: createdAt,
            updatedAt: updatedAt,
            completedAt: completedAt
        )
    }
}

private struct CreateSettlementRow: Encodable {
    let tripId: UUID
    let fromMemberId: UUID
    let toMemberId: UUID
    let amount: Decimal
    let currencyCode: String
    let status: String
    let createdBy: UUID
    let completedAt: Date
}

private enum DateOnly {
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func string(from date: Date?) -> String? {
        guard let date else { return nil }
        return formatter.string(from: date)
    }

    static func date(from string: String?) -> Date? {
        guard let string else { return nil }
        return formatter.date(from: string)
    }
}

private extension ExpenseSplitMethod {
    init?(databaseValue: String) {
        switch databaseValue {
        case "equal":
            self = .equal
        case "exact_amount":
            self = .customAmount
        case "percentage":
            self = .percentage
        case "shares":
            self = .shares
        default:
            return nil
        }
    }

    var databaseValue: String {
        switch self {
        case .equal:
            return "equal"
        case .customAmount:
            return "exact_amount"
        case .percentage:
            return "percentage"
        case .shares:
            return "shares"
        }
    }
}

private extension SettlementStatus {
    init?(databaseValue: String) {
        switch databaseValue {
        case "suggested", "pending":
            self = .pending
        case "completed":
            self = .completed
        case "dismissed":
            self = .pending
        default:
            return nil
        }
    }

    var databaseValue: String {
        switch self {
        case .pending:
            return "suggested"
        case .completed:
            return "completed"
        }
    }
}

private enum InviteCodeGenerator {
    private static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    static func makeCode() -> String {
        let suffix = String((0..<6).map { _ in alphabet.randomElement() ?? "X" })
        return "TW-\(suffix)"
    }
}

private extension String {
    var trimmedForStorage: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var nilIfBlank: String? {
        let value = trimmedForStorage
        return value.isEmpty ? nil : value
    }

    var normalizedCurrencyCode: String {
        trimmedForStorage.uppercased().prefix(3).description
    }
}
