import Foundation

/// Frontmatter YAML al principio del documento:
///
///     ---
///     title: Mi texto
///     tags: [a, b]
///     ---
///
/// Littera no lo interpreta como Markdown (sin esto, el `---` final convierte
/// la última línea en un encabezado). El texto se conserva tal cual.
nonisolated struct LitteraFrontmatter: Equatable, Sendable {
    /// Rango UTF-16 completo, delimitadores y salto de línea final incluidos.
    let range: NSRange
    /// Contenido YAML entre los delimitadores, siempre con saltos `\n` aunque
    /// el archivo use CRLF: sus posiciones no sirven en el documento.
    let yaml: String
    /// Rango UTF-16 del contenido YAML en el documento, con sus saltos de
    /// línea originales (sin delimitadores ni el salto final).
    var yamlRange: NSRange = NSRange(location: 0, length: 0)

    /// Pares `clave: valor` de primer nivel, en orden. Las listas y los
    /// valores anidados se muestran como texto, sin interpretar.
    var entries: [(key: String, value: String)] {
        yaml.split(separator: "\n", omittingEmptySubsequences: false).compactMap { line in
            guard let first = line.first, !first.isWhitespace, first != "#", first != "-",
                  let colon = line.firstIndex(of: ":") else { return nil }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            return key.isEmpty ? nil : (key, value)
        }
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.range == rhs.range && lhs.yaml == rhs.yaml
    }

    /// Detecta el frontmatter: `---` en la primera línea y un cierre `---` o
    /// `...` en una línea propia.
    static func detect(in source: String) -> LitteraFrontmatter? {
        let text = source as NSString
        guard text.length >= 3 else { return nil }
        let firstLine = text.lineRange(for: NSRange(location: 0, length: 0))
        guard trimmedLine(text, firstLine) == "---", NSMaxRange(firstLine) < text.length else { return nil }

        var location = NSMaxRange(firstLine)
        while location < text.length {
            let line = text.lineRange(for: NSRange(location: location, length: 0))
            let content = trimmedLine(text, line)
            if content == "---" || content == "..." {
                var yamlRange = NSRange(location: NSMaxRange(firstLine), length: line.location - NSMaxRange(firstLine))
                if let last = text.substring(with: yamlRange).last, LitteraLineBreak.isBreak(last) {
                    yamlRange.length -= String(last).utf16.count
                }
                return LitteraFrontmatter(
                    range: NSRange(location: 0, length: NSMaxRange(line)),
                    yaml: LitteraLineBreak.normalized(text.substring(with: yamlRange)),
                    yamlRange: yamlRange
                )
            }
            guard NSMaxRange(line) > location else { break }
            location = NSMaxRange(line)
        }
        return nil
    }

    /// El documento con el frontmatter sustituido por líneas vacías: las
    /// posiciones (línea y columna) del resto no cambian.
    func masking(_ source: String) -> String {
        let text = source as NSString
        let newlines = text.substring(with: range).reduce(0) { $1 == "\n" || $1 == "\r\n" ? $0 + 1 : $0 }
        return String(repeating: "\n", count: newlines) + text.substring(from: NSMaxRange(range))
    }

    private static func trimmedLine(_ text: NSString, _ line: NSRange) -> String {
        text.substring(with: line).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Saltos de línea de un documento: `\n`, `\r\n` (Windows) o `\r`. Para Swift
/// `\r\n` es un solo `Character`, distinto de `\n`.
nonisolated enum LitteraLineBreak {
    static func isBreak(_ character: Character) -> Bool {
        character == "\n" || character == "\r\n" || character == "\r"
    }

    static func normalized(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    /// El que usa el documento: el primero que aparece, o `\n` si no hay.
    static func used(in text: String) -> String {
        text.first(where: isBreak).map { String($0) } ?? "\n"
    }
}

/// Texto separado en líneas que recuerda el salto de cada una, para editarlas
/// sin cambiar los saltos del documento.
nonisolated struct LitteraTextLines {
    var contents: [String] = []
    /// Salto con el que acaba cada línea; vacío en la última si no lo tiene.
    private(set) var breaks: [String] = []

    /// El salto final no abre otra línea vacía.
    init(_ text: String) {
        var start = text.startIndex
        while let end = text[start...].firstIndex(where: LitteraLineBreak.isBreak) {
            contents.append(String(text[start..<end]))
            breaks.append(String(text[end]))
            start = text.index(after: end)
        }
        if start < text.endIndex || contents.isEmpty {
            contents.append(String(text[start...]))
            breaks.append("")
        }
    }

    /// Las líneas con los saltos en su sitio.
    var text: String { zip(contents, breaks).map { $0 + $1 }.joined() }

    /// Longitud UTF-16 del salto final (0 si no lo hay).
    var finalBreakLength: Int { breaks.last?.utf16.count ?? 0 }
}
