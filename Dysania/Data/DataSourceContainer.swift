import Foundation

final class DataSourceContainer: Sendable {
    static let shared = DataSourceContainer()

    let local: LocalDataSourceProtocol

    init(local: LocalDataSourceProtocol = LocalDataSource(stack: .shared)) {
        self.local = local
    }
}
