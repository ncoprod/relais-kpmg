import AppKit
import PDFKit

/// Text of a dropped memo, read on this Mac. Only the text is sent to the server, never the file.
enum TextExtract {
    struct Unsupported: LocalizedError {
        var errorDescription: String? { "Format non pris en charge (PDF, Word, Markdown, texte)." }
    }

    struct Empty: LocalizedError {
        var errorDescription: String? { "Ce fichier ne contient pas de texte lisible (PDF scanné ?)." }
    }

    static let maxCharacters = 120_000

    static func text(of url: URL) throws -> String {
        let text: String
        switch url.pathExtension.lowercased() {
        case "pdf":
            guard let doc = PDFDocument(url: url) else { throw Unsupported() }
            text = doc.string ?? ""
        case "docx", "doc", "rtf", "odt":
            // the type is set from the extension, never sniffed: a renamed HTML file is not loaded as HTML
            let type: NSAttributedString.DocumentType = switch url.pathExtension.lowercased() {
            case "docx": .officeOpenXML
            case "doc": .docFormat
            case "rtf": .rtf
            default: .openDocument
            }
            text = try NSAttributedString(url: url, options: [.documentType: type], documentAttributes: nil).string
        case "md", "markdown", "txt", "text":
            text = try String(contentsOf: url, encoding: .utf8)
        default:
            throw Unsupported()
        }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 200 else { throw Empty() }
        return String(clean.prefix(maxCharacters))
    }
}
