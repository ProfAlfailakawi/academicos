import SwiftUI

// MARK: - The widgets' own drawing: a quiet research plan
//
// Drafting paper with a marking margin, a path with its stations, and the reviewer's vermilion seal around the days left.
// Colours are the page's tokens (DESIGN.md). Drawn here; no logo, no image file.

struct AcademicInk {
    var light: Bool
    /// The system has taken the colours away (tinted, clear, StandBy at night): one ink, shapes carry the meaning.
    var plain: Bool

    private static func rgb(_ v: UInt32) -> Color {
        Color(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
    var paper: Color { light ? Self.rgb(0xedf0f6) : Self.rgb(0x0f1220) }
    var panel: Color { light ? Self.rgb(0xfcfdff) : Self.rgb(0x161a2e) }
    var ink: Color { plain ? .primary : light ? Self.rgb(0x131a33) : Self.rgb(0xeceefa) }
    var muted: Color { plain ? .secondary : light ? Self.rgb(0x565d78) : Self.rgb(0xa0a5c2) }
    var line: Color { plain ? Color.primary.opacity(0.3) : light ? Self.rgb(0xc0c9dd) : Self.rgb(0x3b4474) }
    var brand: Color { plain ? .primary : light ? Self.rgb(0x23346b) : Self.rgb(0xa6b6f7) }
    var seal: Color { plain ? .primary : light ? Self.rgb(0xc8452d) : Self.rgb(0xf08462) }
    /// Vermilion for small text (4.5:1 on the paper).
    var sealText: Color { plain ? .primary : light ? Self.rgb(0x9c3421) : Self.rgb(0xf08462) }
}

/// The background: a dot grid and the margin line at the reading edge.
struct AcademicPaper: View {
    let ink: AcademicInk
    let rightToLeft: Bool
    var body: some View {
        Canvas { context, size in
            var y: CGFloat = 8
            while y < size.height {
                var x: CGFloat = 8
                while x < size.width {
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.2, height: 1.2)), with: .color(ink.line.opacity(0.55)))
                    x += 14
                }
                y += 14
            }
            let edge: CGFloat = rightToLeft ? size.width - 7 : 7
            var margin = Path(); margin.move(to: CGPoint(x: edge, y: 0)); margin.addLine(to: CGPoint(x: edge, y: size.height))
            context.stroke(margin, with: .color(ink.seal.opacity(0.45)), lineWidth: 1)
        }
        .background(ink.paper)
        .accessibilityHidden(true)
    }
}

/// The days left, stamped. The seven outer ticks close in as the week does.
struct AcademicSeal: View {
    let days: Int
    let unit: String
    let ink: AcademicInk
    var body: some View {
        GeometryReader { g in
            let side = min(g.size.width, g.size.height)
            ZStack {
                ForEach(0..<7, id: \.self) { i in
                    Circle()
                        .trim(from: Double(i) / 7 + 0.018, to: Double(i + 1) / 7 - 0.018)
                        .stroke(i < 7 - min(days, 7) ? ink.seal : ink.line, style: StrokeStyle(lineWidth: max(2.5, side * 0.05), lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Circle().strokeBorder(ink.seal, style: StrokeStyle(lineWidth: 1.2)).padding(side * 0.09)
                Circle().strokeBorder(ink.seal.opacity(0.55), style: StrokeStyle(lineWidth: 0.8, dash: [2, 3])).padding(side * 0.14)
                VStack(spacing: -side * 0.03) {
                    Text(verbatim: days == 0 ? "!" : String(days))
                        .font(.system(size: side * 0.36, weight: .bold, design: .serif)).monospacedDigit()
                    Text(unit).font(.system(size: side * 0.13, weight: .semibold))
                }
                .foregroundStyle(ink.ink)
                .minimumScaleFactor(0.6).lineLimit(1)
                .rotationEffect(.degrees(-5))
            }
            .frame(width: side, height: side)
            .frame(width: g.size.width, height: g.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: days == 0 ? unit : "\(days) \(unit)"))
    }
}

/// The path and its stations. Passed: filled. Next: the seal. Ahead: hollow, on a dashed line. The final one is a diamond.
struct AcademicTrack: View {
    let stations: [AcademicStation]
    let received: Bool
    let now: Date
    let ink: AcademicInk
    let rightToLeft: Bool

    /// At most five, around the next one; the final station is always among them.
    static func window(_ all: [AcademicStation], now: Date) -> [AcademicStation] {
        guard all.count > 5 else { return all }
        let next = all.firstIndex { $0.date > now } ?? all.count - 1
        let start = max(0, min(next - 2, all.count - 5))
        var out = Array(all[start..<start + 5])
        if let last = all.last, out.last != last { out[4] = last }
        return out
    }

    var body: some View {
        Canvas { context, size in
            let shown = Self.window(stations, now: now)
            guard !shown.isEmpty else { return }
            let inset: CGFloat = 9, n = shown.count
            func point(_ i: Int) -> CGPoint {
                let t = n == 1 ? 0.5 : CGFloat(i) / CGFloat(n - 1)
                let x = inset + t * (size.width - 2 * inset)
                let lift = min(size.height / 2 - 8, 7)
                return CGPoint(x: rightToLeft ? size.width - x : x, y: size.height / 2 + (i % 2 == 0 ? lift : -lift) * (n == 1 ? 0 : 1))
            }
            let next = received ? nil : shown.firstIndex { $0.date > now }
            for i in 1..<max(n, 1) {
                let a = point(i - 1), b = point(i), mid = (a.x + b.x) / 2
                var path = Path(); path.move(to: a)
                path.addCurve(to: b, control1: CGPoint(x: mid, y: a.y), control2: CGPoint(x: mid, y: b.y))
                let done = received || shown[i].date <= now
                context.stroke(path, with: .color(done ? ink.brand : ink.line),
                               style: StrokeStyle(lineWidth: done ? 2 : 1.5, lineCap: .round, dash: done ? [] : [3, 4]))
            }
            for i in 0..<n {
                let p = point(i), s = shown[i]
                let done = received || s.date <= now
                func mark(_ r: CGFloat) -> Path {
                    guard s.final else { return Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)) }
                    var d = Path()
                    d.move(to: CGPoint(x: p.x, y: p.y - r - 1.5)); d.addLine(to: CGPoint(x: p.x + r + 1.5, y: p.y))
                    d.addLine(to: CGPoint(x: p.x, y: p.y + r + 1.5)); d.addLine(to: CGPoint(x: p.x - r - 1.5, y: p.y)); d.closeSubpath()
                    return d
                }
                context.fill(mark(5), with: .color(done ? ink.brand : ink.paper))
                context.stroke(mark(5), with: .color(done ? ink.brand : ink.muted), lineWidth: 1.4)
                if i == next {
                    context.stroke(mark(5), with: .color(ink.seal), lineWidth: 2)
                    context.stroke(Path(ellipseIn: CGRect(x: p.x - 9, y: p.y - 9, width: 18, height: 18)), with: .color(ink.seal), lineWidth: 1)
                    context.fill(Path(ellipseIn: CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4)), with: .color(ink.seal))
                }
                if received && s.final {
                    var tick = Path()
                    tick.move(to: CGPoint(x: p.x - 3, y: p.y)); tick.addLine(to: CGPoint(x: p.x - 0.5, y: p.y + 2.5)); tick.addLine(to: CGPoint(x: p.x + 3.5, y: p.y - 2.5))
                    context.stroke(tick, with: .color(ink.paper), lineWidth: 1.6)
                }
            }
        }
    }
}
