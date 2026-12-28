import Foundation
import XCTest
@testable import Littera

/// Frontmatter en archivos con saltos de línea de Windows (`\r\n`): editar una
/// propiedad borraba otras claves y pegaba el cierre `---` al último valor.
final class LitteraFrontmatterLineBreakTests: XCTestCase {
    private let sample = "---\ntitle: Hola\ntags: [a, b]\nstatus: draft\ntoc: true\n---\n# Texto\n"

    private func crlf(_ text: String) -> String {
        text.replacingOccurrences(of: "\n", with: "\r\n")
    }

    private func set(_ key: String, _ value: String?, in source: String) throws -> String {
        let edit = try XCTUnwrap(LitteraDocumentProperties.edit(setting: key, to: value, in: source, selection: NSRange()))
        return (source as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
    }

    func testReadsPropertiesWithCRLF() throws {
        let source = crlf(sample)
        let frontmatter = try XCTUnwrap(LitteraFrontmatter.detect(in: source))
        XCTAssertEqual(frontmatter.yaml, "title: Hola\ntags: [a, b]\nstatus: draft\ntoc: true")
        XCTAssertEqual(
            (source as NSString).substring(with: frontmatter.yamlRange),
            "title: Hola\r\ntags: [a, b]\r\nstatus: draft\r\ntoc: true"
        )
        XCTAssertNil(LitteraDocumentProperties.editingLimitation(in: source))
        let properties = LitteraDocumentProperties(frontmatter: frontmatter)
        XCTAssertEqual(properties.title, "Hola")
        XCTAssertEqual(properties.status, "draft")
        XCTAssertEqual(properties.tags, ["a", "b"])
        XCTAssertTrue(properties.toc)
    }

    /// Cada edición da lo mismo que con `\n`, con los saltos del documento.
    func testEditsMatchLFResult() throws {
        let sources = [
            sample,
            "---\nfoo: 1\n---\n# T\n",
            "---\ntitle: Hola\n---\n",
            "---\n---\nTexto\n",
            "---\nstatus: draft\n# nota\ntitle: Hola\ntags:\n  - a\n  - b\n\n---\nTexto\n",
            "# Sin frontmatter\n",
        ]
        let edits: [(String, String?)] = [
            ("title", "Nuevo"), ("author", "Ana"), ("tags", "\n  - x\n  - y"), ("title", nil), ("toc", "false"),
        ]
        for source in sources {
            for (key, value) in edits {
                guard LitteraDocumentProperties.edit(setting: key, to: value, in: source, selection: NSRange()) != nil else {
                    XCTAssertNil(LitteraDocumentProperties.edit(setting: key, to: value, in: crlf(source), selection: NSRange()))
                    continue
                }
                let expected = crlf(try set(key, value, in: source))
                XCTAssertEqual(Data(try set(key, value, in: crlf(source)).utf8), Data(expected.utf8), "\(key) en \(source)")
            }
        }
    }

    func testEditOnlyTouchesTheChangedLine() throws {
        let source = crlf(sample)
        let edit = try XCTUnwrap(LitteraDocumentProperties.edit(setting: "title", to: "Nuevo", in: source, selection: NSRange()))
        XCTAssertEqual((source as NSString).substring(with: edit.range), "title: Hola\r\n")
        XCTAssertEqual(edit.replacement, "title: Nuevo\r\n")
    }

    /// Con saltos mezclados, las líneas que no se editan conservan el suyo.
    func testMixedLineBreaksAreKept() throws {
        let source = "---\r\ntitle: Hola\nstatus: draft\r\ntoc: true\n---\nTexto\r\n"
        XCTAssertEqual(
            try set("status", "done", in: source),
            "---\r\ntitle: Hola\nstatus: done\r\ntoc: true\n---\nTexto\r\n"
        )
    }

    func testUnclosedFrontmatterWithCRLFIsNotEditable() {
        XCTAssertEqual(LitteraDocumentProperties.editingLimitation(in: "---\r\ntitle: Hola\r\n"), .unclosedFrontmatter)
    }

    /// El resaltado de Fuente sigue en su sitio: cada token cae en su texto.
    func testHighlightingRangesWithCRLF() {
        func tokens(_ source: String) -> [String] {
            LitteraVisualRunBuilder.runs(for: LitteraMarkdownParser().parse(source)).compactMap { run in
                guard case .codeToken = run.kind else { return nil }
                return (source as NSString).substring(with: run.range)
            }
        }
        XCTAssertFalse(tokens(sample).isEmpty)
        XCTAssertEqual(tokens(crlf(sample)), tokens(sample))
    }
}
