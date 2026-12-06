import CoreImage.CIFilterBuiltins
import UIKit

/// Renders the visit summary as a one-or-more page US Letter PDF.
enum ReportPDF {
    static let page = CGRect(x: 0, y: 0, width: 612, height: 792)
    static let margin: CGFloat = 54

    static func render(_ summary: VisitSummary, charts: ReportCharts? = nil) -> Data {
        let text = NSMutableAttributedString()
        let title: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 20, weight: .heavy), .foregroundColor: UIColor.black]
        let body: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.black]
        let lines = summary.text.components(separatedBy: "\n")
        text.append(NSAttributedString(string: (lines.first ?? "") + "\n\n", attributes: title))
        text.append(NSAttributedString(string: lines.dropFirst().joined(separator: "\n"), attributes: body))

        let renderer = UIGraphicsPDFRenderer(bounds: page, format: {
            let f = UIGraphicsPDFRendererFormat()
            f.documentInfo = [kCGPDFContextTitle as String: String(localized: "Dawnwell visit summary"), kCGPDFContextCreator as String: "Dawnwell"]
            return f
        }())
        let frame = page.insetBy(dx: margin, dy: margin)
        let setter = CTFramesetterCreateWithAttributedString(text)
        let footer = String(localized: "Made with Dawnwell") + " · " + (Support.appStore.host ?? "") + Support.appStore.path
        let qr = qrImage()
        let footerStyle: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 9), .foregroundColor: UIColor.darkGray]
        return renderer.pdfData { ctx in
            var start = 0
            repeat {
                ctx.beginPage()
                let cg = ctx.cgContext
                cg.saveGState()
                cg.textMatrix = .identity
                cg.translateBy(x: 0, y: page.height)
                cg.scaleBy(x: 1, y: -1)
                let path = CGPath(rect: CGRect(x: frame.minX, y: page.height - frame.maxY, width: frame.width, height: frame.height), transform: nil)
                let ctFrame = CTFramesetterCreateFrame(setter, CFRange(location: start, length: 0), path, nil)
                CTFrameDraw(ctFrame, cg)
                cg.restoreGState()
                (footer as NSString).draw(at: CGPoint(x: margin, y: page.height - margin / 2 - 6), withAttributes: footerStyle)
                drawQR(qr)
                let shown = CTFrameGetVisibleStringRange(ctFrame).length
                if shown == 0 { break }
                start += shown
            } while start < text.length
            if let charts, charts.hasAnything {
                ctx.beginPage()
                drawCharts(charts, in: ctx.cgContext)
                (footer as NSString).draw(at: CGPoint(x: margin, y: page.height - margin / 2 - 6), withAttributes: footerStyle)
                drawQR(qr)
            }
        }
    }

    // MARK: QR code

    static let qrSize: CGFloat = 40

    /// The App Store page as a QR code, black on white with a quiet border, sharp at any print size.
    /// Only the public link: nothing the user logged is in it.
    static func qrImage(for url: URL = Support.appStore) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scale: CGFloat = 12
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// Bottom right of a page, in the margin below the text.
    private static func drawQR(_ image: UIImage?) {
        guard let image else { return }
        let pad: CGFloat = 4
        let box = CGRect(x: page.width - margin - qrSize - pad * 2, y: page.height - qrSize - pad * 2 - 6, width: qrSize + pad * 2, height: qrSize + pad * 2)
        UIColor.white.setFill()
        UIRectFill(box)
        let ctx = UIGraphicsGetCurrentContext()
        ctx?.interpolationQuality = .none
        image.draw(in: box.insetBy(dx: pad, dy: pad))
    }

    // MARK: Charts page

    private static func ui(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
    private static var ink: UIColor { ui(PaletteHex.ink.light) }
    private static var muted: UIColor { ui(PaletteHex.muted.light) }
    private static var accent: UIColor { ui(PaletteHex.accent.light) }
    private static var warm: UIColor { ui(PaletteHex.warmMark.light) }
    /// Not-logged days and grid lines: the muted ink, faint, so they show on white paper.
    private static var grid: UIColor { muted.withAlphaComponent(0.25) }

    private static func label(_ text: String, at p: CGPoint, size: CGFloat = 9, weight: UIFont.Weight = .regular, color: UIColor? = nil) {
        (text as NSString).draw(at: p, withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color ?? muted])
    }

    private static func short(_ day: String) -> String {
        DayKey.date(day).map { $0.formatted(.dateTime.month(.abbreviated).day()) } ?? day
    }

    private static func drawCharts(_ c: ReportCharts, in cg: CGContext) {
        let width = page.width - margin * 2
        var y = margin
        label(String(localized: "Charts"), at: CGPoint(x: margin, y: y), size: 20, weight: .heavy, color: ink)
        y += 40

        // Weight
        label(String(localized: "Weight, \(c.unit.rawValue)"), at: CGPoint(x: margin, y: y), size: 12, weight: .bold, color: ink)
        y += 20
        let box = CGRect(x: margin + 34, y: y, width: width - 34, height: 170)
        if c.weights.count >= 2, let lo = c.weights.map(\.value).min(), let hi = c.weights.map(\.value).max() {
            let pad = max(0.5, (hi - lo) * 0.15)
            let low = lo - pad, high = hi + pad
            let index = Dictionary(c.days.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
            let n = CGFloat(max(1, c.days.count - 1))
            func point(_ w: ReportCharts.Weight) -> CGPoint {
                CGPoint(x: box.minX + CGFloat(index[w.day] ?? 0) / n * box.width,
                        y: box.maxY - CGFloat((w.value - low) / (high - low)) * box.height)
            }
            for i in 0...3 {
                let gy = box.minY + box.height * CGFloat(i) / 3
                cg.setStrokeColor(grid.cgColor)
                cg.setLineWidth(0.75)
                cg.move(to: CGPoint(x: box.minX, y: gy)); cg.addLine(to: CGPoint(x: box.maxX, y: gy))
                cg.strokePath()
                label(VisitSummary.num(high - (high - low) * Double(i) / 3), at: CGPoint(x: margin, y: gy - 6))
            }
            cg.setStrokeColor(accent.cgColor)
            cg.setLineWidth(2)
            cg.setLineJoin(.round)
            cg.addLines(between: c.weights.map(point))
            cg.strokePath()
            cg.setFillColor(accent.cgColor)
            for w in c.weights { let p = point(w); cg.fillEllipse(in: CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)) }
        } else {
            label(String(localized: "Not enough weights logged in this period."), at: CGPoint(x: margin, y: y + 10), size: 11)
        }
        label(short(c.days.first ?? ""), at: CGPoint(x: box.minX, y: box.maxY + 4))
        let endText = short(c.days.last ?? "") as NSString
        label(endText as String, at: CGPoint(x: box.maxX - endText.size(withAttributes: [.font: UIFont.systemFont(ofSize: 9)]).width, y: box.maxY + 4))
        y = box.maxY + 36

        // Tablet days
        label(String(localized: "Tablet"), at: CGPoint(x: margin, y: y), size: 12, weight: .bold, color: ink)
        y += 20
        let cols = min(31, max(1, c.days.count))
        let cell = min(14, (width - CGFloat(cols - 1) * 3) / CGFloat(cols))
        for (i, t) in c.tablets.enumerated() {
            let rect = CGRect(x: margin + CGFloat(i % cols) * (cell + 3), y: y + CGFloat(i / cols) * (cell + 3), width: cell, height: cell)
            cg.setFillColor((t == .taken ? accent : t == .skipped ? warm : grid).cgColor)
            cg.addPath(CGPath(roundedRect: rect, cornerWidth: 3, cornerHeight: 3, transform: nil))
            cg.fillPath()
        }
        y += CGFloat((c.tablets.count + cols - 1) / cols) * (cell + 3) + 6
        var lx = margin
        for (color, text) in [(accent, String(localized: "Taken")), (warm, String(localized: "Skipped")), (grid, String(localized: "Not logged"))] {
            cg.setFillColor(color.cgColor)
            cg.fill(CGRect(x: lx, y: y + 2, width: 8, height: 8))
            label(text, at: CGPoint(x: lx + 12, y: y))
            lx += 16 + (text as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 9)]).width + 14
        }
        y += 34

        // Protein
        label(String(localized: "Protein, g a day"), at: CGPoint(x: margin, y: y), size: 12, weight: .bold, color: ink)
        y += 20
        let pbox = CGRect(x: margin + 34, y: y, width: width - 34, height: 120)
        let top = CGFloat(max(c.protein.max() ?? 0, c.proteinTarget, 1)) * 1.1
        let bw = pbox.width / CGFloat(max(1, c.protein.count))
        cg.setFillColor(accent.withAlphaComponent(0.75).cgColor)
        for (i, g) in c.protein.enumerated() where g > 0 {
            let h = CGFloat(g) / top * pbox.height
            cg.fill(CGRect(x: pbox.minX + CGFloat(i) * bw + bw * 0.15, y: pbox.maxY - h, width: bw * 0.7, height: h))
        }
        cg.setStrokeColor(grid.cgColor); cg.setLineWidth(1)
        cg.move(to: CGPoint(x: pbox.minX, y: pbox.maxY)); cg.addLine(to: CGPoint(x: pbox.maxX, y: pbox.maxY)); cg.strokePath()
        label("0", at: CGPoint(x: margin, y: pbox.maxY - 6))
        if c.proteinTarget > 0 {
            let ty = pbox.maxY - CGFloat(c.proteinTarget) / top * pbox.height
            cg.setStrokeColor(warm.cgColor); cg.setLineWidth(1.5); cg.setLineDash(phase: 0, lengths: [4, 3])
            cg.move(to: CGPoint(x: pbox.minX, y: ty)); cg.addLine(to: CGPoint(x: pbox.maxX, y: ty)); cg.strokePath()
            cg.setLineDash(phase: 0, lengths: [])
            label("\(c.proteinTarget)", at: CGPoint(x: margin, y: ty - 6), color: warm)
            let target = c.proteinTarget
            label(String(localized: "Dashed line: your target, \(target) g"), at: CGPoint(x: pbox.minX, y: pbox.maxY + 4))
        }
    }

    /// Write to a temporary file for the share sheet.
    static func file(_ summary: VisitSummary, charts: ReportCharts? = nil, now: Date = Date()) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Reports", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("Dawnwell-visit-summary-\(DayKey.of(now)).pdf")
        try render(summary, charts: charts).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}
