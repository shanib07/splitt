import SwiftUI

struct TripsRootView: View {
    let dependencies: AppDependencies
    @StateObject private var viewModel: TripsRootViewModel

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        _viewModel = StateObject(
            wrappedValue: TripsRootViewModel(
                authenticationUseCases: AuthenticationUseCases(repository: dependencies.authenticationRepository),
                tripUseCases: TripUseCases(
                    repository: dependencies.tripRepository,
                    realtimeSubscriptionService: dependencies.realtimeSubscriptionService
                ),
                expenseUseCases: ExpenseUseCases(
                    repository: dependencies.expenseRepository,
                    realtimeSubscriptionService: dependencies.realtimeSubscriptionService
                )
            )
        )
    }

    var body: some View {
        Group {
            switch viewModel.state {
            case .restoring:
                ProgressView()
                    .controlSize(.large)
                    .task {
                        await viewModel.restoreSession()
                    }
            case .signedOut:
                AuthenticationView(viewModel: viewModel)
            case .signedIn(let session):
                TripListView(
                    viewModel: TripListViewModel(
                        session: session,
                        authenticationUseCases: viewModel.authenticationUseCases,
                        tripUseCases: viewModel.tripUseCases,
                        expenseUseCases: viewModel.expenseUseCases,
                        onSignedOut: viewModel.markSignedOut
                    )
                )
            }
        }
        .tint(.black)
    }
}

@MainActor
final class TripsRootViewModel: ObservableObject {
    enum State {
        case restoring
        case signedOut
        case signedIn(UserSession)
    }

    let authenticationUseCases: AuthenticationUseCases
    let tripUseCases: TripUseCases
    let expenseUseCases: ExpenseUseCases
    @Published var state: State = .restoring
    @Published var email = ""
    @Published var password = ""
    @Published var errorMessage: String?
    @Published var isWorking = false

    init(authenticationUseCases: AuthenticationUseCases, tripUseCases: TripUseCases, expenseUseCases: ExpenseUseCases) {
        self.authenticationUseCases = authenticationUseCases
        self.tripUseCases = tripUseCases
        self.expenseUseCases = expenseUseCases
    }

    func restoreSession() async {
        do {
            if let session = try await authenticationUseCases.restoreSession() {
                state = .signedIn(session)
            } else {
                state = .signedOut
            }
        } catch {
            errorMessage = error.tripWalletMessage
            state = .signedOut
        }
    }

    func signIn() async {
        await authenticate { try await authenticationUseCases.signIn(email: email, password: password) }
    }

    func signUp() async {
        await authenticate { try await authenticationUseCases.signUp(email: email, password: password) }
    }

    func markSignedOut() {
        state = .signedOut
    }

    private func authenticate(_ action: () async throws -> UserSession) async {
        errorMessage = nil
        isWorking = true
        defer { isWorking = false }

        do {
            state = .signedIn(try await action())
        } catch {
            errorMessage = error.tripWalletMessage
        }
    }
}

private struct AuthenticationView: View {
    @ObservedObject var viewModel: TripsRootViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            Spacer()

            VStack(alignment: .leading, spacing: 8) {
                Text("Trip Wallet")
                    .font(.system(size: 46, weight: .bold, design: .default))
                    .tracking(0)
                Text("Shared travel, clearly held.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 14) {
                TextField("Email", text: $viewModel.email)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled()
                    .tripTextField()
                SecureField("Password", text: $viewModel.password)
                    .tripTextField()
            }

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            HStack(spacing: 12) {
                Button("Sign In") {
                    Task { await viewModel.signIn() }
                }
                .buttonStyle(PrimaryTripButtonStyle())

                Button("Create Account") {
                    Task { await viewModel.signUp() }
                }
                .buttonStyle(SecondaryTripButtonStyle())
            }
            .disabled(viewModel.isWorking)

            Spacer()
        }
        .padding(28)
        .background(Color.tripBackground)
    }
}

private struct TripListView: View {
    @StateObject private var viewModel: TripListViewModel
    @State private var isShowingCreateTrip = false
    @State private var isShowingJoinTrip = false

