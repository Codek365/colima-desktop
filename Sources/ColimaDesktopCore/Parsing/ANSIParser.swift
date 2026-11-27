import AppKit
import Foundation

public enum ANSIParser {
    private static let oscRegex = try! NSRegularExpression(
        pattern: "\u{1b}\\][^\u{07}\u{1b}]*(\u{07}|\u{1b}\\\\)",
        options: []
    )
    private static let nonSGRCSIRegex = try! NSRegularExpression(
        pattern: "\u{1b}\\[[0-9;?]*[A-Za-ln-z]",
        options: []
    )
    private static let sgrRegex = try! NSRegularExpression(
        pattern: "\u{1b}\\[([0-9;]*)m",
        options: []
    )
    private static let anyANSIRegex = try! NSRegularExpression(
        pattern: "\u{1b}(\\[[0-9;?]*[A-Za-z]|\\][^\u{07}\u{1b}]*(\u{07}|\u{1b}\\\\)|[()][A-Za-z0-9])",
        options: []
    )

    public static func stripControlSequences(_ text: String) -> String {
        let range1 = NSRange(location: 0, length: (text as NSString).length)
        let withoutOSC = oscRegex.stringByReplacingMatches(in: text, options: [], range: range1, withTemplate: "")
        let range2 = NSRange(location: 0, length: (withoutOSC as NSString).length)
        return nonSGRCSIRegex.stringByReplacingMatches(in: withoutOSC, options: [], range: range2, withTemplate: "")
    }

