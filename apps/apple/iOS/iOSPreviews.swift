// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
//
// Xcode previews. Everything here is inside #Preview macros, which could not be checked
// without Xcode: if this file will not compile, delete it — nothing else refers to it.
import EMTKit
import SwiftUI

#Preview("App") {
    RootView()
}

#Preview("Clock") {
    ClockScreen()
}

#Preview("Clock, dark, largest type") {
    ClockScreen()
        .preferredColorScheme(.dark)
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Convert") {
    ConverterScreen()
}

#Preview("My Day") {
    MyDayScreen()
}

#Preview("My Day row") {
    List(MyDay.rows(for: DayAnchor.defaults, on: Date(), timeZone: .current).prefix(1)) { row in
        MyDayRowView(row: row, title: .constant(row.anchor.title), time: .constant(row.date))
    }
}

#Preview("About") {
    AboutScreen()
}
