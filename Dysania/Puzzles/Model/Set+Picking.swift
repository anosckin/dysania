import Foundation

extension Set {
    /// Picks it, or takes it back. Once there are as many as the limit, no more can be picked.
    mutating func toggle(_ member: Element, limit: Int) {
        if contains(member) {
            remove(member)
        } else if count < limit {
            insert(member)
        }
    }
}
