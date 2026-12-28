import SwiftUI

/// One thing lying in the crate: an installed app as an apple, or what a removed app left as its core.
struct CrateContent: Identifiable, Equatable {
    enum Kind: Equatable {
        case apple(Freshness)
        case core
    }

    let id: String
    let name: String
    let kind: Kind
    let size: Int64?
    /// The app icon, put on the apple like the sticker on real fruit.
    let icon: URL?
}

/// The signature element and the heart of the window: every app in view as an apple, as big as the space it
/// takes, colored by how long it has been lying around. Click one to pick it.
struct CrateView: View {
    @Environment(AppsViewModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spots: [CratePacking.Spot] = []
    @State private var hovered: String?

    private static let boardHeight: CGFloat = 54
    private static let postWidth: CGFloat = 16

    var body: some View {
        let contents = model.crateContents
        GeometryReader { proxy in
            let inside = CGSize(width: proxy.size.width - 2 * Self.postWidth - 12,
                                height: proxy.size.height - Self.boardHeight - 14)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.crateInside)
                pile(contents)
                    .offset(x: Self.postWidth + 6, y: 12)
                boards(size: proxy.size)
                if let spot = spots.first(where: { $0.id == hovered }), let content = contents.first(where: { $0.id == hovered }) {
                    HoverLabel(content: content)
                        .position(x: min(max(spot.center.x + Self.postWidth + 6, 130), proxy.size.width - 130),
                                  y: max(18, spot.center.y - spot.radius - 6))
                        .allowsHitTesting(false)
                }
            }
            .task(id: PackingKey(contents: contents, size: inside)) {
                // Sizes arrive one by one while they are measured: settle once per burst, not per app.
                if !spots.isEmpty { try? await Task.sleep(for: .milliseconds(150)) }
                guard !Task.isCancelled else { return }
                let packed = await Self.pack(contents.map { .init(id: $0.id, weight: Double($0.size ?? 0)) }, in: inside)
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.2)) { spots = packed }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }

    private struct PackingKey: Equatable {
        let contents: [CrateContent]
        let size: CGSize
    }

    @concurrent
    private static func pack(_ items: [CratePacking.Item], in size: CGSize) async -> [CratePacking.Spot] {
        CratePacking.pack(items, in: size)
    }

    // MARK: Fruit

    private func pile(_ contents: [CrateContent]) -> some View {
        let byID = Dictionary(contents.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ZStack(alignment: .topLeading) {
            ForEach(spots, id: \.id) { spot in
                if let content = byID[spot.id] {
                    CrateFruit(content: content, diameter: spot.radius * 2, isPicked: model.isPicked(content.id),
                               isHovered: hovered == content.id)
                        .onHover { inside in
                            if inside { hovered = content.id } else if hovered == content.id { hovered = nil }
                        }
                        .onTapGesture { model.pickFromCrate(content.id) }
                        .position(spot.center)
                        .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
                }
            }
        }
    }

    // MARK: Wood

    /// Front board with the lettering, two posts. Flat like a printed label, no wood grain.
    private func boards(size: CGSize) -> some View {
        ZStack(alignment: .bottom) {
            HStack {
                post
                Spacer()
                post
            }
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(model.filter.crateTitle)
                    .font(.sign(32))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(facts)
                    .font(.sign(20))
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
            .foregroundStyle(.woodInk)
            .padding(.horizontal, Self.postWidth + 14)
            .frame(maxWidth: .infinity)
            .frame(height: Self.boardHeight)
            .background(.wood, in: .rect(cornerRadius: 6))
            .overlay(alignment: .leading) { nails }
            .overlay(alignment: .trailing) { nails }
        }
        .frame(width: size.width, height: size.height, alignment: .bottom)
        .allowsHitTesting(false)
    }

    private var post: some View {
        RoundedRectangle(cornerRadius: 5).fill(.woodDark).frame(width: Self.postWidth)
    }

    private var nails: some View {
        VStack(spacing: 22) {
            Circle().frame(width: 5, height: 5)
            Circle().frame(width: 5, height: 5)
        }
        .foregroundStyle(.woodInk.opacity(0.55))
        .frame(width: Self.postWidth)
    }

    // MARK: Text

    private var facts: String {
        if model.filter == .orphans {
            let groups = model.visibleOrphans
            let count = groups.count
            return "\(count == 1 ? "1 gelöschte App" : "\(count) gelöschte Apps")  ·  \(groups.reduce(0) { $0 + $1.size }.fileSize)"
        }
        let count = model.visibleApps.count
        return "\(count == 1 ? "1 App" : "\(count) Apps")  ·  \(model.visibleTotalSize.fileSize)"
    }

    private var summary: String { "\(model.filter.crateTitle), \(facts)" }
}

/// Name and size of the apple under the pointer.
private struct HoverLabel: View {
    let content: CrateContent

    var body: some View {
        HStack(spacing: 8) {
            Text(content.name).fontWeight(.semibold).truncationMode(.middle)
            Text(content.size?.fileSize ?? "…").monospacedDigit().foregroundStyle(.inkSecondary).layoutPriority(1)
        }
        .lineLimit(1)
        .foregroundStyle(.ink)
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(.surface, in: .rect(cornerRadius: 8))
        .frame(maxWidth: 260)
    }
}

/// An apple with the app icon as its sticker, or an apple core. Flat colors.
private struct CrateFruit: View {
    let content: CrateContent
    let diameter: CGFloat
    let isPicked: Bool
    let isHovered: Bool

    var body: some View {
        ZStack {
            switch content.kind {
            case .apple(let freshness):
                apple(freshness)
            case .core:
                // Picked cores go to the Trash: the one thing that is red.
                CoreMark(color: isPicked ? .remove : .appleWindfall)
                    .overlay { if isPicked { AppleCore().stroke(.white, lineWidth: 2) } }
                    .rotationEffect(tilt(range: 24))
            }
        }
        .frame(width: diameter, height: diameter)
        .scaleEffect(isHovered ? 1.06 : 1)
        .contentShape(Circle())
    }

    private func apple(_ freshness: Freshness) -> some View {
        ZStack {
            Group {
                if diameter >= 18 {
                    Stem().stroke(Color.woodDark, style: StrokeStyle(lineWidth: max(1.5, diameter / 18), lineCap: .round))
                    if freshness != .windfall { Leaf().fill(.leaf) }
                }
                AppleBody().fill(freshness.color)
                if isPicked { AppleBody().stroke(.white, lineWidth: max(2, min(4, diameter / 14))) }
            }
            // The drawn body is a bit smaller than its box; fill the packed circle with it.
            .scaleEffect(1.08, anchor: .bottom)
            .rotationEffect(freshness == .windfall ? .degrees(90) + tilt(range: 30) : tilt(range: 14))
            if diameter >= 26, let icon = content.icon {
                AppIconView(url: icon, size: diameter * 0.56)
                    .rotationEffect(tilt(range: 14))
                    .offset(freshness == .windfall ? .zero : CGSize(width: 0, height: diameter * 0.09))
            }
        }
    }

    /// Every apple lies a little differently, but always the same way.
    private func tilt(range: Double) -> Angle {
        let seed = CratePacking.scatter(content.id)
        return .degrees(Double(seed % 1000) / 1000 * 2 * range - range)
    }
}
