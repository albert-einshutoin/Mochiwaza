// In-memory synthetic PDFs only. Nothing is acquired from the screen or filesystem.
import CoreText
import Foundation
import PDFKit
import Vision
import Mochiwaza
#if canImport(FoundationModels)
import FoundationModels
#endif

@main enum ConversionReplay {
    static func document(_ text: String) -> PDFDocument {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 600, height: 75)
        let pdf = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &box, nil)!
        pdf.beginPDFPage(nil)
        pdf.textPosition = CGPoint(x: 20, y: 24)
        let string = NSAttributedString(string: text, attributes: [
            .font: CTFontCreateWithName("HiraginoSans-W3" as CFString, 28, nil)
        ])
        CTLineDraw(CTLineCreateWithAttributedString(string), pdf)
        pdf.endPDFPage()
        pdf.closePDF()
        return PDFDocument(data: data as Data)!
    }

    static func vision(_ page: PDFPage) throws -> String {
        let image = CGContext(data: nil, width: 1200, height: 150, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        image.setFillColor(gray: 1, alpha: 1)
        image.fill(CGRect(x: 0, y: 0, width: 1200, height: 150))
        image.scaleBy(x: 2, y: 2)
        page.draw(with: .mediaBox, to: image)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["ja-JP", "en-US"]
        request.usesLanguageCorrection = false
        for (stage, devices) in try request.supportedComputeStageDevices {
            guard let cpu = devices.first(where: { if case .cpu = $0 { return true }; return false })
            else { throw CocoaError(.featureUnsupported) }
            request.setComputeDevice(cpu, for: stage)
        }
        try VNImageRequestHandler(cgImage: image.makeImage()!).perform([request])
        return (request.results ?? []).sorted { $0.boundingBox.minX < $1.boundingBox.minX }
            .compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    }

    static func main() throws {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) { print("model", SystemLanguageModel.default.availability) }
        #endif
        let lines = ["Title: Plan", "Date: 2026-12-24", "Amount: 1,250 USD", "Quantity: 1.5 kg",
                     "件名：計画", "日付：2026-12-24", "金額：1250 円", "数量：3 個"]
        let documents = lines.map(document)
        defer { withExtendedLifetime(documents) {} }
        for mode in ["pdfkit", "vision"] {
            var matched = 0
            for (i, doc) in documents.enumerated() {
                let pdf = doc.page(at: 0)!
                let start = DispatchTime.now().uptimeNanoseconds
                let raw: String
                do { raw = try mode == "pdfkit" ? (pdf.string ?? "") : vision(pdf) }
                catch { print(mode, "not measured from", i, error); return }
                let ns = DispatchTime.now().uptimeNanoseconds - start
                func selected(_ text: String) throws -> SkillCatalog.Selection {
                    try .init(workId: "w", scopeRef: "s", sourceRef: "sample-\(i)", revision: "r1",
                              converter: mode + "/1", pages: [.init(1, text)])
                }
                let original = try selected(lines[i])
                let equal = raw.utf8.elementsEqual(lines[i].utf8)
                do {
                    let skill: SkillCatalog.Skill = i % 4 < 2 ? .meeting : .measures
                    let report = try SkillCatalog().run(skill.builtin, on: original, converted: selected(raw))
                    precondition(equal && report.artifact.findings.contains { $0.state == .observed })
                    matched += 1
                } catch {
                    guard !equal else { throw error }
                }
                print(mode, i, equal, ns)
            }
            print(mode, "exact", matched, "of", lines.count)
        }
    }
}
