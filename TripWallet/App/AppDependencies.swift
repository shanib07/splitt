import Foundation

struct AppDependencies {
    let authenticationRepository: AuthenticationRepository
    let tripRepository: TripRepository
    let expenseRepository: ExpenseRepository
    let budgetRepository: BudgetRepository
    let settlementRepository: SettlementRepository
    let realtimeSubscriptionService: RealtimeSubscriptionService
    let receiptImageStorageService: ReceiptImageStorageService

    static func live(bundle: Bundle = .main) throws -> AppDependencies {
        let configuration = try SupabaseConfiguration.load(bundle: bundle)
        let sessionStore = KeychainSessionStore()
        let httpClient = SupabaseHTTPClient(configuration: configuration)
        let tripRepository = SupabaseTripRepository(httpClient: httpClient)
        let expenseRepository = SupabaseExpenseRepository(httpClient: httpClient)

        return AppDependencies(
            authenticationRepository: SupabaseAuthenticationRepository(
                httpClient: httpClient,
                sessionStore: sessionStore
            ),
            tripRepository: tripRepository,
            expenseRepository: expenseRepository,
            budgetRepository: SupabaseBudgetRepository(
                tripRepository: tripRepository,
                expenseRepository: expenseRepository
            ),
            settlementRepository: SupabaseSettlementRepository(
                httpClient: httpClient,
                tripRepository: tripRepository,
                expenseRepository: expenseRepository
            ),
            realtimeSubscriptionService: SupabaseRealtimeService(configuration: configuration),
            receiptImageStorageService: SupabaseReceiptImageStorageService(
                configuration: configuration,
                sessionStore: sessionStore
            )
        )
    }
}
