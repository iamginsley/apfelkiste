import Foundation

/// Piles circles into a box, the way apples settle in a crate: big ones first, each one dropped where it
/// comes to rest lowest. The area of a circle follows its weight. Pure and deterministic.
struct CratePacking {
    struct Item: Sendable, Equatable {
        let id: String
        let weight: Double
    }

    struct Spot: Sendable, Equatable {
        let id: String
        let center: CGPoint
        let radius: CGFloat
    }

    /// Below this an apple is only a dot; the smallest apps are drawn this big whatever they weigh.
    static let minRadius: CGFloat = 6
    private static let gap: CGFloat = 1.5

    /// The largest scale at which everything stays below the rim.
    static func pack(_ items: [Item], in size: CGSize) -> [Spot] {
        guard !items.isEmpty, size.width > 20, size.height > 20 else { return [] }
        let sorted = tumbled(items.sorted { ($0.weight, $1.id) > ($1.weight, $0.id) })
        let maxRadius = size.height * 0.4
        let heaviest = max(items.map(\.weight).max() ?? 1, 1).squareRoot()

        var low: CGFloat = 0
        var high = maxRadius / heaviest
        var best = pile(sorted, scale: high, minRadius: minRadius, in: size)
        if fits(best) { return centered(best, in: size) }
        // Very many apps in a small window: let the dots shrink until the pile fits at all.
        var smallest = minRadius
        best = pile(sorted, scale: 0, minRadius: smallest, in: size)
        while !fits(best), smallest > 1 {
            smallest *= 0.8
            best = pile(sorted, scale: 0, minRadius: smallest, in: size)
        }
        for _ in 0..<7 {
            let middle = (low + high) / 2
            let candidate = pile(sorted, scale: middle, minRadius: smallest, in: size)
            if fits(candidate) { best = candidate; low = middle } else { high = middle }
        }
        return centered(best, in: size)
    }

    /// Big ones roughly first, but mixed among their neighbours: a strict order looks lined up, not poured in.
    private static func tumbled(_ items: [Item]) -> [Item] {
        stride(from: 0, to: items.count, by: 10).flatMap { start in
            items[start..<min(start + 10, items.count)].sorted { (scatter($0.id), $0.id) < (scatter($1.id), $1.id) }
        }
    }

    /// A stable pseudo-random number per ID (Swift's own hashes change with every launch).
    static func scatter(_ id: String) -> UInt32 {
        var hash = id.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        hash ^= hash >> 15
        return hash &* 2_654_435_769
    }

    /// A few apples lie in the middle of the crate instead of against its left wall.
    private static func centered(_ spots: [Spot], in size: CGSize) -> [Spot] {
        let shift = (size.width - (spots.map { $0.center.x + $0.radius }.max() ?? size.width)) / 2
        return spots.map { Spot(id: $0.id, center: CGPoint(x: $0.center.x + shift, y: $0.center.y), radius: $0.radius) }
    }

    private static func fits(_ spots: [Spot]) -> Bool {
        spots.allSatisfy { $0.center.y - $0.radius >= 0 }
    }

    private static func pile(_ items: [Item], scale: CGFloat, minRadius: CGFloat, in size: CGSize) -> [Spot] {
        var spots: [Spot] = []
        spots.reserveCapacity(items.count)
        for item in items {
            let radius = max(minRadius, scale * item.weight.squareRoot())
            let range = radius...max(radius, size.width - radius)

            /// Where the apple comes to rest when it drops straight down at `x`.
            func rest(at x: CGFloat) -> CGFloat {
                var y = size.height - radius
                for spot in spots {
                    let reach = spot.radius + radius + gap
                    let dx = abs(spot.center.x - x)
                    if dx < reach { y = min(y, spot.center.y - (reach * reach - dx * dx).squareRoot()) }
                }
                return y
            }
            func lowest(from start: CGFloat, to end: CGFloat, step: CGFloat) -> CGFloat {
                var bestX = start
                var bestY = -CGFloat.infinity
                var x = start
                while x <= end {
                    let y = rest(at: x)
                    if y > bestY + 0.01 { bestY = y; bestX = x }
                    x += step
                }
                return bestX
            }

            let coarse = lowest(from: range.lowerBound, to: range.upperBound, step: 4)
            let x = lowest(from: max(range.lowerBound, coarse - 4), to: min(range.upperBound, coarse + 4), step: 0.5)
            spots.append(Spot(id: item.id, center: CGPoint(x: x, y: rest(at: x)), radius: radius))
        }
        return spots
    }
}
