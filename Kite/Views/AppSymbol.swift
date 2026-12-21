import SwiftUI

extension Image {
    /// The app's own symbol, a kite, for the menu bar and the panel's header. It's a custom symbol
    /// made from Apple's template, so it takes the menu bar's size, weight and appearance the way
    /// Apple's symbols do. `.kite` is the name Xcode generates from the asset catalog, so a missing
    /// or renamed symbol fails the build instead of showing nothing.
    static var appSymbol: Image { Image(.kite) }
}
