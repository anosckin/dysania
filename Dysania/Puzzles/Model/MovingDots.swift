import Foundation

/// Eight dots that look the same once they move. Three of them were red.
struct MovingDots: Hashable, Sendable {
    struct Dot: Hashable, Sendable {
        var position: SIMD2<Double>
        /// Always one long. The speed is the same for all of them.
        var direction: SIMD2<Double>
    }

    enum Phase: Sendable {
        /// Three of them are red.
        case showing
        case moving
        case picking
    }

    static let count = 8
    static let redCount = 3
    static let radius = 21.0
    /// How long they move, in seconds.
    static let duration = 4.6
    /// Closer than this they turn away, so two never look like one.
    static let gap = 84.0
    /// Points per second. They start and stop slowly.
    private static let speed = 95.0

    private(set) var dots: [Dot]
    let red: Set<Int>
    /// Where they move, in points.
    private(set) var area: SIMD2<Double>
    private(set) var time = 0.0
    private(set) var isStarted = false
    private(set) var picked: Set<Int> = []

    init(dots: [Dot], red: Set<Int>, area: SIMD2<Double>) {
        self.dots = dots
        self.red = red
        self.area = area
    }

    var isOver: Bool {
        time >= Self.duration
    }

    /// The screen was turned, or it's another size.
    mutating func fit(_ area: SIMD2<Double>) {
        guard area != self.area else { return }
        for index in dots.indices {
            dots[index].position = Self.inside(area, dots[index].position / self.area * area)
        }
        self.area = area
    }

    var phase: Phase {
        !isStarted ? .showing : isOver ? .picking : .moving
    }

    var isFull: Bool {
        picked.count == Self.redCount
    }

    var isRight: Bool {
        isRight(picked)
    }

    func isRight(_ picked: Set<Int>) -> Bool {
        picked == red
    }

    mutating func start() {
        isStarted = true
    }

    /// Only once they've stopped.
    mutating func pick(_ dot: Int) {
        guard phase == .picking else { return }
        picked.toggle(dot, limit: Self.redCount)
    }

    mutating func move(for seconds: Double) {
        guard phase == .moving else { return }
        // After a hiccup they carry on from where they were, instead of jumping.
        let seconds = min(max(seconds, 0), 0.04)
        time += seconds
        let pace = max(0, min(1, time / 0.5, (Self.duration - time) / 0.5))
        for index in dots.indices {
            dots[index].position += dots[index].direction * Self.speed * pace * seconds
            bounce(index)
        }
        for first in dots.indices {
            for second in dots.indices where second > first {
                turnAway(first, second)
            }
        }
    }

    private mutating func bounce(_ index: Int) {
        let kept = Self.inside(area, dots[index].position)
        for axis in 0 ..< 2 {
            if kept[axis] > dots[index].position[axis] { dots[index].direction[axis] = abs(dots[index].direction[axis]) }
            if kept[axis] < dots[index].position[axis] { dots[index].direction[axis] = -abs(dots[index].direction[axis]) }
        }
        dots[index].position = kept
    }

    private mutating func turnAway(_ first: Int, _ second: Int) {
        let between = dots[second].position - dots[first].position
        let distance = max((between * between).sum().squareRoot(), 0.001)
        guard distance < Self.gap else { return }
        let normal = between / distance
        // A little at a time, so nobody sees a dot jump.
        let push = normal * min((Self.gap - distance) / 2, 1.6)
        dots[first].position = Self.inside(area, dots[first].position - push)
        dots[second].position = Self.inside(area, dots[second].position + push)
        let closing = ((dots[first].direction - dots[second].direction) * normal).sum()
        guard closing > 0 else { return }
        dots[first].direction = Self.unit(dots[first].direction - normal * closing)
        dots[second].direction = Self.unit(dots[second].direction + normal * closing)
    }

    private static func inside(_ area: SIMD2<Double>, _ position: SIMD2<Double>) -> SIMD2<Double> {
        position.clamped(lowerBound: .init(repeating: radius), upperBound: area - radius)
    }

    private static func unit(_ direction: SIMD2<Double>) -> SIMD2<Double> {
        let length = (direction * direction).sum().squareRoot()
        return length > 0.001 ? direction / length : [1, 0]
    }

    // MARK: - Making one

    static func random(area: SIMD2<Double> = [353, 430]) -> MovingDots {
        while true {
            var dots: [Dot] = []
            for _ in 0 ..< 400 where dots.count < count {
                let position = SIMD2(Double.random(in: radius ... area.x - radius), .random(in: radius ... area.y - radius))
                guard dots.allSatisfy({ dot in
                    let between = dot.position - position
                    return (between * between).sum().squareRoot() > gap
                }) else { continue }
                let angle = Double.random(in: 0 ..< 2 * .pi)
                dots.append(Dot(position: position, direction: [cos(angle), sin(angle)]))
            }
            guard dots.count == count else { continue }
            return MovingDots(dots: dots, red: Set((0 ..< count).shuffled().prefix(redCount)), area: area)
        }
    }
}