    init(viewModel: TripListViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 34) {
                    header

                    if viewModel.isLoading && viewModel.trips.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 180)
                    } else if viewModel.visibleTrips.isEmpty {
                        emptyState
                    } else {
                        tripSection("Active Trips", trips: viewModel.activeTrips)
                        tripSection("Upcoming Trips", trips: viewModel.upcomingTrips)
                        tripSection("Completed Trips", trips: viewModel.completedTrips)
                    }

                    if !viewModel.archivedTrips.isEmpty {
                        tripSection("Archived", trips: viewModel.archivedTrips)
                    }
                }
                .padding(24)
            }
            .background(Color.tripBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        isShowingJoinTrip = true
                    } label: {
                        Image(systemName: "person.badge.plus")
                    }
                    .accessibilityLabel("Join Trip")

                    Button {
                        isShowingCreateTrip = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Create Trip")
                }

                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Task { await viewModel.signOut() }
                    } label: {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                    }
                    .accessibilityLabel("Sign Out")
                }
            }
            .refreshable {
                await viewModel.loadTrips()
            }
            .task {
                await viewModel.start()
            }
            .sheet(isPresented: $isShowingCreateTrip) {
                TripFormView(
                    title: "Create Trip",
                    form: TripFormState(),
                    isReadOnly: false,
                    submitTitle: "Create"
                ) { form in
                    try await viewModel.createTrip(form.input)
                }
            }
            .sheet(isPresented: $isShowingJoinTrip) {
                JoinTripView { code, displayName in
                    try await viewModel.joinTrip(inviteCode: code, displayName: displayName)
                }
            }
            .alert("Trip Wallet", isPresented: .constant(viewModel.errorMessage != nil)) {
                Button("OK") {
                    viewModel.errorMessage = nil
                }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Trips")
                .font(.system(size: 48, weight: .bold))
                .tracking(0)
            Text("A clean home for every shared journey.")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 28)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("No trips yet")
                .font(.title.weight(.bold))
            Text("Create a trip or enter an invite code to begin.")
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button("Create Trip") {
                    isShowingCreateTrip = true
                }
                .buttonStyle(PrimaryTripButtonStyle())

                Button("Join") {
                    isShowingJoinTrip = true
                }
                .buttonStyle(SecondaryTripButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 80)
    }

    @ViewBuilder
    private func tripSection(_ title: String, trips: [Trip]) -> some View {
        if !trips.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text(title.uppercased())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                LazyVStack(spacing: 10) {
                    ForEach(trips) { trip in
                        NavigationLink {
                            TripDetailView(
                                trip: trip,
                                session: viewModel.session,
                                tripUseCases: viewModel.tripUseCases,
                                expenseUseCases: viewModel.expenseUseCases,
                                onTripsChanged: {
                                    Task { await viewModel.loadTrips() }
                                }
                            )
                        } label: {
                            TripRowView(trip: trip)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

@MainActor
final class TripListViewModel: ObservableObject {
    let session: UserSession
    let authenticationUseCases: AuthenticationUseCases
    let tripUseCases: TripUseCases
    let expenseUseCases: ExpenseUseCases
    private let onSignedOut: () -> Void
    private var hasStarted = false
    private var observationTask: Task<Void, Never>?

    @Published var trips: [Trip] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    init(
        session: UserSession,
        authenticationUseCases: AuthenticationUseCases,
        tripUseCases: TripUseCases,
        expenseUseCases: ExpenseUseCases,
        onSignedOut: @escaping () -> Void
    ) {
        self.session = session
        self.authenticationUseCases = authenticationUseCases
        self.tripUseCases = tripUseCases
        self.expenseUseCases = expenseUseCases
        self.onSignedOut = onSignedOut
    }

    deinit {
        observationTask?.cancel()
    }

    var visibleTrips: [Trip] {
        trips.filter { $0.status != .archived }
    }

    var activeTrips: [Trip] {
        trips.filter { $0.status == .active }
    }

    var upcomingTrips: [Trip] {
        trips.filter { $0.status == .upcoming }
    }

    var completedTrips: [Trip] {
        trips.filter { $0.status == .completed }
    }

    var archivedTrips: [Trip] {
        trips.filter { $0.status == .archived }
    }

    func start() async {
        guard !hasStarted else {
            return
        }

        hasStarted = true
        await loadTrips()
        observationTask = Task { [weak self] in
            guard let self else { return }
            for await _ in tripUseCases.observeTripLifecycle(session: session) {
                await self.loadTrips()
            }
        }
    }

    func loadTrips() async {
        isLoading = true
        defer { isLoading = false }

        do {
            trips = try await tripUseCases.listTrips(session: session)
        } catch {
            errorMessage = error.tripWalletMessage
        }
    }

    func createTrip(_ input: CreateTripInput) async throws {
        _ = try await tripUseCases.createTrip(input, session: session)
        await loadTrips()
    }

    func joinTrip(inviteCode: String, displayName: String) async throws {
        _ = try await tripUseCases.joinTrip(inviteCode: inviteCode, displayName: displayName, session: session)
        await loadTrips()
    }

    func signOut() async {
        do {
            try await authenticationUseCases.signOut()
            onSignedOut()
        } catch {
            errorMessage = error.tripWalletMessage
        }
    }
}

private struct TripRowView: View {
    let trip: Trip

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(trip.name)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.primary)
                    Text(trip.destination.nilDash)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(trip.defaultCurrencyCode)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.black)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            HStack {
                Label(trip.dateRangeText, systemImage: "calendar")
                Spacer()
                Label("\(trip.members.count)", systemImage: "person.2")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(18)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.black.opacity(0.08), lineWidth: 1)
        }
    }
}

