import SwiftUI

extension Image {
    /// The app's own symbol, a kite on a wavy tail, shown in the menu bar and the panel's header.
    /// It's a custom symbol in the asset catalog, made from Apple's custom-symbol template, so it
    /// follows the menu bar's size, weight and appearance the way Apple's symbols do. Ryan chose it
    /// over the earlier balloon on fahlman/Kite#6. `.kite` is the name Xcode generates from the
    /// catalog, so a missing or renamed symbol fails the build instead of showing nothing.
    static var appSymbol: Image { Image(.kite) }
}
