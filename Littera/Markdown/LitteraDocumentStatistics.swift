import Foundation

/// Estadísticas del texto del documento (sin el frontmatter YAML).
nonisolated struct LitteraDocumentStatistics: Equatable, Sendable {
    let words: Int
    let characters: Int
    let charactersWithoutSpaces: Int
    let paragraphs: Int
    let lines: Int

    /// Minutos de lectura a 200 palabras por minuto (mínimo 1).
    var readingMinutes: Int { max(1, (words + 199) / 200) }

    init(source: String, frontmatter: LitteraFrontmatter?) {
        let prose = frontmatter.map { (source as NSString).substring(from: NSMaxRange($0.range)) } ?? source
        // Recorrido único sin crear substrings (reduce presión de memoria).
        var wordCount = 0
        var noSpaceCount = 0
        var lineCount = 0
        var paragraphCount = 0
        var inWord = false
        var inParagraph = false
        var lineHasContent = false
        var previousIsCR = false
        for c in prose.unicodeScalars {
            // `\r\n` es un solo salto: su `\n` no es una línea en blanco.
            let completesCRLF = previousIsCR && c == "\n"
            previousIsCR = c == "\r"
            if completesCRLF { continue }
            let isNL = c == "\n" || c == "\r"
            if isNL {
                inWord = false
                if lineHasContent {
                    lineCount += 1
                } else {
                    inParagraph = false
                }
                lineHasContent = false
            } else if c == " " || c == "\t" {
                inWord = false
            } else {
                noSpaceCount += 1
                if !lineHasContent {
                    lineHasContent = true
                    if !inParagraph {
                        paragraphCount += 1
                        inParagraph = true
                    }
                }
                if Self.separatesWords(c) {
                    inWord = false
                } else if !inWord {
                    inWord = true
                    wordCount += 1
                }
            }
        }
        if lineHasContent { lineCount += 1 }
        words = wordCount
        characters = prose.count
        charactersWithoutSpaces = noSpaceCount
        lines = lineCount
        paragraphs = paragraphCount
    }

    /// Espacios menos corrientes, como el duro o el de ancho cero (U+200B).
    private static func separatesWords(_ c: Unicode.Scalar) -> Bool {
        c.value < 0x80 ? c.value == 0x0B || c.value == 0x0C : c.properties.isWhitespace || c.value == 0x200B
    }

    init(_ document: LitteraMarkdownDerivedDocument) {
        self.init(source: document.source, frontmatter: document.frontmatter)
    }
}