private struct TripDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var trip: Trip
    let session: UserSession
    let tripUseCases: TripUseCases
    let expenseUseCases: ExpenseUseCases
    let onTripsChanged: () -> Void

    @State private var inviteCode: String?
    @State private var errorMessage: String?
    @State private var isShowingEdit = false
    @State private var confirmation: TripConfirmation?

    init(
        trip: Trip,
        session: UserSession,
        tripUseCases: TripUseCases,
        expenseUseCases: ExpenseUseCases,
        onTripsChanged: @escaping () -> Void
    ) {
        _trip = State(initialValue: trip)
        self.session = session
        self.tripUseCases = tripUseCases
        self.expenseUseCases = expenseUseCases
        self.onTripsChanged = onTripsChanged
    }

    private var isOwner: Bool {
        trip.ownerID == session.userID
    }

    private var isArchived: Bool {
        trip.status == .archived
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(trip.status.rawValue.uppercased())
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(trip.name)
                        .font(.system(size: 44, weight: .bold))
                        .tracking(0)
                    Text(trip.destination.nilDash)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }

                detailGrid

                if let inviteCode {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Invite Code")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(inviteCode)
                            .font(.title.weight(.bold).monospaced())
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                members
                ExpenseSectionView(
                    trip: trip,
                    session: session,
                    expenseUseCases: expenseUseCases,
                    isReadOnly: isArchived
                )
            }
            .padding(24)
        }
        .background(Color.tripBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if isOwner && !isArchived {
                    Button {
                        Task { await generateInviteCode() }
                    } label: {
                        Image(systemName: "link")
                    }
                    .accessibilityLabel("Generate Invite Code")

                    Button {
                        isShowingEdit = true
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityLabel("Edit Trip")
                }

                Menu {
                    if !isOwner && !isArchived {
                        Button("Leave Trip", role: .destructive) {
                            confirmation = .leave
                        }
                    }

                    if isOwner && trip.status == .completed {
                        Button("Archive Trip") {
                            confirmation = .archive
                        }
                    }

                    if isOwner {
                        Button("Delete Trip", role: .destructive) {
                            confirmation = .delete
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $isShowingEdit) {
            TripFormView(
                title: "Edit Trip",
                form: TripFormState(trip: trip),
                isReadOnly: isArchived,
                submitTitle: "Save"
            ) { form in
                trip = try await tripUseCases.updateTrip(id: trip.id, input: form.updateInput, session: session)
                onTripsChanged()
            }
        }
        .confirmationDialog(
            "Confirm Action",
            isPresented: .constant(confirmation != nil),
            titleVisibility: .visible
        ) {
            if let confirmation {
                Button(confirmation.title, role: confirmation.role) {
                    Task { await perform(confirmation) }
                }
                Button("Cancel", role: .cancel) {
                    self.confirmation = nil
                }
            }
        } message: {
            Text(confirmation?.message ?? "")
        }
        .alert("Trip Wallet", isPresented: .constant(errorMessage != nil)) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var detailGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            DetailTile(title: "Dates", value: trip.dateRangeText)
            DetailTile(title: "Currency", value: trip.defaultCurrencyCode)
            DetailTile(title: "Members", value: "\(trip.members.count)")
            DetailTile(title: "Budget", value: trip.budgetText)
        }
    }

    private var members: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Members")
                .font(.title2.weight(.bold))
            ForEach(trip.members) { member in
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(member.displayName)
                            .font(.headline)
                        Text(member.role.rawValue.capitalized)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isOwner && member.userID != session.userID && !isArchived {
                        Button(role: .destructive) {
                            confirmation = .remove(member)
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .accessibilityLabel("Remove \(member.displayName)")
                    }
                }
                .padding(.vertical, 8)
                Divider()
            }
        }
    }

    private func generateInviteCode() async {
        do {
            inviteCode = try await tripUseCases.generateInviteCode(tripID: trip.id, session: session).code
        } catch {
            errorMessage = error.tripWalletMessage
        }
    }

    private func perform(_ confirmation: TripConfirmation) async {
        self.confirmation = nil
        do {
            switch confirmation {
            case .leave:
                try await tripUseCases.leaveTrip(id: trip.id, session: session)
                onTripsChanged()
                dismiss()
            case .archive:
                trip = try await tripUseCases.archiveTrip(id: trip.id, session: session)
                onTripsChanged()
            case .delete:
                try await tripUseCases.deleteTrip(id: trip.id, session: session)
                onTripsChanged()
                dismiss()
            case .remove(let member):
                _ = try await tripUseCases.removeMember(memberID: member.id, session: session)
                trip = Trip(
                    id: trip.id,
                    ownerID: trip.ownerID,
                    name: trip.name,
                    destination: trip.destination,
                    startsOn: trip.startsOn,
                    endsOn: trip.endsOn,
                    defaultCurrencyCode: trip.defaultCurrencyCode,
                    coverImageURL: trip.coverImageURL,
                    initialBudget: trip.initialBudget,
                    archivedAt: trip.archivedAt,
                    createdAt: trip.createdAt,
                    updatedAt: trip.updatedAt,
                    members: trip.members.filter { $0.id != member.id }
                )
                onTripsChanged()
            }
        } catch {
            errorMessage = error.tripWalletMessage
        }
    }
}

