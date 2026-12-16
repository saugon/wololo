import Foundation

/// The sizes nodes are drawn at. They live here, not in the view, because layout, hit-testing and the free
/// spot all need them and must agree with what is drawn.
public enum GoalNodeMetrics {
    /// A step at width 1; the canvas draws it `widthScale` times as wide, at the same height and with the same text.
    public static let baseStepSize = CanvasSize(width: 168, height: 72)
    /// The final node is a pill, narrower and taller than a step so it reads as the goal, not one more task.
    public static let baseFinalSize = CanvasSize(width: 128, height: 84)
    /// The widths the person picks from under the canvas: wider nodes fit more of their titles.
    public static let widths: [(value: Double, label: String)] = [(1, "Angostos"), (1.3, "Medianos"), (1.6, "Anchos"),
                                                                  (2, "Muy anchos")]
    public static let defaultWidth = 1.3
    public static let widthRange = 0.5...3.0
    /// How wide nodes are drawn, set from the person's choice (`PlanningPrefs.nodeWidth`). Only the width changes: the
    /// height, the text and the gaps between nodes stay the same.
    public static var widthScale = defaultWidth {
        didSet { if !widthScale.isFinite || !widthRange.contains(widthScale) { widthScale = defaultWidth } }
    }

    public static var stepSize: CanvasSize { widened(baseStepSize) }
    public static var finalSize: CanvasSize { widened(baseFinalSize) }
    /// The room arrows bend in between one layer and the next.
    public static let layerGap = 80.0
    /// From one layer's top to the next one's: a step and the room its arrows bend in.
    public static var layerPitch: Double { stepSize.height + layerGap }
    /// From one step's left edge to its sibling's in the same layer.
    public static var siblingPitch: Double { stepSize.width + 32 }

    private static func widened(_ size: CanvasSize) -> CanvasSize {
        CanvasSize(width: size.width * widthScale, height: size.height)
    }
}

/// Canvas geometry of a goal: where its nodes go when sorted, the space they take and what lies under a point.
extension Goal {
    public static func size(of id: String) -> CanvasSize {
        isFinal(id) ? GoalNodeMetrics.finalSize : GoalNodeMetrics.stepSize
    }

    /// The node's rectangle on the canvas; its stored position is the top-left corner.
    public func rect(of id: String) -> CanvasRect? {
        position(of: id).map { CanvasRect(origin: $0, size: Self.size(of: id)) }
    }

    /// Where the connect handle sits: the middle of the node's top edge, where arrows leave from towards what the
    /// step leads to.
    public func handlePoint(of id: String) -> CanvasPoint? {
        rect(of: id).map { CanvasPoint(x: $0.midX, y: $0.minY) }
    }

    /// The rectangle every node fits in, the final node included, so "Ajustar" never leaves the goal out.
    public func bounds() -> CanvasRect {
        nodes.reduce(CanvasRect(origin: finalPosition, size: GoalNodeMetrics.finalSize)) { result, node in
            result.union(CanvasRect(origin: node.position, size: GoalNodeMetrics.stepSize))
        }
    }

    /// The positions "Ordenar" gives every node, keyed by id (the final node under `Goal.finalID`).
    ///
    /// The hierarchy reads from the goal down: the final node on top, and under it the steps that lead to it. A step's
    /// layer is the length of the longest path reaching it from a step nothing depends on, and the deeper layers sit
    /// higher, so every arrow points up, towards the goal; the steps nothing depends on are at the bottom. Within a
    /// layer steps keep their current left-to-right order (then top to bottom, then creation order), so sorting twice
    /// changes nothing and a person's rough arrangement survives. Layers are centered on the widest one, and so is the
    /// final node.
    public func layeredLayout(origin: CanvasPoint = .zero, layerPitch: Double = GoalNodeMetrics.layerPitch,
                              siblingPitch: Double = GoalNodeMetrics.siblingPitch) -> [String: CanvasPoint] {
        let layers = stepLayers()
        let layerCount = (layers.values.max() ?? -1) + 1
        var byLayer = Array(repeating: [Int](), count: layerCount)
        for (index, node) in nodes.enumerated() {
            byLayer[layers[node.id] ?? 0].append(index)
        }
        let widest = byLayer.map(\.count).max() ?? 0
        let stepWidth = GoalNodeMetrics.stepSize.width
        let finalWidth = GoalNodeMetrics.finalSize.width
        let centerX = origin.x + (widest > 0 ? (Double(widest - 1) * siblingPitch + stepWidth) / 2 : finalWidth / 2)

        var positions: [String: CanvasPoint] = [:]
        for (layer, members) in byLayer.enumerated() {
            let ordered = members.sorted { a, b in
                let pa = nodes[a].position, pb = nodes[b].position
                if pa.x != pb.x { return pa.x < pb.x }
                return pa.y != pb.y ? pa.y < pb.y : a < b
            }
            let left = centerX - (Double(ordered.count - 1) * siblingPitch + stepWidth) / 2
            // Layer `layerCount - 1` goes right under the goal, layer 0 at the bottom.
            let y = origin.y + GoalNodeMetrics.finalSize.height + GoalNodeMetrics.layerGap
                + Double(layerCount - 1 - layer) * layerPitch
            for (slot, index) in ordered.enumerated() {
                positions[nodes[index].id] = CanvasPoint(x: left + Double(slot) * siblingPitch, y: y)
            }
        }
        positions[Self.finalID] = CanvasPoint(x: centerX - finalWidth / 2, y: origin.y)
        return positions
    }

