import Foundation

protocol RealtimeSubscriptionService {
    func subscribe(to descriptors: [RealtimeChannelDescriptor], accessToken: String) -> AsyncStream<Void>
    func tripUpdatesDescriptor(tripID: TripID) -> RealtimeChannelDescriptor
    func memberChangesDescriptor(tripID: TripID) -> RealtimeChannelDescriptor
    func expenseCreationDescriptor(tripID: TripID) -> RealtimeChannelDescriptor
    func expenseUpdatesDescriptor(tripID: TripID) -> RealtimeChannelDescriptor
    func settlementUpdatesDescriptor(tripID: TripID) -> RealtimeChannelDescriptor
    func budgetUpdatesDescriptor(tripID: TripID) -> RealtimeChannelDescriptor
}

protocol ReceiptImageStorageService {
    func uploadReceiptImage(_ request: ReceiptImageUploadRequest) async throws -> StoredReceiptImage
    func deleteReceiptImage(at storagePath: String) async throws
}