private enum TripConfirmation: Identifiable {
    case leave
    case archive
    case delete
    case remove(TripMember)

    var id: String {
        switch self {
        case .leave:
            return "leave"
        case .archive:
            return "archive"
        case .delete:
            return "delete"
        case .remove(let member):
            return "remove-\(member.id)"
        }
    }

    var title: String {
        switch self {
        case .leave:
            return "Leave Trip"
        case .archive:
            return "Archive Trip"
        case .delete:
            return "Delete Trip"
        case .remove(let member):
            return "Remove \(member.displayName)"
        }
    }

    var message: String {
        switch self {
        case .leave:
            return "You will lose access to this trip."
        case .archive:
            return "Archived trips become read-only."
        case .delete:
            return "This permanently deletes the trip and its related records."
        case .remove:
            return "This member will lose access to the trip."
        }
    }

    var role: ButtonRole? {
        switch self {
        case .archive:
            return nil
        case .leave, .delete, .remove:
            return .destructive
        }
    }
}

private struct DetailTile: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline)
                .minimumScaleFactor(0.75)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
        .padding(14)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct ExpenseSectionView: View {
    @StateObject private var viewModel: ExpenseSectionViewModel
    @State private var isShowingCreateExpense = false
    @State private var editingExpense: Expense?

    init(trip: Trip, session: UserSession, expenseUseCases: ExpenseUseCases, isReadOnly: Bool) {
        _viewModel = StateObject(
            wrappedValue: ExpenseSectionViewModel(
                trip: trip,
                session: session,
                expenseUseCases: expenseUseCases,
                isReadOnly: isReadOnly
            )
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                Text("Expenses")
                    .font(.title2.weight(.bold))
                Spacer()
                if !viewModel.isReadOnly {
                    Button {
                        isShowingCreateExpense = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.headline)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.black)
                    .accessibilityLabel("Add Expense")
                }
            }

            if viewModel.isLoading && viewModel.expenses.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else if viewModel.expenses.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No expenses yet")
                        .font(.headline)
                    Text("Add the first shared cost for this trip.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 30)
            } else {
                expenseGroup("Today", expenses: viewModel.todayExpenses)
                expenseGroup("Yesterday", expenses: viewModel.yesterdayExpenses)
                expenseGroup("Earlier", expenses: viewModel.earlierExpenses)
            }
        }
        .task {
            await viewModel.start()
        }
        .refreshable {
            await viewModel.load()
        }
        .fullScreenCover(isPresented: $isShowingCreateExpense) {
            ExpenseFormView(
                title: "Add Expense",
                form: ExpenseFormState(trip: viewModel.trip, categories: viewModel.categories, currentUserID: viewModel.session.userID),
                categories: viewModel.categories,
                members: viewModel.trip.members.filter(\.isActive),
                submitTitle: "Save",
                allowsDelete: false,
                onSubmit: { form in
                    try await viewModel.createExpense(form.createInput)
                },
                onDelete: nil
            )
        }
        .fullScreenCover(item: $editingExpense) { expense in
            ExpenseFormView(
                title: "Edit Expense",
                form: ExpenseFormState(trip: viewModel.trip, categories: viewModel.categories, currentUserID: viewModel.session.userID, expense: expense),
                categories: viewModel.categories,
                members: viewModel.trip.members.filter(\.isActive),
                submitTitle: "Save",
                allowsDelete: viewModel.canManage(expense),
                onSubmit: { form in
                    try await viewModel.updateExpense(expense, input: form.updateInput)
                },
                onDelete: {
                    try await viewModel.deleteExpense(expense)
                }
            )
        }
        .alert("Trip Wallet", isPresented: .constant(viewModel.errorMessage != nil)) {
            Button("OK") { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    @ViewBuilder
    private func expenseGroup(_ title: String, expenses: [Expense]) -> some View {
        if !expenses.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title.uppercased())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                LazyVStack(spacing: 10) {
                    ForEach(expenses) { expense in
                        Button {
                            editingExpense = expense
                        } label: {
                            ExpenseCardView(expense: expense, trip: viewModel.trip)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

@MainActor
private final class ExpenseSectionViewModel: ObservableObject {
    let trip: Trip
    let session: UserSession
    let expenseUseCases: ExpenseUseCases
    let isReadOnly: Bool
    private var hasStarted = false
    private var observationTask: Task<Void, Never>?

    @Published var expenses: [Expense] = []
    @Published var categories: [ExpenseCategory] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    init(trip: Trip, session: UserSession, expenseUseCases: ExpenseUseCases, isReadOnly: Bool) {
        self.trip = trip
        self.session = session
        self.expenseUseCases = expenseUseCases
        self.isReadOnly = isReadOnly
    }

    deinit {
        observationTask?.cancel()
    }

    var todayExpenses: [Expense] {
        expenses.filter { Calendar.current.isDateInToday($0.expenseDate) }
    }

    var yesterdayExpenses: [Expense] {
        expenses.filter { Calendar.current.isDateInYesterday($0.expenseDate) }
    }

    var earlierExpenses: [Expense] {
        expenses.filter {
            !Calendar.current.isDateInToday($0.expenseDate) &&
            !Calendar.current.isDateInYesterday($0.expenseDate)
        }
    }

    func start() async {
        guard !hasStarted else {
            return
        }

        hasStarted = true
        await load()
        observationTask = Task { [weak self] in
            guard let self else { return }
            for await _ in expenseUseCases.observeExpenseChanges(tripID: trip.id, session: session) {
                await self.load()
            }
        }
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }

        do {
            async let loadedExpenses = expenseUseCases.listExpenses(tripID: trip.id, session: session)
            async let loadedCategories = expenseUseCases.listCategories(tripID: trip.id, session: session)
            expenses = try await loadedExpenses
            categories = try await loadedCategories
        } catch {
            errorMessage = error.tripWalletMessage
        }
    }

    func createExpense(_ input: CreateExpenseInput) async throws {
        _ = try await expenseUseCases.createExpense(input, members: trip.members, session: session)
        await load()
    }

    func updateExpense(_ expense: Expense, input: UpdateExpenseInput) async throws {
        guard canManage(expense) else {
            throw BackendError.forbidden("Only the creator can edit this expense.")
        }
        _ = try await expenseUseCases.updateExpense(
            id: expense.id,
            input: input,
            tripID: trip.id,
            members: trip.members,
            session: session
        )
        await load()
    }

    func deleteExpense(_ expense: Expense) async throws {
        guard canManage(expense) else {
            throw BackendError.forbidden("Only the creator can delete this expense.")
        }
        try await expenseUseCases.deleteExpense(id: expense.id, session: session)
        await load()
    }

    func canManage(_ expense: Expense) -> Bool {
        expense.createdBy == session.userID && !isReadOnly
    }
}

private struct ExpenseCardView: View {
    let expense: Expense
    let trip: Trip

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: expense.category?.iconName ?? "tag.fill")
                .font(.headline)
                .frame(width: 34, height: 34)
                .background(Color.black)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(expense.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(expense.moneyText)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.primary)
                }

                HStack(spacing: 10) {
                    Text(expense.category?.name ?? "Miscellaneous")
                    Text(expense.paidByText(in: trip))
                    Text(expense.splitMethod.displayName)
                    Text(expense.expenseDate.formatted(date: .abbreviated, time: .omitted))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        }
        .padding(16)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.black.opacity(0.08), lineWidth: 1)
        }
    }
}

