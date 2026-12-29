import SwiftUI

/// The reactor: a housing, ten copper coils with light between them, and a bright core.
/// It turns slowly when idle, faster while thinking, and pulses with the voice.
struct ReactorView: View {
    var mode: Mode
    var level: Double

    private let cyan = Color(red: 0.16, green: 0.85, blue: 1)
    private let ice = Color(red: 0.9, green: 0.98, blue: 1)
    private let copper = Color(red: 0.6, green: 0.38, blue: 0.2)

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate
                let side = min(size.width, size.height)
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let R = side / 2 * 0.96
                let busy: Double = mode == .thinking ? 1 : (mode == .listening || mode == .speaking) ? 0.6 : 0.15
                let pulse = 0.5 + 0.5 * sin(t * (mode == .idle ? 1.3 : 5))
                let glow = 0.55 + 0.25 * pulse * busy + 0.35 * level

                func circle(_ r: Double) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
                func pt(_ r: Double, _ a: Double) -> CGPoint { CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a)) }

                // housing
                ctx.fill(circle(R), with: .radialGradient(Gradient(colors: [Color(white: 0.16), Color(white: 0.06)]), center: c, startRadius: R * 0.3, endRadius: R))
                ctx.stroke(circle(R), with: .color(Color(white: 0.45)), lineWidth: side * 0.006)
                ctx.stroke(circle(R * 0.92), with: .color(Color(white: 0.2)), lineWidth: side * 0.004)

                // coils, turning
                let n = 10
                let spin = t * (0.05 + 0.5 * busy)
                for i in 0..<n {
                    let a = Double(i) * 2 * .pi / Double(n) + spin
                    let w = 2 * .pi / Double(n) * 0.62
                    var p = Path()
                    p.move(to: pt(R * 0.86, a - w / 2)); p.addLine(to: pt(R * 0.86, a + w / 2))
                    p.addLine(to: pt(R * 0.58, a + w / 2 * 0.8)); p.addLine(to: pt(R * 0.58, a - w / 2 * 0.8)); p.closeSubpath()
                    ctx.fill(p, with: .linearGradient(Gradient(colors: [copper.opacity(0.95), copper.opacity(0.6)]), startPoint: pt(R * 0.86, a), endPoint: pt(R * 0.58, a)))
                    for k in 0..<6 {
                        let rr = R * (0.61 + 0.22 * Double(k) / 5)
                        var arc = Path()
                        arc.addArc(center: c, radius: rr, startAngle: .radians(a - w / 2 * 0.85), endAngle: .radians(a + w / 2 * 0.85), clockwise: false)
                        ctx.stroke(arc, with: .color(Color(red: 0.36, green: 0.22, blue: 0.1)), lineWidth: side * 0.003)
                    }
                    // light seam between coils
                    let s = a + .pi / Double(n)
                    var seam = Path(); seam.move(to: pt(R * 0.56, s)); seam.addLine(to: pt(R * 0.88, s))
                    var g = ctx
                    g.addFilter(.blur(radius: side * 0.012))
                    g.stroke(seam, with: .color(cyan.opacity(glow)), lineWidth: side * 0.03)
                    ctx.stroke(seam, with: .color(ice.opacity(0.9)), lineWidth: side * 0.008)
                }

                // voice ring
                if mode == .listening || mode == .speaking {
                    for i in 0..<60 {
                        let a = Double(i) / 60 * 2 * .pi
                        let amp = R * (0.02 + 0.07 * abs(sin(t * 7 + Double(i) * 0.6)) * (0.3 + level))
                        var l = Path(); l.move(to: pt(R * 0.93, a)); l.addLine(to: pt(R * 0.93 + amp, a))
                        ctx.stroke(l, with: .color(cyan.opacity(0.8)), lineWidth: side * 0.006)
                    }
                }

                // core
                var halo = ctx
                halo.addFilter(.blur(radius: side * 0.06))
                halo.fill(circle(R * 0.55), with: .color(cyan.opacity(0.55 * glow)))
                ctx.fill(circle(R * 0.54), with: .radialGradient(Gradient(colors: [.white, ice, cyan, cyan.opacity(0.4)]), center: c, startRadius: 0, endRadius: R * 0.54))
                ctx.stroke(circle(R * 0.54), with: .color(ice), lineWidth: side * 0.01)
                ctx.stroke(circle(R * 0.35), with: .color(Color(red: 0.47, green: 0.63, blue: 0.7)), lineWidth: side * 0.012)
                for i in 0..<3 {
                    let a = -Double.pi / 2 + Double(i) * 2 * .pi / 3 + spin * 0.5
                    var l = Path(); l.move(to: pt(R * 0.19, a)); l.addLine(to: pt(R * 0.35, a))
                    ctx.stroke(l, with: .color(Color(red: 0.47, green: 0.63, blue: 0.7)), lineWidth: side * 0.012)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Reactor de JARVIS")
    }
}
