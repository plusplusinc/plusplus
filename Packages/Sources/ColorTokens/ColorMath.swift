import Foundation
import SwiftUI

/// An opaque sRGB color as gamma-encoded components from 0 to 1: what a hex literal names.
package nonisolated struct RGB: Hashable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    /// `RGB(0x158645)`.
    init(_ hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    package init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    func resolved(opacity: Double = 1) -> Color.Resolved {
        Color.Resolved(
            colorSpace: .sRGB,
            red: Float(red),
            green: Float(green),
            blue: Float(blue),
            opacity: Float(opacity),
        )
    }

    /// WCAG 2's relative luminance.
    var luminance: Double {
        0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

/// WCAG 2's contrast ratio of two opaque colors.
package nonisolated func contrast(_ first: RGB, _ second: RGB) -> Double {
    let (one, two) = (first.luminance, second.luminance)
    return (max(one, two) + 0.05) / (min(one, two) + 0.05)
}

private nonisolated func linear(_ value: Double) -> Double {
    value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
}
