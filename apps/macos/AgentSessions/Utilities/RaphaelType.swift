import SwiftUI
import AppKit
import CoreText

/// Alegreya, the website's text face, bundled under the SIL Open Font License
/// (`Resources/Fonts/OFL.txt`). Titles, result text and the reader use it;
/// dense controls keep the system font.
enum RaphaelType {
    enum Face: String, CaseIterable {
        case regular = "Alegreya-Regular"
        case medium = "AlegreyaRoman-Medium"
        case bold = "AlegreyaRoman-Bold"
        case italic = "Alegreya-Italic"
        case mediumItalic = "AlegreyaItalic-Medium"
    }

    static var bundledFonts: URL? { Bundle.main.resourceURL?.appendingPathComponent("Fonts", isDirectory: true) }

    /// Registers every `.ttf` in `directory` for this process and returns the faces still missing.
    @discardableResult
    static func register(fontsIn directory: URL) -> [Face] {
        let fonts = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for url in fonts where url.pathExtension == "ttf" {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return Face.allCases.filter { NSFont(name: $0.rawValue, size: 12) == nil }
    }

    static func font(_ size: CGFloat, _ face: Face = .regular) -> Font {
        .custom(face.rawValue, fixedSize: size)
    }

    static func nsFont(_ size: CGFloat, _ face: Face = .regular) -> NSFont {
        NSFont(name: face.rawValue, size: size) ?? .systemFont(ofSize: size)
    }
}
