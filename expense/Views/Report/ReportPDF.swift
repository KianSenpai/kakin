//
//  ReportPDF.swift
//  expense
//

import SwiftUI
import UIKit

/// Renders a report as a paginated, vector PDF. Cards and charts are never split across pages.
enum ReportPDF {
    /// US Letter where the locale uses US measurements, A4 elsewhere.
    static var pageSize: CGSize {
        Locale.current.measurementSystem == .us
            ? CGSize(width: 612, height: 792)
            : CGSize(width: 595.28, height: 841.89)
    }

    static let margin: CGFloat = 36
    static let spacing: CGFloat = 14

    static func fileName(for result: SpendingReportResult) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        let account = slug(result.header.accountName)
        let period = slug(result.header.periodLabel)
        return "spending-report_\(account)_\(period)_\(formatter.string(from: result.generatedAt)).pdf"
    }

    /// Lowercase ASCII letters and digits joined by hyphens.
    static func slug(_ text: String) -> String {
        let folded = text.applyingTransform(.toLatin, reverse: false)?.applyingTransform(.stripDiacritics, reverse: false) ?? text
        let parts = folded.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        return parts.isEmpty ? "report" : parts.joined(separator: "-")
    }

    /// Writes the PDF to a temporary file and returns its URL. The caller deletes it after sharing.
    static func render(_ result: SpendingReportResult, layoutDirection: LayoutDirection) throws -> URL {
        let page = pageSize
        let width = page.width - margin * 2
        let headerHeight: CGFloat = 30
        let footerHeight: CGFloat = 24
        let available = page.height - margin * 2 - headerHeight - footerHeight

        func renderer(_ view: some View, width: CGFloat) -> ImageRenderer<AnyView> {
            let content = AnyView(
                view
                    .frame(width: width)
                    .environment(\.colorScheme, .light)
                    .environment(\.layoutDirection, layoutDirection)
                    .environment(\.reportPrinting, true)
                    .dynamicTypeSize(.large)
                    .fontDesign(.rounded)
                    .tint(Theme.brand)
            )
            let renderer = ImageRenderer(content: content)
            renderer.proposedSize = ProposedViewSize(width: width, height: nil)
            return renderer
        }

        // Measure each block, then fill pages in order.
        let blocks = ReportBlock.blocks(for: result).map { renderer(ReportBlockView(block: $0, result: result), width: width) }
        let sizes = blocks.map { block in
            var size = CGSize.zero
            block.render { measured, _ in size = measured }
            return size
        }

        var pages: [[Int]] = [[]]
        var used: CGFloat = 0
        for (index, size) in sizes.enumerated() {
            let height = min(size.height, available)
            if !pages[pages.count - 1].isEmpty, used + height > available {
                pages.append([])
                used = 0
            }
            pages[pages.count - 1].append(index)
            used += height + spacing
        }

        let directory = FileManager.default.temporaryDirectory.appending(path: "Reports", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: fileName(for: result))
        try? FileManager.default.removeItem(at: url)

        var mediaBox = CGRect(origin: .zero, size: page)
        let info: [CFString: Any] = [
            kCGPDFContextTitle: "Spending report – \(result.header.accountName), \(result.header.periodLabel)",
            kCGPDFContextCreator: "Expense",
        ]
        guard let pdf = CGContext(url as CFURL, mediaBox: &mediaBox, info as CFDictionary) else {
            throw CocoaError(.fileWriteUnknown)
        }

        let background = UIColor(Theme.background).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).cgColor

        /// Draws `renderer` with its top edge `top` points below the top margin, scaled down if it's taller than a page.
        func draw(_ renderer: ImageRenderer<AnyView>, top: CGFloat, maxHeight: CGFloat) {
            renderer.render { size, render in
                let scale = size.height > maxHeight ? maxHeight / size.height : 1
                pdf.saveGState()
                pdf.translateBy(x: margin + (width - size.width * scale) / 2, y: page.height - top - size.height * scale)
                pdf.scaleBy(x: scale, y: scale)
                render(pdf)
                pdf.restoreGState()
            }
        }

        let pageHeader = renderer(PDFPageHeader(header: result.header), width: width)
        for (number, indices) in pages.enumerated() {
            pdf.beginPDFPage(nil)
            pdf.setFillColor(background)
            pdf.fill(mediaBox)

            draw(pageHeader, top: margin, maxHeight: headerHeight)
            var top = margin + headerHeight
            for index in indices {
                draw(blocks[index], top: top, maxHeight: available)
                top += min(sizes[index].height, available) + spacing
            }
            let footer = renderer(PDFPageFooter(page: number + 1, of: pages.count), width: width)
            draw(footer, top: page.height - margin - footerHeight + 8, maxHeight: footerHeight)
            pdf.endPDFPage()
        }
        pdf.closePDF()
        return url
    }
}

private struct PDFPageHeader: View {
    let header: ReportHeader

    var body: some View {
        HStack {
            Text("\(header.accountName) · \(header.periodLabel)")
                .lineLimit(1)
            Spacer()
            Text("Spending report")
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(Theme.muted)
        .padding(.bottom, 8)
        .overlay(alignment: .bottom) { HairlineDivider() }
    }
}

private struct PDFPageFooter: View {
    let page: Int
    let of: Int

    var body: some View {
        Text("Page \(page) of \(of)")
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity)
    }
}

/// The system share sheet for a file. Calls `onFinish` once sharing completes or is cancelled.
struct ShareFileSheet: UIViewControllerRepresentable {
    let url: URL
    let onFinish: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in onFinish() }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
