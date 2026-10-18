import AppKit
import SwiftUI

enum Console {
    static let ink = Color(hex: 0x1A1A19)
    static let paper = Color(hex: 0xF4F4F2)
    static let secondary = Color(hex: 0x5A5A56)
    static let tertiary = Color(hex: 0x7A7A76)
    static let muted = Color(hex: 0xA3A39E)
    static let border = Color(hex: 0xC9C9C4)
    static let softBorder = Color(hex: 0xE2E2DE)
    static let controlBorder = Color(hex: 0xB8B8B3)
    static let runningRow = Color(hex: 0xE9E9E4)
    static let hoverRow = Color(hex: 0xE6E6E2)
    static let coral = Color(hex: 0xFF5A48)
    static let idle = Color(hex: 0xA19E96)

    private static let hasMono = NSFont(name: "SpaceMono-Regular", size: 12) != nil
    private static let hasGrotesk = NSFontManager.shared.availableMembers(ofFontFamily: "Space Grotesk") != nil

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        hasMono ? .custom("Space Mono", size: size).weight(weight) : .system(size: size, weight: weight, design: .monospaced)
    }

    static func grotesk(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        hasGrotesk ? .custom("Space Grotesk", size: size).weight(weight) : .system(size: size, weight: weight)
    }

    static func monoNSFont(_ size: CGFloat) -> NSFont {
        NSFont(name: "SpaceMono-Regular", size: size) ?? .monospacedDigitSystemFont(ofSize: size, weight: .regular)
    }

    static func registerFonts() {
        var urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? []
        #if SWIFT_PACKAGE
            if urls.isEmpty { urls = Bundle.module.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [] }
        #endif
        for url in urls { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
    }

    static func money(_ value: Double) -> String { Store.shared.data.currencySymbol + Format.moneyString(value) }

    static func rate(_ value: Double) -> String {
        let amount = value == value.rounded() ? String(format: "%.0f", value) : Format.moneyString(value)
        return "\(Store.shared.data.currencySymbol)\(amount)/h"
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

struct ConsoleMicroLabel: View {
    let text: String
    var color: Color = Console.tertiary

    var body: some View {
        Text(text.uppercased())
            .font(Console.mono(10))
            .tracking(1.2)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

struct ConsoleKeyBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Console.mono(10))
            .foregroundStyle(Console.tertiary)
            .frame(width: 16, height: 16)
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(text.isEmpty ? .clear : Console.controlBorder, lineWidth: 1))
    }
}

struct ConsoleOutlinedButton: ButtonStyle {
    var foreground: Color = Console.ink
    var border: Color = Console.controlBorder
    var height: CGFloat = 22

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 10)
            .frame(minHeight: height)
            .foregroundStyle(foreground)
            .background(configuration.isPressed ? Console.hoverRow : .clear)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(border, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

/// Full-width console row (task and action rows). Highlight feedback uses the
/// button's pressed state: on macOS 26, `.onHover` tracking areas inside an
/// NSHostingView on a borderless NSPanel swallow mouse events and buttons stop
/// responding to clicks, so hover styling is deliberately not used here.
struct ConsoleRowButtonStyle: ButtonStyle {
    var base: Color = .clear
    var textColor: Color = Console.ink

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(textColor)
            .background(configuration.isPressed ? Console.hoverRow : base)
    }
}

extension Notification.Name {
    static let tockShowNewProject = Notification.Name("TockShowNewProject")
    static let tockShowNewTask = Notification.Name("TockShowNewTask")
}
