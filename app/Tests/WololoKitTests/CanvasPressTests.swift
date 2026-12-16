import XCTest
@testable import WololoKit

final class CanvasPressTests: XCTestCase {
    override func setUp() {
        super.setUp()
        GoalNodeMetrics.widthScale = 1
    }

    override func tearDown() {
        GoalNodeMetrics.widthScale = GoalNodeMetrics.defaultWidth
        super.tearDown()
    }

    /// A at (0, 400) and B at (0, 0), with the arrow A → B straight up and the final node off to the right.
    private var goal: Goal {
        var goal = Goal(id: "g", projectID: "acme__shop", title: "Ecommerce terminado", updatedAt: 0)
        goal.addNode(GoalNode(id: "A", title: "A", position: CanvasPoint(x: 0, y: 400)))
        goal.addNode(GoalNode(id: "B", title: "B", position: CanvasPoint(x: 0, y: 0)))
        goal.finalPosition = CanvasPoint(x: 400, y: 0)
        XCTAssertEqual(goal.connect(from: "A", to: "B"), .ok)
        return goal
    }

    private let viewport = Viewport.identity

    func testHandleBeatsNode() throws {
        let handle = try XCTUnwrap(goal.handlePoint(of: "A"))
        let inside = CanvasPoint(x: handle.x, y: handle.y + 3)
        XCTAssertEqual(CanvasPress.target(goal: goal, viewport: viewport, selectedNodeID: "A", point: inside),
                       .handle(nodeID: "A"))
        XCTAssertEqual(CanvasPress.target(goal: goal, viewport: viewport, selectedNodeID: nil, point: inside), .node("A"))
    }

    func testHandleFollowsTheZoom() throws {
        let zoomed = Viewport(offset: CanvasPoint(x: 50, y: 20), zoom: 2)
        let handle = zoomed.toScreen(try XCTUnwrap(goal.handlePoint(of: "A")))
        XCTAssertEqual(CanvasPress.target(goal: goal, viewport: zoomed, selectedNodeID: "A",
                                          point: CanvasPoint(x: handle.x, y: handle.y - 8)), .handle(nodeID: "A"))
    }

    func testNodeBeatsEdge() throws {
        var overlapped = goal
        // C sits across the arrow A → B, so a press there lands on both.
        overlapped.addNode(GoalNode(id: "C", title: "C", position: CanvasPoint(x: 0, y: 200)))
        let point = CanvasPoint(x: 84, y: 250)
        XCTAssertNotNil(overlapped.hitEdge(at: point, tolerance: CanvasPress.edgeTolerance))
        XCTAssertEqual(CanvasPress.target(goal: overlapped, viewport: viewport, selectedNodeID: nil, point: point),
                       .node("C"))
    }

    func testEdgeBeatsBackground() {
        let point = CanvasPoint(x: 84, y: 236)
        XCTAssertEqual(CanvasPress.target(goal: goal, viewport: viewport, selectedNodeID: nil, point: point),
                       .edge(GoalEdge(from: "A", to: "B")))
        XCTAssertEqual(CanvasPress.target(goal: goal, viewport: viewport, selectedNodeID: nil,
                                          point: CanvasPoint(x: 300, y: 236)), .background)
    }

    func testFinalNodeHasNoHandle() throws {
        let handle = try XCTUnwrap(goal.handlePoint(of: Goal.finalID))
        XCTAssertEqual(CanvasPress.target(goal: goal, viewport: viewport, selectedNodeID: Goal.finalID,
                                          point: CanvasPoint(x: handle.x, y: handle.y + 2)), .node(Goal.finalID))
        XCTAssertEqual(CanvasPress.target(goal: goal, viewport: viewport, selectedNodeID: Goal.finalID,
                                          point: CanvasPoint(x: handle.x, y: handle.y - 2)), .background)
    }

    func testDropOnEmptySpaceIsNil() {
        XCTAssertNil(CanvasPress.dropResult(goal: goal, from: "A", point: CanvasPoint(x: 300, y: 236),
                                            viewport: viewport))
        XCTAssertNil(CanvasPress.dropTarget(goal: goal, point: CanvasPoint(x: 300, y: 236), viewport: viewport))
    }

    func testDropTargetFollowsTheZoomAndOffset() {
        let zoomed = Viewport(offset: CanvasPoint(x: 50, y: 20), zoom: 2)
        // B spans x 0…168, y 0…72 on the canvas: x 50…386, y 20…164 on screen.
        XCTAssertEqual(CanvasPress.dropTarget(goal: goal, point: CanvasPoint(x: 100, y: 80), viewport: zoomed), "B")
        XCTAssertNil(CanvasPress.dropTarget(goal: goal, point: CanvasPoint(x: 100, y: 170), viewport: zoomed))
        XCTAssertNil(CanvasPress.dropTarget(goal: goal, point: CanvasPoint(x: 40, y: 80), viewport: zoomed))
        XCTAssertEqual(CanvasPress.dropResult(goal: goal, from: "B", point: CanvasPoint(x: 100, y: 850),
                                              viewport: zoomed), .cycle)
    }

    func testEdgeToleranceIsInScreenPointsAtEveryZoom() {
        // Along x = 84 the arrow A → B runs straight up, so a point straight to its right is that far from it.
        for zoom in [0.5, 2.0] {
            let viewport = Viewport(offset: CanvasPoint(x: 30, y: 10), zoom: zoom)
            let onArrow = viewport.toScreen(CanvasPoint(x: 84, y: 236))
            let hit = CanvasPoint(x: onArrow.x + 6, y: onArrow.y)
            let miss = CanvasPoint(x: onArrow.x + 7, y: onArrow.y)
            XCTAssertEqual(CanvasPress.target(goal: goal, viewport: viewport, selectedNodeID: nil, point: hit),
                           .edge(GoalEdge(from: "A", to: "B")), "zoom \(zoom)")
            XCTAssertEqual(CanvasPress.target(goal: goal, viewport: viewport, selectedNodeID: nil, point: miss),
                           .background, "zoom \(zoom)")
        }
    }

    func testDropResults() {
        let onB = CanvasPoint(x: 50, y: 30)
        let onA = CanvasPoint(x: 50, y: 430)
        let onFinal = CanvasPoint(x: 440, y: 40)
        XCTAssertEqual(CanvasPress.dropTarget(goal: goal, point: onB, viewport: viewport), "B")
        XCTAssertEqual(CanvasPress.dropResult(goal: goal, from: "B", point: onA, viewport: viewport), .cycle)
        XCTAssertEqual(CanvasPress.dropResult(goal: goal, from: "A", point: onB, viewport: viewport), .duplicate)
        XCTAssertEqual(CanvasPress.dropResult(goal: goal, from: "B", point: onFinal, viewport: viewport), .ok)
    }
}