    public static func stripANSI(_ text: String) -> String {
        let range = NSRange(location: 0, length: (text as NSString).length)
        return anyANSIRegex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "")
    }

    public static func attributedString(
        from text: String,
        font: NSFont = .monospacedSystemFont(ofSize: 12, weight: .regular),
        defaultColor: NSColor = NSColor(calibratedWhite: 0.91, alpha: 1.0)
    ) -> NSAttributedString {
        let cleaned = stripControlSequences(text)
        let result = NSMutableAttributedString()

        var currentColor = defaultColor
        var isBold = false

        let ns = cleaned as NSString
        let matches = sgrRegex.matches(in: cleaned, options: [], range: NSRange(location: 0, length: ns.length))
        var cursor = 0

        func currentAttributes() -> [NSAttributedString.Key: Any] {
            let effectiveFont: NSFont
            if isBold {
                effectiveFont = .monospacedSystemFont(ofSize: font.pointSize, weight: .semibold)
            } else {
                effectiveFont = font
            }
            return [
                .font: effectiveFont,
                .foregroundColor: currentColor
            ]
        }

        for match in matches {
            let fullRange = match.range
            if fullRange.location > cursor {
                let chunk = ns.substring(with: NSRange(location: cursor, length: fullRange.location - cursor))
                result.append(NSAttributedString(string: chunk, attributes: currentAttributes()))
            }

            let codeString = ns.substring(with: match.range(at: 1))
            let codes = codeString.isEmpty ? [0] : codeString.split(separator: ";").compactMap { Int($0) }
            var i = 0
            while i < codes.count {
                let code = codes[i]
                switch code {
                case 0:
                    currentColor = defaultColor
                    isBold = false
                case 1:
                    isBold = true
                case 22:
                    isBold = false
                case 30: currentColor = NSColor(calibratedRed: 0.35, green: 0.38, blue: 0.44, alpha: 1)
                case 31: currentColor = NSColor(calibratedRed: 0.97, green: 0.45, blue: 0.45, alpha: 1)
                case 32: currentColor = NSColor(calibratedRed: 0.36, green: 0.87, blue: 0.56, alpha: 1)
                case 33: currentColor = NSColor(calibratedRed: 0.96, green: 0.78, blue: 0.34, alpha: 1)
                case 34: currentColor = NSColor(calibratedRed: 0.44, green: 0.70, blue: 0.99, alpha: 1)
                case 35: currentColor = NSColor(calibratedRed: 0.82, green: 0.58, blue: 0.98, alpha: 1)
                case 36: currentColor = NSColor(calibratedRed: 0.35, green: 0.84, blue: 0.92, alpha: 1)
                case 37: currentColor = NSColor(calibratedWhite: 0.90, alpha: 1)
                case 39: currentColor = defaultColor
                case 90: currentColor = NSColor(calibratedWhite: 0.55, alpha: 1)
                case 91: currentColor = NSColor(calibratedRed: 1.0, green: 0.54, blue: 0.54, alpha: 1)
                case 92: currentColor = NSColor(calibratedRed: 0.48, green: 0.94, blue: 0.65, alpha: 1)
                case 93: currentColor = NSColor(calibratedRed: 1.0, green: 0.86, blue: 0.46, alpha: 1)
                case 94: currentColor = NSColor(calibratedRed: 0.56, green: 0.78, blue: 1.0, alpha: 1)
                case 95: currentColor = NSColor(calibratedRed: 0.89, green: 0.69, blue: 1.0, alpha: 1)
                case 96: currentColor = NSColor(calibratedRed: 0.49, green: 0.91, blue: 0.97, alpha: 1)
                case 97: currentColor = .white
                case 38:
                    if i + 2 < codes.count && codes[i + 1] == 5 {
                        currentColor = xterm256Color(codes[i + 2])
                        i += 2
                    } else if i + 4 < codes.count && codes[i + 1] == 2 {
                        currentColor = NSColor(
                            calibratedRed: CGFloat(codes[i + 2]) / 255.0,
                            green: CGFloat(codes[i + 3]) / 255.0,
                            blue: CGFloat(codes[i + 4]) / 255.0,
                            alpha: 1
                        )
                        i += 4
                    }
                default:
                    break
                }
                i += 1
            }

            cursor = fullRange.location + fullRange.length
        }

        if cursor < ns.length {
            let tail = ns.substring(from: cursor)
            result.append(NSAttributedString(string: tail, attributes: currentAttributes()))
        }

        return result
    }

    private static func xterm256Color(_ idx: Int) -> NSColor {
        let clamped = max(0, min(255, idx))
        if clamped < 16 {
            let table: [NSColor] = [
                NSColor(calibratedWhite: 0.25, alpha: 1),
                NSColor(calibratedRed: 0.85, green: 0.32, blue: 0.32, alpha: 1),
                NSColor(calibratedRed: 0.30, green: 0.80, blue: 0.48, alpha: 1),
                NSColor(calibratedRed: 0.90, green: 0.72, blue: 0.28, alpha: 1),
                NSColor(calibratedRed: 0.38, green: 0.65, blue: 0.96, alpha: 1),
                NSColor(calibratedRed: 0.76, green: 0.50, blue: 0.92, alpha: 1),
                NSColor(calibratedRed: 0.30, green: 0.80, blue: 0.88, alpha: 1),
                NSColor(calibratedWhite: 0.86, alpha: 1),
                NSColor(calibratedWhite: 0.50, alpha: 1),
                NSColor(calibratedRed: 1.0, green: 0.48, blue: 0.48, alpha: 1),
                NSColor(calibratedRed: 0.45, green: 0.92, blue: 0.62, alpha: 1),
                NSColor(calibratedRed: 1.0, green: 0.85, blue: 0.40, alpha: 1),
                NSColor(calibratedRed: 0.52, green: 0.76, blue: 1.0, alpha: 1),
                NSColor(calibratedRed: 0.88, green: 0.64, blue: 1.0, alpha: 1),
                NSColor(calibratedRed: 0.48, green: 0.92, blue: 0.98, alpha: 1),
                .white
            ]
            return table[clamped]
        }
        if clamped >= 232 {
            let gray = CGFloat(8 + (clamped - 232) * 10) / 255.0
            return NSColor(calibratedWhite: max(0.2, gray), alpha: 1)
        }
        let n = clamped - 16
        let r = n / 36
        let g = (n % 36) / 6
        let b = n % 6
        let levels: [CGFloat] = [0, 95, 135, 175, 215, 255]
        return NSColor(
            calibratedRed: levels[r] / 255.0,
            green: levels[g] / 255.0,
            blue: levels[b] / 255.0,
            alpha: 1
        )
    }
}
