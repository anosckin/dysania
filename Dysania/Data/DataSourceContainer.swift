import Foundation

final class DataSourceContainer: Sendable {
    static let shared = DataSourceContainer()

    let local: LocalDataSource

    init(local: LocalDataSource = LocalDataSource(stack: .shared)) {
        self.local = local
    }
}