private struct ExpenseFormView: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @State var form: ExpenseFormState
    let categories: [ExpenseCategory]
    let members: [TripMember]
    let submitTitle: String
    let allowsDelete: Bool
    let onSubmit: (ExpenseFormState) async throws -> Void
    let onDelete: (() async throws -> Void)?

    @State private var errorMessage: String?
    @State private var isWorking = false
    @State private var isShowingDeleteConfirmation = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title)
                            .font(.system(size: 42, weight: .bold))
                            .tracking(0)
                        Text(form.currencyCode.uppercased())
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 20)

                    primaryFields
                    payerFields
                    splitFields
                    notesAndReceipt

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }

                    Button(submitTitle) {
                        Task { await submit() }
                    }
                    .buttonStyle(PrimaryTripButtonStyle())
                    .disabled(isWorking)

                    if allowsDelete {
                        Button("Delete Expense", role: .destructive) {
                            isShowingDeleteConfirmation = true
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                }
                .padding(24)
            }
            .background(Color.tripBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
            .confirmationDialog(
                "Delete Expense",
                isPresented: $isShowingDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete Expense", role: .destructive) {
                    Task { await delete() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently deletes the expense, its payer records, splits, and receipt placeholder.")
            }
        }
    }

    private var primaryFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("Title", text: $form.title)
                .tripTextField()
            TextField("Amount", text: $form.amount)
                .keyboardType(.decimalPad)
                .tripTextField()
            TextField("Currency", text: $form.currencyCode)
                .textInputAutocapitalization(.characters)
                .tripTextField()
            DatePicker("Date", selection: $form.expenseDate, displayedComponents: .date)
                .font(.headline)

            Picker("Category", selection: $form.categoryID) {
                Text("Miscellaneous").tag(Optional<ExpenseCategoryID>.none)
                ForEach(categories) { category in
                    Text(category.name).tag(Optional(category.id))
                }
            }
            .pickerStyle(.menu)

            TextField("Custom Category", text: $form.customCategoryName)
                .tripTextField()
        }
    }

    private var payerFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Paid By")
                .font(.title3.weight(.bold))
            ForEach($form.memberRows) { $row in
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(row.name, isOn: $row.isPayer)
                        .font(.headline)
                    if row.isPayer {
                        TextField("Paid Amount", text: $row.payerAmount)
                            .keyboardType(.decimalPad)
                            .tripTextField()
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var splitFields: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Split")
                .font(.title3.weight(.bold))
            Picker("Split Method", selection: $form.splitMethod) {
                ForEach(ExpenseSplitMethod.allCases, id: \.self) { method in
                    Text(method.displayName).tag(method)
                }
            }
            .pickerStyle(.segmented)

            ForEach($form.memberRows) { $row in
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(row.name, isOn: $row.isIncluded)
                        .font(.headline)
                    if row.isIncluded && form.splitMethod != .equal {
                        TextField(form.splitMethod.inputPlaceholder, text: $row.splitValue)
                            .keyboardType(.decimalPad)
                            .tripTextField()
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var notesAndReceipt: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("Notes", text: $form.notes, axis: .vertical)
                .lineLimit(3...5)
                .tripTextField()

            VStack(alignment: .leading, spacing: 10) {
                Text("Receipt")
                    .font(.title3.weight(.bold))
                HStack(spacing: 12) {
                    Button(form.hasReceiptPlaceholder ? "View Placeholder" : "Attach Image") {
                        form.hasReceiptPlaceholder = true
                    }
                    .buttonStyle(SecondaryTripButtonStyle())

                    if form.hasReceiptPlaceholder {
                        Button("Delete Placeholder", role: .destructive) {
                            form.hasReceiptPlaceholder = false
                        }
                        .buttonStyle(SecondaryTripButtonStyle())
                    }
                }
                if form.hasReceiptPlaceholder {
                    Text("Receipt image placeholder attached. OCR and parsing are not active.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func submit() async {
        errorMessage = nil
        isWorking = true
        defer { isWorking = false }

        do {
            try form.validate()
            try await onSubmit(form)
            dismiss()
        } catch {
            errorMessage = error.tripWalletMessage
        }
    }

    private func delete() async {
        guard let onDelete else {
            return
        }
        errorMessage = nil
        isWorking = true
        defer { isWorking = false }

        do {
            try await onDelete()
            dismiss()
        } catch {
            errorMessage = error.tripWalletMessage
        }
    }
}

private struct ExpenseFormState {
    let tripID: TripID
    var title: String = ""
    var amount: String = ""
    var currencyCode: String
    var categoryID: ExpenseCategoryID?
    var customCategoryName: String = ""
    var expenseDate = Date()
    var splitMethod: ExpenseSplitMethod = .equal
    var notes: String = ""
    var hasReceiptPlaceholder = false
    var memberRows: [ExpenseMemberFormRow]

    init(trip: Trip, categories: [ExpenseCategory], currentUserID: UUID, expense: Expense? = nil) {
        tripID = trip.id
        currencyCode = expense?.currencyCode ?? trip.defaultCurrencyCode
        title = expense?.title ?? ""
        if let expense {
            amount = expense.amount.amountText
            categoryID = expense.category?.id
            expenseDate = expense.expenseDate
            splitMethod = expense.splitMethod
            notes = expense.notes ?? ""
            hasReceiptPlaceholder = expense.receiptPlaceholder != nil
        }

        let payerByMemberID = Dictionary(uniqueKeysWithValues: (expense?.payers ?? []).map { ($0.memberID, $0.amount) })
        let splitByMemberID = Dictionary(uniqueKeysWithValues: (expense?.splits ?? []).map { ($0.memberID, $0) })
        let currentMemberID = trip.currentUserMember(userID: currentUserID)?.id ?? trip.members.first(where: \.isActive)?.id

        memberRows = trip.members.filter(\.isActive).map { member in
            let split = splitByMemberID[member.id]
            return ExpenseMemberFormRow(
                memberID: member.id,
                name: member.displayName,
                isPayer: payerByMemberID[member.id] != nil || (expense == nil && member.id == currentMemberID),
                payerAmount: payerByMemberID[member.id]?.amountText ?? "",
                isIncluded: split != nil || expense == nil,
                splitValue: split?.formValue(for: expense?.splitMethod ?? .equal) ?? ""
            )
        }

        _ = categories
    }

    var createInput: CreateExpenseInput {
        CreateExpenseInput(
            tripID: tripID,
            title: title,
            amount: decimalAmount,
            currencyCode: currencyCode,
            categoryID: customCategoryName.nilIfBlank == nil ? categoryID : nil,
            customCategoryName: customCategoryName.nilIfBlank,
            expenseDate: expenseDate,
            payers: payerInputs,
            splitMethod: splitMethod,
            splitInputs: splitInputs,
            notes: notes.nilIfBlank,
            hasReceiptPlaceholder: hasReceiptPlaceholder
        )
    }

    var updateInput: UpdateExpenseInput {
        UpdateExpenseInput(
            title: title,
            amount: decimalAmount,
            currencyCode: currencyCode,
            categoryID: customCategoryName.nilIfBlank == nil ? categoryID : nil,
            customCategoryName: customCategoryName.nilIfBlank,
            expenseDate: expenseDate,
            payers: payerInputs,
            splitMethod: splitMethod,
            splitInputs: splitInputs,
            notes: notes.nilIfBlank,
            hasReceiptPlaceholder: hasReceiptPlaceholder
        )
    }

    private var decimalAmount: Decimal {
        Decimal(string: amount.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }

    private var payerInputs: [ExpensePayerInput] {
        let selected = memberRows.filter(\.isPayer)
        return selected.map { row in
            let parsed = Decimal(string: row.payerAmount.trimmingCharacters(in: .whitespacesAndNewlines))
            let payerAmount = selected.count == 1 && parsed == nil ? decimalAmount : (parsed ?? 0)
            return ExpensePayerInput(memberID: row.memberID, amount: payerAmount)
        }
    }

    private var splitInputs: [ExpenseSplitInput] {
        memberRows.filter(\.isIncluded).map { row in
            let value = Decimal(string: row.splitValue.trimmingCharacters(in: .whitespacesAndNewlines))
            switch splitMethod {
            case .equal:
                return ExpenseSplitInput(memberID: row.memberID, amount: nil, percentage: nil, shares: nil)
            case .customAmount:
                return ExpenseSplitInput(memberID: row.memberID, amount: value, percentage: nil, shares: nil)
            case .percentage:
                return ExpenseSplitInput(memberID: row.memberID, amount: nil, percentage: value, shares: nil)
            case .shares:
                return ExpenseSplitInput(memberID: row.memberID, amount: nil, percentage: nil, shares: value)
            }
        }
    }

    func validate() throws {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw BackendError.validation("Expense title is required.")
        }
        guard decimalAmount > 0 else {
            throw BackendError.validation("Expense amount must be greater than zero.")
        }
        guard currencyCode.trimmingCharacters(in: .whitespacesAndNewlines).count == 3 else {
            throw BackendError.validation("Currency must be a three-letter code.")
        }
        guard memberRows.contains(where: \.isPayer) else {
            throw BackendError.validation("Select at least one payer.")
        }
        guard memberRows.contains(where: \.isIncluded) else {
            throw BackendError.validation("Include at least one split member.")
        }
    }
}

private struct ExpenseMemberFormRow: Identifiable, Equatable {
    let id = UUID()
    let memberID: TripMemberID
    let name: String
    var isPayer: Bool
    var payerAmount: String
    var isIncluded: Bool
    var splitValue: String
}

private struct TripFormView: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @State var form: TripFormState
    let isReadOnly: Bool
    let submitTitle: String
    let onSubmit: (TripFormState) async throws -> Void
    @State private var errorMessage: String?
    @State private var isWorking = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Trip Name", text: $form.name)
                    TextField("Destination", text: $form.destination)
                    TextField("Currency", text: $form.currencyCode)
                        .textInputAutocapitalization(.characters)
                    DatePicker("Start Date", selection: $form.startsOn, displayedComponents: .date)
                    DatePicker("End Date", selection: $form.endsOn, displayedComponents: .date)
                    TextField("Initial Budget", text: $form.initialBudget)
                        .keyboardType(.decimalPad)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .disabled(isReadOnly || isWorking)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(submitTitle) {
                        Task { await submit() }
                    }
                    .disabled(isReadOnly || isWorking)
                }
            }
        }
    }

    private func submit() async {
        errorMessage = nil
        isWorking = true
        defer { isWorking = false }

        do {
            try form.validate()
            try await onSubmit(form)
            dismiss()
        } catch {
            errorMessage = error.tripWalletMessage
        }
    }
}

