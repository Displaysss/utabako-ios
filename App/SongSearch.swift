import Foundation

enum SongSearch {
    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    static func loose(_ text: String) -> String {
        [("ou", "o"), ("oo", "o"), ("uu", "u"), ("aa", "a"), ("ii", "i"), ("ee", "e")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    static func kana(_ text: String) -> String? {
        guard text.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isWhitespace) }),
              let found = text.lowercased().applyingTransform(.latinToHiragana, reverse: false),
              !found.contains(where: { $0.isASCII && $0.isLetter }) else { return nil }
        return found
    }

    static func near(_ word: String, in text: String) -> Bool {
        let wanted = Array(word.utf8)
        guard wanted.count >= 5, word.allSatisfy({ $0.isASCII && $0.isLetter }) else { return false }
        let allowed = wanted.count >= 9 ? 2 : 1
        var before = Array(0...wanted.count)
        var last = before
        var previous: UInt8 = 0
        for byte in text.utf8 {
            var row = [Int](repeating: 0, count: wanted.count + 1)
            for i in 1...wanted.count {
                row[i] = min(last[i - 1] + (wanted[i - 1] == byte ? 0 : 1), last[i] + 1, row[i - 1] + 1)
                if i > 1, wanted[i - 1] == previous, wanted[i - 2] == byte {
                    row[i] = min(row[i], before[i - 2] + 1)
                }
            }
            if row[wanted.count] <= allowed {
                return true
            }
            (before, last, previous) = (last, row, byte)
        }
        return false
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
        .flatMap { [$0, loose($0)] }
        .joined(separator: "\n")
    }
}

extension Track {
    func matches(_ query: String) -> Bool {
        SongSearch.fold(query).split(whereSeparator: \.isWhitespace).allSatisfy {
            let word = String($0)
            return search.contains(word) || search.contains(SongSearch.loose(word)) || SongSearch.near(word, in: search)
        }
    }
}
