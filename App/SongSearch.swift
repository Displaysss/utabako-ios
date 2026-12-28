import Foundation

enum SongSearch {
    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    static func romaji(_ text: String) -> String {
        let source = text as CFString
        let tokenizer = CFStringTokenizerCreate(nil, source, CFRangeMake(0, CFStringGetLength(source)),
                                                kCFStringTokenizerUnitWord, Locale(identifier: "ja") as CFLocale)
        var words: [String] = []
        while !CFStringTokenizerAdvanceToNextToken(tokenizer).isEmpty {
            if let word = CFStringTokenizerCopyCurrentTokenAttribute(tokenizer, kCFStringTokenizerAttributeLatinTranscription) as? String {
                words.append(word)
            }
        }
        return words.joined(separator: " ")
    }

    static func index(_ fields: [String]) -> String {
        fields.flatMap { field in
            let latin = romaji(field)
            return [field, latin, latin.replacingOccurrences(of: " ", with: "")]
        }
        .map(fold)
        .joined(separator: "\n")
    }
}

extension Track {
    func matches(_ query: String) -> Bool {
        SongSearch.fold(query).split(whereSeparator: \.isWhitespace).allSatisfy { search.contains($0) }
    }
}
