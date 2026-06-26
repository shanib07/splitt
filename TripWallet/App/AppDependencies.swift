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

        return AppDependencies(
            authenticationRepository: SupabaseAuthenticationRepository(
                httpClient: httpClient,
                sessionStore: sessionStore
            ),
            tripRepository: SupabaseTripRepository(httpClient: httpClient),
            expenseRepository: SupabaseExpenseRepository(httpClient: httpClient),
            budgetRepository: SupabaseBudgetRepository(),
            settlementRepository: SupabaseSettlementRepository(),
            realtimeSubscriptionService: SupabaseRealtimeService(configuration: configuration),
            receiptImageStorageService: SupabaseReceiptImageStorageService(
                configuration: configuration,
                sessionStore: sessionStore
            )
        )
    }
}
