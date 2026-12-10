import SwiftUI
import AppKit

/// Presentation of the conversation reader: how each block kind is labelled,
/// tinted and laid out. The cell and the controller's height measurement both
/// read `TranscriptReaderStyle.Geometry`, so what is drawn and what is reserved
/// cannot drift apart.
enum TranscriptReaderStyle {
    typealias Kind = SessionTranscriptBuilder.LogicalBlock.Kind

    enum Treatment: Hashable {
        /// The user's turn: a card with a hairline, the column's full width.
        case bubble
        /// Unboxed text on the window.
        case prose
        /// Soft neutral-tinted block (errors, review summaries).
        case callout
        /// One quiet disclosure line; the body is shown only when expanded.
        case event
        /// Hairline between turns.
        case separator
    }

    static let measure: CGFloat = 600
    static let gutter: CGFloat = 40
    static let bubbleRadius: CGFloat = 12
    static let calloutRadius: CGFloat = 10
    static let surfacePadding = CGSize(width: LayoutTokens.lg, height: LayoutTokens.md)
    static let captionHeight: CGFloat = 16
    static let sourceLineHeight: CGFloat = 16
    static let sourceLineGap: CGFloat = LayoutTokens.sm
    static let captionGap: CGFloat = LayoutTokens.xs
    static let messageSpacing: CGFloat = LayoutTokens.xl
    static let followOnSpacing: CGFloat = LayoutTokens.sm
    static let eventHeight: CGFloat = 26
    static let eventSpacing: CGFloat = LayoutTokens.xs
    static let eventIndent: CGFloat = 22
    static let separatorHeight: CGFloat = LayoutTokens.lg
    static let showAllHeight: CGFloat = 22
    static let toolBodyLineLimit = 20
    static let flashAlpha: CGFloat = 0.22