private struct JoinTripView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var inviteCode = ""
    @State private var displayName = ""
    @State private var errorMessage: String?
    @State private var isWorking = false
    let onJoin: (String, String) async throws -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Invite Code", text: $inviteCode)
                        .textInputAutocapitalization(.characters)
                    TextField("Display Name", text: $displayName)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Join Trip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Join") {
                        Task { await join() }
                    }
                    .disabled(isWorking)
                }
            }
        }
    }

    private func join() async {
        errorMessage = nil
        isWorking = true
        defer { isWorking = false }

        do {
            guard !inviteCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw BackendError.validation("Invite code is required.")
            }
            try await onJoin(inviteCode, displayName)
            dismiss()
        } catch {
            errorMessage = error.tripWalletMessage
        }
    }
}

private struct TripFormState {
    var name: String = ""
    var destination: String = ""
    var currencyCode: String = "USD"
    var startsOn: Date = Date()
    var endsOn: Date = Calendar.current.date(byAdding: .day, value: 5, to: Date()) ?? Date()
    var initialBudget: String = ""

    init() {}

    init(trip: Trip) {
        name = trip.name
        destination = trip.destination ?? ""
        currencyCode = trip.defaultCurrencyCode
        startsOn = trip.startsOn ?? Date()
        endsOn = trip.endsOn ?? Calendar.current.date(byAdding: .day, value: 5, to: Date()) ?? Date()
        if let budget = trip.initialBudget {
            initialBudget = NSDecimalNumber(decimal: budget).stringValue
        }
    }