    /// "Ordenar": moves every node to its place in `layeredLayout`.
    public mutating func applyLayeredLayout(origin: CanvasPoint = .zero) {
        for (id, point) in layeredLayout(origin: origin) {
            move(id, to: point)
        }
    }

    /// Where "+ Nodo" drops a new step: the first spot, scanning the visible part of the canvas row by row,
    /// where a step fits without touching any node. When the view is full it goes under everything, so it
    /// still never covers a node.
    public func freeSpot(visible: CanvasRect) -> CanvasPoint {
        let size = GoalNodeMetrics.stepSize
        let gap = 16.0
        let occupied = (nodes.map(\.id) + [Self.finalID]).compactMap { rect(of: $0)?.expanded(by: gap) }
        let area = visible.expanded(by: -gap)
        let step = 24.0
        var y = area.minY
        while y + size.height <= area.maxY {
            var x = area.minX
            while x + size.width <= area.maxX {
                let candidate = CanvasRect(origin: CanvasPoint(x: x, y: y), size: size)
                if !occupied.contains(where: { $0.intersects(candidate) }) {
                    return candidate.origin
                }
                x += step
            }
            y += step
        }
        let all = bounds()
        return CanvasPoint(x: all.minX, y: all.maxY + GoalNodeMetrics.layerPitch - GoalNodeMetrics.stepSize.height)
    }

    /// The node under `point`. The final node is drawn last, over the steps, and steps later in `nodes` over
    /// earlier ones, so the search goes from the top of that stack down.
    public func hitNode(at point: CanvasPoint) -> String? {
        let stack = nodes.map(\.id) + [Self.finalID]
        return stack.reversed().first { rect(of: $0)?.contains(point) == true }
    }

    /// The arrow closest to `point`, if any lies within `tolerance` (canvas units; divide a screen tolerance by
    /// the zoom). Arrows are thin, so clicking needs some slack.
    public func hitEdge(at point: CanvasPoint, tolerance: Double) -> GoalEdge? {
        var best: (edge: GoalEdge, distance: Double)?
        for edge in edges {
            guard let source = rect(of: edge.from), let target = rect(of: edge.to) else { continue }
            let d = distance(from: point, toCurve: edgeCurve(from: source, to: target))
            if d <= tolerance, d < best?.distance ?? .infinity {
                best = (edge, d)
            }
        }
        return best?.edge
    }

    /// Longest-path depth (the layer) of every step, ignoring arrows into the final node. The graph is acyclic (`connect`
    /// refuses loops, and so does decoding), so the memoized walk terminates.
    private func stepLayers() -> [String: Int] {
        var columns: [String: Int] = [:]
        var visiting = Set<String>()
        func column(of id: String) -> Int {
            if let known = columns[id] { return known }
            // A loop can't be saved, but if one slipped in, cutting it here beats recursing forever.
            guard visiting.insert(id).inserted else { return 0 }
            let depth = predecessors(of: id).filter { !Self.isFinal($0) && node($0) != nil }
                .map { column(of: $0) + 1 }.max() ?? 0
            visiting.remove(id)
            columns[id] = depth
            return depth
        }
        for node in nodes {
            _ = column(of: node.id)
        }
        return columns
    }
}
