import SwiftUI

/// A smooth, anatomically proportioned standing figure (relaxed A-pose), drawn as one closed outline.
/// The male figure has broader shoulders and straighter hips; the female figure a narrower waist and fuller hips.
nonisolated struct BodySilhouette: Shape {
    enum Build: Sendable { case male, female }
    var build: Build = .male

    /// Width-to-height ratio of the figure, for framing.
    static let aspect: CGFloat = 0.40

    /// Right half of the outline, from the neck down and back up the inner leg.
    /// x: distance from the centerline as a fraction of the figure height; y: fraction of height from the top.
    private var rightHalf: [CGPoint] {
        switch build {
        case .male:
            // Fit and natural: athletic shoulders and arms, trim waist, strong legs, without an exaggerated V.
            return [CGPoint(x: 0, y: 0.09), CGPoint(x: 0.038, y: 0.112), CGPoint(x: 0.046, y: 0.146), CGPoint(x: 0.088, y: 0.170), CGPoint(x: 0.138, y: 0.185), CGPoint(x: 0.158, y: 0.215), CGPoint(x: 0.163, y: 0.260), CGPoint(x: 0.160, y: 0.31), CGPoint(x: 0.158, y: 0.355), CGPoint(x: 0.168, y: 0.4), CGPoint(x: 0.172, y: 0.46), CGPoint(x: 0.168, y: 0.5), CGPoint(x: 0.176, y: 0.535), CGPoint(x: 0.164, y: 0.56), CGPoint(x: 0.15, y: 0.54), CGPoint(x: 0.146, y: 0.48), CGPoint(x: 0.14, y: 0.42), CGPoint(x: 0.134, y: 0.36), CGPoint(x: 0.134, y: 0.3), CGPoint(x: 0.118, y: 0.245), CGPoint(x: 0.118, y: 0.29), CGPoint(x: 0.098, y: 0.4), CGPoint(x: 0.097, y: 0.44), CGPoint(x: 0.102, y: 0.5), CGPoint(x: 0.11, y: 0.56), CGPoint(x: 0.1, y: 0.64), CGPoint(x: 0.08, y: 0.725), CGPoint(x: 0.088, y: 0.79), CGPoint(x: 0.078, y: 0.86), CGPoint(x: 0.058, y: 0.935), CGPoint(x: 0.07, y: 0.975), CGPoint(x: 0.036, y: 0.99), CGPoint(x: 0.03, y: 0.935), CGPoint(x: 0.04, y: 0.85), CGPoint(x: 0.034, y: 0.79), CGPoint(x: 0.028, y: 0.73), CGPoint(x: 0.028, y: 0.64), CGPoint(x: 0.008, y: 0.555)]
        case .female:
            // Toned: defined shoulders and arms, narrow waist, strong hips, thighs and calves.
            return [CGPoint(x: 0, y: 0.09), CGPoint(x: 0.03, y: 0.112), CGPoint(x: 0.033, y: 0.15), CGPoint(x: 0.07, y: 0.17), CGPoint(x: 0.115, y: 0.188), CGPoint(x: 0.132, y: 0.218), CGPoint(x: 0.136, y: 0.265), CGPoint(x: 0.134, y: 0.315), CGPoint(x: 0.128, y: 0.355), CGPoint(x: 0.138, y: 0.405), CGPoint(x: 0.144, y: 0.465), CGPoint(x: 0.142, y: 0.5), CGPoint(x: 0.15, y: 0.532), CGPoint(x: 0.138, y: 0.556), CGPoint(x: 0.126, y: 0.538), CGPoint(x: 0.122, y: 0.48), CGPoint(x: 0.116, y: 0.42), CGPoint(x: 0.11, y: 0.36), CGPoint(x: 0.11, y: 0.3), CGPoint(x: 0.098, y: 0.245), CGPoint(x: 0.104, y: 0.3), CGPoint(x: 0.08, y: 0.4), CGPoint(x: 0.082, y: 0.43), CGPoint(x: 0.106, y: 0.49), CGPoint(x: 0.112, y: 0.53), CGPoint(x: 0.104, y: 0.62), CGPoint(x: 0.074, y: 0.725), CGPoint(x: 0.08, y: 0.795), CGPoint(x: 0.07, y: 0.865), CGPoint(x: 0.052, y: 0.935), CGPoint(x: 0.062, y: 0.975), CGPoint(x: 0.032, y: 0.99), CGPoint(x: 0.026, y: 0.935), CGPoint(x: 0.036, y: 0.85), CGPoint(x: 0.03, y: 0.79), CGPoint(x: 0.024, y: 0.73), CGPoint(x: 0.022, y: 0.64), CGPoint(x: 0.007, y: 0.56)]
        }
    }

    func path(in rect: CGRect) -> Path {
        let h = min(rect.height, rect.width / Self.aspect)
        let origin = CGPoint(x: rect.midX, y: rect.midY - h / 2)
        func map(_ p: CGPoint, mirror: Bool) -> CGPoint {
            CGPoint(x: origin.x + (mirror ? -p.x : p.x) * h, y: origin.y + p.y * h)
        }
        let right = rightHalf.map { map($0, mirror: false) }
        // Mirror without repeating the shared top point on the centerline.
        let left = rightHalf.dropFirst().reversed().map { map($0, mirror: true) }
        var body = Path.catmullRom(right + left, closed: true)
        let headRadius = 0.062 * h
        let head = Path(ellipseIn: CGRect(x: origin.x - headRadius * 0.86, y: origin.y, width: headRadius * 1.72, height: headRadius * 2.1))
        body = body.union(head)
        return body
    }
}

extension Path {
    /// Smooth closed curve through the points (centripetal-style Catmull-Rom converted to cubic Béziers).
    nonisolated static func catmullRom(_ points: [CGPoint], closed: Bool, tension: CGFloat = 0.5) -> Path {
        var path = Path()
        guard points.count > 2 else { return path }
        let n = points.count
        func p(_ i: Int) -> CGPoint { points[(i % n + n) % n] }
        path.move(to: p(0))
        for i in 0..<(closed ? n : n - 1) {
            let p0 = p(i - 1), p1 = p(i), p2 = p(i + 1), p3 = p(i + 2)
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) * tension / 3, y: p1.y + (p2.y - p0.y) * tension / 3)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) * tension / 3, y: p2.y - (p3.y - p1.y) * tension / 3)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        if closed { path.closeSubpath() }
        return path
    }
}