    var input: CreateTripInput {
        CreateTripInput(
            name: name,
            destination: destination.nilIfBlank,
            defaultCurrencyCode: currencyCode,
            startsOn: startsOn,
            endsOn: endsOn,
            coverImageURL: nil,
            initialBudget: decimalBudget
        )
    }

    var updateInput: UpdateTripInput {
        UpdateTripInput(
            name: name,
            destination: destination.nilIfBlank,
            defaultCurrencyCode: currencyCode,
            startsOn: startsOn,
            endsOn: endsOn,
            coverImageURL: nil,
            initialBudget: decimalBudget
        )
    }

    private var decimalBudget: Decimal? {
        Decimal(string: initialBudget.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func validate() throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw BackendError.validation("Trip name is required.")
        }
        guard currencyCode.trimmingCharacters(in: .whitespacesAndNewlines).count == 3 else {
            throw BackendError.validation("Currency must be a three-letter code.")
        }
        guard Calendar.current.startOfDay(for: endsOn) >= Calendar.current.startOfDay(for: startsOn) else {
            throw BackendError.validation("End date cannot be before start date.")
        }
        if !initialBudget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, decimalBudget == nil {
            throw BackendError.validation("Initial budget must be a number.")
        }
    }
}

private struct PrimaryTripButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(configuration.isPressed ? Color.black.opacity(0.78) : Color.black)
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct SecondaryTripButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(configuration.isPressed ? Color.black.opacity(0.08) : Color.white)
            .foregroundStyle(.black)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.black.opacity(0.12), lineWidth: 1)
            }
    }
}

