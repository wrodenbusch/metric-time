// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
//
// Xcode previews. Everything here is inside #Preview macros, which could not be checked
// without Xcode: if this file will not compile, delete it — nothing else refers to it.
import SwiftUI

#Preview("Menu panel") {
    MenuPanel(clock: MenuClock())
}

#Preview("Set clock section") {
    SetClockSection(clock: MenuClock(), isShown: .constant(true))
        .padding()
        .frame(width: 360)
}
