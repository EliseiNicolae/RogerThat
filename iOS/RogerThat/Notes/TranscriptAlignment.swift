import Foundation

/// Matches the words of a note's text to the words its recordings heard, so playback can light the word being said.
/// The text is rarely exactly what was heard: filler words and spoken tags were taken out, and you may have edited it.
/// Words in both, in the same order, are matched; the others are not lit.
enum TranscriptAlignment {
    struct Span: Equatable {
        /// The word in the text, without the punctuation around it.
        var range: Range<String.Index>
        /// Seconds from the start of the note's first recording, the recordings played one after the other.
        var start: TimeInterval
        var end: TimeInterval
    }

    /// The matched words, in the order they were said.
    static func spans(in text: String, recordings: [Recording]) -> [Span] {
        var heard: [(key: String, start: TimeInterval, end: TimeInterval)] = []
        var offset: TimeInterval = 0
        for recording in recordings {
            for word in recording.words {
                let key = Self.key(word.text)
                if !key.isEmpty { heard.append((key, offset + word.start, offset + word.end)) }
            }
            offset += recording.duration
        }
        guard !heard.isEmpty else { return [] }

        let written = Self.words(in: text)
        // The words left out of a smallest difference are the ones both have, in order.
        var unheard = Set<Int>()
        var unwritten = Set<Int>()
        for change in written.map(\.key).difference(from: heard.map(\.key)) {
            switch change {
            case let .remove(position, _, _): unwritten.insert(position)
            case let .insert(position, _, _): unheard.insert(position)
            }
        }
        var spans: [Span] = []
        var said = 0
        var shown = 0
        while said < heard.count, shown < written.count {
            if unwritten.contains(said) {
                said += 1
            } else if unheard.contains(shown) {
                shown += 1
            } else {
                spans.append(Span(range: written[shown].range, start: heard[said].start, end: heard[said].end))
                said += 1
                shown += 1
            }
        }
        return spans
    }

    /// Lowercase letters and digits only, so "Groceries," and "groceries" are the same word.
    private static func key(_ word: some StringProtocol) -> String {
        String(word.lowercased().filter(Self.isWordCharacter))
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }

    /// The text's words between spaces, each without the punctuation before and after it.
    private static func words(in text: String) -> [(key: String, range: Range<String.Index>)] {
        var words: [(key: String, range: Range<String.Index>)] = []
        var start = text.startIndex
        while start < text.endIndex {
            guard !text[start].isWhitespace else {
                start = text.index(after: start)
                continue
            }
            var end = start
            while end < text.endIndex, !text[end].isWhitespace { end = text.index(after: end) }
            let word = text[start..<end]
            if let first = word.firstIndex(where: Self.isWordCharacter),
               let last = word.lastIndex(where: Self.isWordCharacter) {
                words.append((Self.key(word), first..<word.index(after: last)))
            }
            start = end
        }
        return words
    }
}
