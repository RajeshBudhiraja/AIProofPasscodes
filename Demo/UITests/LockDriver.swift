import XCTest

/// Uses the demo the way a person does: by reading the screen and touching it.
@MainActor
class LockTestCase: XCTestCase {
    let app = XCUIApplication()
    var extraArguments: [String] { [] }

    override func setUp() async throws {
        continueAfterFailure = false
        app.launchArguments = ["-resetLock"] + extraArguments
        app.launch()
    }

    func relaunch() {
        app.terminate()
        app.launchArguments = []
        app.launch()
    }

    func choose(_ title: String) {
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
    }

    func expect(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: 10), "Missing: \(text)", file: file, line: line)
    }

    func tapKeys(_ names: [String]) {
        for name in names { app.buttons[name].tap() }
    }
}

/// A maze as seen in a screenshot. Walls and the dot are found by color.
struct SeenMaze {
    static let side = 7
    let frame: CGRect
    let dot: Int
    private var openings: [[Int]] = Array(repeating: [], count: side * side)

    init?(screenshot: UIImage, frame: CGRect) {
        guard let image = screenshot.cgImage else { return nil }
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let scale = CGFloat(width) / screenshot.size.width
        func color(_ x: CGFloat, _ y: CGFloat) -> (r: Int, g: Int, b: Int) {
            let i = (Int(y * scale) * width + Int(x * scale)) * 4
            return (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
        }
        let cell = frame.width / CGFloat(Self.side)
        /// True if a dark line crosses the short stretch around the point.
        func isWall(_ x: CGFloat, _ y: CGFloat, horizontalScan: Bool) -> Bool {
            stride(from: -3.0, through: 3.0, by: 0.33).contains { offset in
                let c = horizontalScan ? color(x + offset, y) : color(x, y + offset)
                return c.r < 90 && c.g < 90 && c.b < 90
            }
        }
        var found: Int?
        var openings = self.openings
        for index in 0..<Self.side * Self.side {
            let x = frame.minX + (CGFloat(index % Self.side) + 0.5) * cell
            let y = frame.minY + (CGFloat(index / Self.side) + 0.5) * cell
            // Just off center is inside the dot but outside the thinner trail.
            let nearCenter = color(x + cell * 0.13, y + cell * 0.13)
            if nearCenter.b > 200 && nearCenter.r < 80 { found = index }
            if index % Self.side < Self.side - 1, !isWall(x + cell / 2, y, horizontalScan: true) {
                openings[index].append(index + 1)
                openings[index + 1].append(index)
            }
            if index / Self.side < Self.side - 1, !isWall(x, y + cell / 2, horizontalScan: false) {
                openings[index].append(index + Self.side)
                openings[index + Self.side].append(index)
            }
        }
        guard let found else { return nil }
        self.frame = frame
        self.dot = found
        self.openings = openings
    }

    func path(to end: Int) -> [Int]? {
        var queue = [[dot]], visited: Set<Int> = [dot]
        while !queue.isEmpty {
            let path = queue.removeFirst()
            if path.last == end { return path }
            for next in openings[path.last!] where visited.insert(next).inserted { queue.append(path + [next]) }
        }
        return nil
    }

    func center(_ index: Int) -> CGPoint {
        let cell = frame.width / CGFloat(Self.side)
        return CGPoint(x: frame.minX + (CGFloat(index % Self.side) + 0.5) * cell,
                       y: frame.minY + (CGFloat(index / Self.side) + 0.5) * cell)
    }

    func index(of point: CGPoint) -> Int {
        let cell = frame.width / CGFloat(Self.side)
        return Int((point.y - frame.minY) / cell) * Self.side + Int((point.x - frame.minX) / cell)
    }
}

extension LockTestCase {
    static let flags = ["Sun", "Moon", "Star", "Heart", "Bolt", "Leaf", "Cloud"].map { "\($0) flag" }

    func draw(_ route: [String], mazeFrame: CGRect) throws {
        for flag in route { try drawLine(to: flag, mazeFrame: mazeFrame) }
    }

    private func drawLine(to flag: String, mazeFrame: CGRect) throws {
        for _ in 0..<30 {
            let maze = try XCTUnwrap(SeenMaze(screenshot: XCUIScreen.main.screenshot().image, frame: mazeFrame))
            var occupied: [Int: String] = [:]
            // One snapshot is much faster than looking up each flag.
            for (name, frame) in try app.snapshot().framesByLabel() where Self.flags.contains(name) {
                occupied[maze.index(of: CGPoint(x: frame.midX, y: frame.midY))] = name
            }
            let goal = try XCTUnwrap(occupied.first { $0.value == flag }?.key)
            let path = try XCTUnwrap(maze.path(to: goal), "No way to \(flag)")
            // Lifting on another flag would pick it, so only stop on empty cells or the goal.
            // Keep to straight corridors, turning only when a flag sits on the corner.
            let stops = (1..<path.count).filter { $0 <= 4 && (path[$0] == goal || occupied[path[$0]] == nil) }
            let step = path[1] - path[0]
            let straight = stops.last { path[$0] - path[0] == step * $0 }
            let stop = try XCTUnwrap(straight ?? stops.first)
            let origin = app.coordinate(withNormalizedOffset: .zero)
            func coordinate(_ index: Int) -> XCUICoordinate {
                let point = maze.center(index)
                return origin.withOffset(CGVector(dx: point.x, dy: point.y))
            }
            coordinate(path[0]).press(forDuration: 0.02, thenDragTo: coordinate(path[stop]), withVelocity: .fast, thenHoldForDuration: 0.02)
            if path[stop] == goal { return }
        }
        add(XCTAttachment(screenshot: XCUIScreen.main.screenshot()))
        XCTFail("Did not reach \(flag)")
    }
}

extension XCUIElementSnapshot {
    @MainActor
    func framesByLabel() -> [String: CGRect] {
        children.reduce(into: label.isEmpty ? [:] : [label: frame]) { result, child in
            result.merge(child.framesByLabel()) { first, _ in first }
        }
    }
}