private extension View {
    func tripTextField() -> some View {
        padding(14)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.black.opacity(0.10), lineWidth: 1)
            }
    }
}

private extension Color {
    static let tripBackground = Color(red: 0.96, green: 0.955, blue: 0.94)
}

private extension Trip {
    var dateRangeText: String {
        switch (startsOn, endsOn) {
        case (.some(let start), .some(let end)):
            return "\(start.formatted(date: .abbreviated, time: .omitted)) - \(end.formatted(date: .abbreviated, time: .omitted))"
        case (.some(let start), .none):
            return start.formatted(date: .abbreviated, time: .omitted)
        case (.none, .some(let end)):
            return end.formatted(date: .abbreviated, time: .omitted)
        case (.none, .none):
            return "Dates not set"
        }
    }

    var budgetText: String {
        guard let initialBudget else {
            return "Not set"
        }

        return "\(defaultCurrencyCode) \(NSDecimalNumber(decimal: initialBudget).stringValue)"
    }
}

private extension Expense {
    var moneyText: String {
        "\(currencyCode) \(amount.amountText)"
    }

    func paidByText(in trip: Trip) -> String {
        if payers.count > 1 {
            return "\(payers.count) payers"
        }

        let memberID = payers.first?.memberID ?? paidByMemberID
        let name = trip.members.first { $0.id == memberID }?.displayName ?? "Member"
        return "Paid by \(name)"
    }
}

private extension ExpenseSplit {
    func formValue(for method: ExpenseSplitMethod) -> String {
        switch method {
        case .equal:
            return ""
        case .customAmount:
            return amount.amountText
        case .percentage:
            return percentage?.amountText ?? ""
        case .shares:
            return shares?.amountText ?? ""
        }
    }
}

private extension ExpenseSplitMethod {
    var displayName: String {
        switch self {
        case .equal:
            return "Equal"
        case .customAmount:
            return "Custom"
        case .percentage:
            return "Percent"
        case .shares:
            return "Shares"
        }
    }

    var inputPlaceholder: String {
        switch self {
        case .equal:
            return ""
        case .customAmount:
            return "Amount"
        case .percentage:
            return "Percentage"
        case .shares:
            return "Shares"
        }
    }
}

private extension Decimal {
    var amountText: String {
        NSDecimalNumber(decimal: self).stringValue
    }
}

private extension Optional where Wrapped == String {
    var nilDash: String {
        switch self {
        case .some(let value) where !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty:
            return value
        default:
            return "-"
        }
    }
}

private extension String {
    var nilIfBlank: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

private extension Error {
    var tripWalletMessage: String {
        if let backendError = self as? BackendError {
            switch backendError {
            case .missingConfiguration(let key):
                return "Missing configuration: \(key)."
            case .invalidResponse:
                return "The server response could not be read."
            case .unauthorized:
                return "Your session has expired. Sign in again."
            case .notImplemented(let feature):
                return "\(feature) is not implemented."
            case .validation(let message), .forbidden(let message):
                return message
            }
        }

        return localizedDescription
    }
}
