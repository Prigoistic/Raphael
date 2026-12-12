import Foundation

struct SessionDialogueRecord: Codable, Equatable, Sendable {
    struct Turn: Codable, Equatable, Sendable {
        let id: String
        let role: String
        let text: String
        let at: Date?
    }

    static let withheld = "[withheld: matched Raphael's export policy]"
    static let maxTurnCharacters = 4_000

    let turns: [Turn]
    let omittedTurns: Int
    let tools: [String: Int]
    let files: [String]
}

extension JSONEncoder {
    static var sessionDialogue: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .sortedKeys
        return encoder
    }
}

extension JSONDecoder {
    static var sessionDialogue: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
