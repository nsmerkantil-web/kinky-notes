import SwiftUI

struct MeetingTabs: View {
    @Binding var selection: String
    let title: (String) -> String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let tabs = ["Итог", "Транскрипт", "Заметки"]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(tabs, id: \.self) { tab in
                Button(title(tab)) { selection = tab }
                    .buttonStyle(NoteButtonStyle(selected: selection == tab, capsule: true, drawsSelection: false))
                    .accessibilityAddTraits(selection == tab ? .isSelected : [])
                    .anchorPreference(key: TabBounds.self, value: .bounds) { [tab: $0] }
            }
        }
        .padding(3)
        .backgroundPreferenceValue(TabBounds.self) { bounds in
            GeometryReader { geometry in
                if let anchor = bounds[selection], let index = tabs.firstIndex(of: selection) {
                    TabPill(target: geometry[anchor], index: index, reduceMotion: reduceMotion)
                }
            }
            .clipShape(Capsule())
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .background(NotePalette.surface, in: Capsule())
    }
}

private struct TabBounds: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]

    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct TabPill: View {
    let target: CGRect
    let index: Int
    let reduceMotion: Bool

    @State private var previousIndex: Int?
    @State private var left = Edge()
    @State private var right = Edge()

    var body: some View {
        let showTarget = previousIndex == nil || reduceMotion
        let start = showTarget ? target.minX : left.position
        let end = showTarget ? target.maxX : right.position

        RoundedRectangle(cornerRadius: 20)
            .fill(NotePalette.selection)
            .frame(width: max(0, end - start), height: target.height)
            .offset(x: start, y: target.minY)
            .task(id: MotionTarget(bounds: target, index: index, reduceMotion: reduceMotion)) {
                await move()
            }
    }

    private func move() async {
        let movingRight = index > (previousIndex ?? index)
        let animate = previousIndex != nil && previousIndex != index && !reduceMotion
        previousIndex = index
        if animate {
            let clock = ContinuousClock()
            var last = clock.now
            while !left.isSettled(at: target.minX) || !right.isSettled(at: target.maxX) {
                do {
                    try await clock.sleep(for: .milliseconds(8))
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                let now = clock.now
                let elapsed = last.duration(to: now).components
                let dt = min(Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18, 1.0 / 30) / 4
                last = now
                var nextLeft = left
                var nextRight = right
                for _ in 0..<4 {
                    nextLeft.step(toward: target.minX, leading: !movingRight, dt: dt)
                    nextRight.step(toward: target.maxX, leading: movingRight, dt: dt)
                }
                left = nextLeft
                right = nextRight
            }
        }
        left = Edge(position: target.minX)
        right = Edge(position: target.maxX)
    }

    private struct MotionTarget: Equatable {
        let bounds: CGRect
        let index: Int
        let reduceMotion: Bool
    }

    private struct Edge {
        var position: CGFloat = 0
        var velocity: CGFloat = 0

        mutating func step(toward target: CGFloat, leading: Bool, dt: CGFloat) {
            let stiffness: CGFloat = leading ? 620 : 190
            let damping: CGFloat = leading ? 36 : 19
            let acceleration = -stiffness * (position - target) - damping * velocity
            velocity += acceleration * dt
            position += velocity * dt
        }

        func isSettled(at target: CGFloat) -> Bool {
            abs(position - target) < 0.1 && abs(velocity) < 1
        }
    }
}
