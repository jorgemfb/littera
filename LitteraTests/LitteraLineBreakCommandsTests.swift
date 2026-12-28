import Foundation
import XCTest
@testable import Littera

/// Comandos de texto en archivos con saltos de Windows (`\r\n`). Notación:
/// `¦` es el cursor y `[[…]]` la selección.
final class LitteraLineBreakCommandsTests: XCTestCase {
    private func parse(_ marked: String) -> (String, NSRange) {
        let ns = marked as NSString
        let caret = ns.range(of: "¦")
        if caret.location != NSNotFound {
            return (ns.replacingCharacters(in: caret, with: ""), NSRange(location: caret.location, length: 0))
        }
        let open = ns.range(of: "[[").location
        let close = ns.range(of: "]]").location
        let text = marked.replacingOccurrences(of: "[[", with: "").replacingOccurrences(of: "]]", with: "")
        return (text, NSRange(location: open, length: close - open - 2))
    }

    private func render(_ text: String, _ edit: LitteraTextEdit?) -> String? {
        guard let edit else { return nil }
        let result = (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement) as NSString
        if edit.selection.length == 0 { return result.replacingCharacters(in: edit.selection, with: "¦") }
        return result.replacingCharacters(in: edit.selection, with: "[[" + result.substring(with: edit.selection) + "]]")
    }

    private func apply(_ command: LitteraEditingCommand, _ marked: String) -> String? {
        let (text, selection) = parse(marked)
        return render(text, LitteraTextCommands.edit(for: command, in: text, selection: selection))
    }

    private func format(_ action: LitteraFormattingAction, _ marked: String) -> String? {
        let (text, selection) = parse(marked)
        return render(text, LitteraMarkdownFormatter.edit(for: action, in: text, selection: selection))
    }

    private func enter(_ marked: String) -> String? {
        let (text, selection) = parse(marked)
        return render(text, LitteraTextCommands.continueList(in: text, selection: selection))
    }

    func testSortAndDuplicate() {
        XCTAssertEqual(apply(.sortLinesAscending, "[[c\r\nb\r\na]]"), "[[a\r\nb\r\nc]]")
        XCTAssertEqual(apply(.sortLinesDescending, "[[a\r\nb\r\n]]c"), "[[b\r\na]]\r\nc")
        XCTAssertEqual(apply(.duplicateLines, "uno¦\r\ndos"), "uno\r\nuno¦\r\ndos")
        XCTAssertEqual(apply(.duplicateLines, "uno\r\nd¦os"), "uno\r\ndos\r\nd¦os", "Última línea sin salto")
    }

    func testToggleTask() {
        XCTAssertEqual(apply(.toggleTask, "[[uno\r\n\r\ndos\r\n]]"), "[[- [ ] uno\r\n\r\n- [ ] dos]]\r\n")
        XCTAssertEqual(apply(.toggleTask, "- [ ] uno¦\r\ndos"), "- [x] uno¦\r\ndos")
        XCTAssertEqual(apply(.toggleTask, "- [ ]¦\r\ndos"), "- [x]¦\r\ndos", "Tarea vacía")
        XCTAssertEqual(apply(.toggleTask, "[[uno\r\n\r\n]]dos"), "[[- [ ] uno]]\r\n\r\ndos", "Igual que con \\n")
    }

    func testContinueList() {
        XCTAssertEqual(enter("- uno¦\r\ndos"), "- uno\r\n- ¦\r\ndos")
        XCTAssertEqual(enter("- uno\r\n- ¦\r\ndos"), "- uno\r\n¦\r\ndos", "El elemento vacío termina la lista")
        XCTAssertEqual(enter("1. uno\r\n2. dos¦"), "1. uno\r\n2. dos\r\n3. ¦")
    }

    func testLineFormats() {
        XCTAssertEqual(format(.bulletList, "[[uno\r\ndos]]\r\n"), "[[- uno\r\n- dos]]\r\n")
        XCTAssertEqual(format(.bulletList, "[[- uno\r\n- dos]]\r\n"), "[[uno\r\ndos]]\r\n")
        XCTAssertEqual(format(.quote, "[[uno\r\n\r\ndos]]"), "[[> uno\r\n>\r\n> dos]]")
        XCTAssertEqual(format(.heading1, "un¦o\r\ndos"), "# uno¦\r\ndos")
        XCTAssertEqual(format(.bold, "[[uno\r\n]]dos"), "**[[uno]]**\r\ndos", "Las marcas no abarcan el salto")
    }

    func testBlocks() {
        XCTAssertEqual(format(.codeBlock, "[[uno\r\ndos]]\r\ntres"), "```¦\r\nuno\r\ndos\r\n```\r\ntres")
        XCTAssertEqual(format(.codeBlock, "uno\r\n\r\n¦"), "uno\r\n\r\n```\r\n¦\r\n```")
        XCTAssertEqual(format(.separator, "uno\r\n¦\r\ndos"), "uno\r\n\r\n---¦\r\n\r\ndos")
        XCTAssertEqual(format(.separator, "uno\r\n\r\n¦\r\n\r\ndos"), "uno\r\n\r\n---¦\r\n\r\ndos", "Ya hay líneas en blanco")
        XCTAssertEqual(format(.table, "uno¦"), "uno\n\n| ¦ |  |\n| --- | --- |\n|  |  |", "Sin saltos: el normal")
    }

    /// Cada línea conserva su salto, también en archivos con saltos mezclados.
    func testMixedLineBreaksStayInPlace() {
        XCTAssertEqual(format(.bulletList, "[[a\r\nb\nc]]"), "[[- a\r\n- b\n- c]]")
        XCTAssertEqual(apply(.sortLinesAscending, "[[b\r\na\n]]"), "[[a\r\nb]]\n")
    }

    func testPasteURLOverSeveralLinesIsNotALink() {
        XCTAssertNil(LitteraTextCommands.linkFromPaste("https://a.es", in: "a\r\nb", selection: NSRange(location: 0, length: 4)))
    }

    func testStatisticsMatchUnixLineBreaks() {
        let unix = "uno dos\ntres\n\ncuatro\n"
        XCTAssertEqual(
            LitteraDocumentStatistics(source: unix.replacingOccurrences(of: "\n", with: "\r\n"), frontmatter: nil),
            LitteraDocumentStatistics(source: unix, frontmatter: nil)
        )
    }
}
