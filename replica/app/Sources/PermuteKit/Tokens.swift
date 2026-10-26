import SwiftUI

// Design tokens — single source of truth in code.
// Generated from replica/design/tokens.json (replica-design).
// Components must use these roles; raw hex outside this file is forbidden.

public enum Tokens {

    public enum Color {
        public static let bg = SwiftUI.Color(hex: 0x161618)
        public static let surface = SwiftUI.Color(hex: 0x1e1e21)
        public static let surfaceHeader = SwiftUI.Color(hex: 0x26262b)
        public static let border = SwiftUI.Color(hex: 0x33333a)
        public static let borderInput = SwiftUI.Color(hex: 0x6b6b73)
        public static let text = SwiftUI.Color(hex: 0xf5f5f7)
        public static let textMuted = SwiftUI.Color(hex: 0x9a9aa0)
        public static let accent = SwiftUI.Color(hex: 0x1f63e0)
        public static let onAccent = SwiftUI.Color(hex: 0xffffff)
        public static let danger = SwiftUI.Color(hex: 0xff453a)
        public static let success = SwiftUI.Color(hex: 0x32d74b)
        public static let warning = SwiftUI.Color(hex: 0xffd60a)
    }

    // NB: not named `Type` — that would collide with metatype syntax.
    public enum Typography {
        public static let xs = Font.system(size: 11, weight: .medium)
        public static let sm = Font.system(size: 13, weight: .regular)
        public static let base = Font.system(size: 15, weight: .regular)
        public static let lg = Font.system(size: 17, weight: .semibold)
        public static let xl = Font.system(size: 22, weight: .bold)
        public static let display = Font.system(size: 32, weight: .bold)
    }

    public enum Space {
        public static let s1: CGFloat = 4
        public static let s2: CGFloat = 8
        public static let s3: CGFloat = 12
        public static let s4: CGFloat = 16
        public static let s6: CGFloat = 24
        public static let s8: CGFloat = 32
    }

    public enum Radius {
        public static let sm: CGFloat = 5
        public static let md: CGFloat = 8
        public static let lg: CGFloat = 14
    }

    public enum Motion {
        public static let fast: Double = 0.12
        public static let base: Double = 0.2
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xff) / 255,
            green: Double((hex >> 8) & 0xff) / 255,
            blue: Double(hex & 0xff) / 255
        )
    }
}
