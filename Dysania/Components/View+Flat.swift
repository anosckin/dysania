import SwiftUI

extension ToolbarContent {
    /// Plain buttons in the toolbar, instead of ones on a glass capsule.
    func flat() -> some ToolbarContent {
        sharedBackgroundVisibility(.hidden)
    }
}