    static let disclosureAnimation = Animation.spring(response: 0.3, dampingFraction: 0.82)
    static let disclosureTiming = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)
    static let disclosureDuration: TimeInterval = 0.28

    static func treatment(kind: Kind, isToolRow: Bool, isHighlighted: Bool) -> Treatment {
        if isToolRow { return .event }
        switch kind {
        case .user: return isHighlighted ? .callout : .bubble
        case .assistant: return isHighlighted ? .callout : .prose
        case .error: return .callout
        case .toolCall, .toolOut: return .event
        case .meta: return .separator
        }
    }

    static func title(_ kind: Kind) -> String {
        switch kind {
        case .user: return "You"
        case .assistant: return "Assistant"
        case .toolCall: return "Tool"
        case .toolOut: return "Output"
        case .error: return "Error"
        case .meta: return ""
        }
    }

    static func symbol(_ kind: Kind, isGroup: Bool = false) -> String {
        if isGroup { return "square.stack.3d.up" }
        switch kind {
        case .user: return "person.fill"
        case .assistant: return "text.bubble"
        case .toolCall: return "wrench.adjustable"
        case .toolOut: return "text.alignleft"
        case .error: return "exclamationmark.triangle.fill"
        case .meta: return "minus"
        }
    }

    static func tint(_ kind: Kind) -> NSColor {
        switch kind {
        case .error: return .systemRed
        case .user: return Graphite.secondary
        case .assistant, .toolCall, .toolOut, .meta: return .secondaryLabelColor
        }
    }

    /// Fill behind a message's text, or nil for unboxed prose and event rows.
    static func fill(_ treatment: Treatment, kind: Kind) -> NSColor? {
        switch treatment {
        case .bubble: return Graphite.card
        case .callout where kind == .error: return NSColor.systemRed.withAlphaComponent(0.14)
        case .callout: return Graphite.card
        case .prose, .event, .separator: return nil
        }
    }

    /// Cards carry a hairline; prose and events have none.
    static func border(_ treatment: Treatment) -> NSColor? {
        treatment == .bubble || treatment == .callout ? Graphite.hairline : nil
    }

    /// Inline and fenced code use SF Mono.
    static func markdownBaseFont(size: CGFloat) -> NSFont { .monospacedSystemFont(ofSize: size, weight: .regular) }

    /// Prose is the system font, a step and a half above the code face.
    static func proseFont(_ kind: Kind, size: CGFloat) -> NSFont {
        .systemFont(ofSize: size + 1.5)
    }

    static func proseInk(_ kind: Kind) -> NSColor { Graphite.primary }

    static func codeFont(size: CGFloat) -> NSFont { .monospacedSystemFont(ofSize: max(9, size - 1), weight: .regular) }
    static let captionFont = NSFont.systemFont(ofSize: 12)
    static let sourceLineFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)

    /// The source line closes a turn: the last assistant row before the user speaks again.
    static func sourceLineRowIDs(_ rows: [BlockRowModel]) -> Set<Int> {
        var ids = Set<Int>()
        var pending: Int?
        for row in rows where !row.isMeta {
            if row.isToolCard { continue }
            switch row.primaryBlock.kind {
            case .assistant: pending = row.id
            case .user:
                if let pending { ids.insert(pending) }
                pending = nil
            default: break
            }
        }
        if let pending { ids.insert(pending) }
        return ids
    }

    /// Speaker captions mark the start of a turn: the first user row after the
    /// assistant spoke, and the first assistant/error row after the user did.
    static func captionRowIDs(_ rows: [BlockRowModel]) -> Set<Int> {
        var ids = Set<Int>()
        var lastSpeakerWasUser: Bool?
        for row in rows where !row.isMeta {
            let isUser = !row.isToolCard && row.primaryBlock.kind == .user
            if !row.isToolCard, lastSpeakerWasUser != isUser { ids.insert(row.id) }
            lastSpeakerWasUser = isUser
        }
        return ids
    }

    /// Frames for one row, in a flipped coordinate space of the row's width.
    struct Geometry: Equatable {
        var caption: CGRect = .zero
        var surface: CGRect = .zero
        var body: CGRect = .zero
        var showAll: CGRect = .zero
        var images: CGRect = .zero
        var sourceLine: CGRect = .zero
        var rail: CGRect = .zero
        var height: CGFloat = 0
    }

    struct Content: Equatable {
        var treatment: Treatment
        var hasCaption = false
        var hasSourceLine = false
        var isExpanded = false
        var bodySize: CGSize = .zero
        var showAllHeight: CGFloat = 0
        var imagesHeight: CGFloat = 0
    }

    /// The reading column starts at the gutter, under the conversation's title.
    static func column(width: CGFloat) -> (x: CGFloat, width: CGFloat) {
        let available = max(1, width - 2 * gutter)
        return (gutter, min(measure, available))
    }

    /// Width the body text wraps at for a treatment in a row of `rowWidth`.
    static func bodyWidth(_ treatment: Treatment, rowWidth: CGFloat) -> CGFloat {
        let columnWidth = column(width: rowWidth).width
        switch treatment {
        case .bubble, .callout: return max(1, columnWidth - 2 * surfacePadding.width)
        case .event: return max(1, columnWidth - eventIndent)
        case .prose, .separator: return columnWidth
        }
    }

    static func geometry(_ content: Content, rowWidth: CGFloat) -> Geometry {
        let (x, columnWidth) = column(width: rowWidth)
        var g = Geometry()
        let body = content.bodySize
        switch content.treatment {
        case .separator:
            g.surface = CGRect(x: x, y: separatorHeight / 2, width: columnWidth, height: 1)
            g.height = separatorHeight
        case .event:
            g.caption = CGRect(x: x, y: eventSpacing, width: columnWidth, height: eventHeight)
            var y = g.caption.maxY
            if content.isExpanded {
                let top = y
                g.body = CGRect(x: x + eventIndent, y: y + LayoutTokens.xs, width: bodyWidth(.event, rowWidth: rowWidth), height: body.height)
                y = g.body.maxY
                g.showAll = CGRect(x: g.body.minX, y: y, width: g.body.width, height: content.showAllHeight)
                y = g.showAll.maxY + LayoutTokens.sm
                g.rail = CGRect(x: x + 7, y: top, width: 1, height: y - top - LayoutTokens.xs)
            }
            g.height = y + eventSpacing
        case .bubble, .prose, .callout:
            var y = content.hasCaption ? messageSpacing : followOnSpacing
            if content.hasCaption {
                g.caption = CGRect(x: x, y: y, width: columnWidth, height: captionHeight)
                y = g.caption.maxY + captionGap
            }
            let padded = content.treatment != .prose
            let pad = padded ? surfacePadding : .zero
            let wrapWidth = bodyWidth(content.treatment, rowWidth: rowWidth)
            let contentWidth = wrapWidth
            let surfaceWidth = contentWidth + 2 * pad.width
            let surfaceX = x
            let inner = body.height + content.imagesHeight
                + (body.height > 0 && content.imagesHeight > 0 ? LayoutTokens.sm : 0)
            g.surface = CGRect(x: surfaceX, y: y, width: surfaceWidth, height: inner + 2 * pad.height)
            g.body = CGRect(x: surfaceX + pad.width, y: y + pad.height, width: contentWidth, height: body.height)
            g.images = CGRect(x: g.body.minX, y: g.surface.maxY - pad.height - content.imagesHeight,
                              width: wrapWidth, height: content.imagesHeight)
            g.height = g.surface.maxY
            if content.hasSourceLine {
                g.sourceLine = CGRect(x: x, y: g.surface.maxY + sourceLineGap, width: columnWidth, height: sourceLineHeight)
                g.height = g.sourceLine.maxY
            }
        }
        g.height = ceil(g.height)
        return g
    }
}

extension TranscriptRoleFilter {
    var title: String {
        switch self {
        case .user: return "You"
        case .assistant: return "Assistant"
        case .tools: return "Tools"
        case .errors: return "Errors"
        }
    }

    var symbol: String {
        switch self {
        case .user: return TranscriptReaderStyle.symbol(.user)
        case .assistant: return TranscriptReaderStyle.symbol(.assistant)
        case .tools: return TranscriptReaderStyle.symbol(.toolCall)
        case .errors: return TranscriptReaderStyle.symbol(.error)
        }
    }

    var tint: Color {
        self == .errors ? Color(nsColor: .systemRed) : Ink.secondary
    }
}
