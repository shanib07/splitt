import SwiftUI

struct RootView: View {
    let dependenciesResult: Result<AppDependencies, Error>

    init(dependenciesResult: Result<AppDependencies, Error> = Result { try AppDependencies.live() }) {
        self.dependenciesResult = dependenciesResult
    }

    var body: some View {
        switch dependenciesResult {
        case .success(let dependencies):
            TripsRootView(dependencies: dependencies)
        case .failure(let error):
            VStack(alignment: .leading, spacing: 14) {
                Text("Trip Wallet")
                    .font(.largeTitle.weight(.bold))
                Text("Configuration is missing.")
                    .font(.title3)
                Text(error.localizedDescription)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(28)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Color(red: 0.96, green: 0.955, blue: 0.94))
        }
    }
}

#Preview {
    RootView(dependenciesResult: .failure(BackendError.missingConfiguration("SUPABASE_URL")))
}
