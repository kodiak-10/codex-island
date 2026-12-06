import SwiftUI

enum IslandTheme: String, CaseIterable, Identifiable {
    case classic, christmas

    var id: Self { self }
    var name: String { self == .christmas ? "圣诞积雪" : "经典深色" }
    var accent: Color {
        self == .christmas ? Color(red: 0.87, green: 0.96, blue: 0.85)
                          : Color(red: 0.70, green: 0.63, blue: 1)
    }
    var surface: LinearGradient {
        let colors = self == .christmas
            ? [Color(red: 0.08, green: 0.17, blue: 0.16), Color(red: 0.032, green: 0.074, blue: 0.078)]
            : [Color(red: 0.075, green: 0.069, blue: 0.105), Color(red: 0.049, green: 0.045, blue: 0.070)]
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct SnowRim: View {
    let radius: CGFloat
    let attachesToNotch: Bool
    let cleared: Double

    var body: some View {
        Canvas { context, canvas in
            var context = context
            context.translateBy(x: 5, y: 5)
            let size = CGSize(width: canvas.width - 10, height: canvas.height - 10)
            let body = CGRect(origin: .zero, size: size)
            let bounds = body.insetBy(dx: 0.8, dy: 0.8)
            let rim = attachesToNotch ? lowerRim(in: bounds) : Path(roundedRect: bounds, cornerRadius: radius)
            let ice = Color(red: 0.69, green: 0.85, blue: 0.96)
            let freshSnow = Color(red: 0.96, green: 0.985, blue: 1)
            context.stroke(rim, with: .color(.white.opacity(0.14)), lineWidth: 1.3)
            if cleared < 1 {
                context.stroke(rim, with: .linearGradient(
                Gradient(colors: [freshSnow.opacity(0.88), ice.opacity(0.26), ice.opacity(0.62)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)), lineWidth: 1.6)
            }

            let snowStart = min(size.width + 5, size.width * cleared)
            guard cleared < 1 else { return }
            if cleared > 0 {
                context.clip(to: Path(CGRect(x: snowStart, y: -5, width: size.width + 5 - snowStart,
                                             height: size.height + 10)))
            }

            if !attachesToNotch {
                let top = bank(width: size.width, widthInset: radius * 0.66, depth: 4.1)
                context.fill(top, with: .linearGradient(Gradient(colors: [freshSnow, ice]),
                             startPoint: CGPoint(x: 0, y: -4), endPoint: CGPoint(x: 0, y: 6)))
                let left = dust(radius: radius)
                let right = left.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: size.width, ty: 0))
                context.fill(left, with: .color(freshSnow.opacity(0.9)))
                context.fill(right, with: .color(freshSnow.opacity(0.88)))
            } else {
                let lowerBank = bank(width: size.width, widthInset: radius, depth: 2.4)
                    .applying(CGAffineTransform(translationX: 0, y: size.height - 2.5))
                context.fill(lowerBank, with: .linearGradient(Gradient(colors: [freshSnow, ice]),
                             startPoint: CGPoint(x: 0, y: size.height - 5),
                             endPoint: CGPoint(x: 0, y: size.height + 2)))
            }

            let bottomSize = min(size.width * 0.25, 89)
            let bottom = bank(width: bottomSize, widthInset: 0, depth: 2)
                .applying(CGAffineTransform(translationX: size.width - radius - bottomSize,
                                            y: size.height - 1.6))
            context.fill(bottom, with: .color(ice.opacity(0.76)))
        }
        .padding(-5)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func lowerRim(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: 0))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
                    tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
                    tangent2End: CGPoint(x: rect.maxX, y: 0), radius: radius)
        path.addLine(to: CGPoint(x: rect.maxX, y: 0))
        return path
    }

    private func bank(width: CGFloat, widthInset: CGFloat, depth: CGFloat) -> Path {
        let right = width - widthInset
        let span = right - widthInset
        let count = max(4, Int(span / 24))
        let step = span / CGFloat(count)
        var path = Path()
        path.move(to: CGPoint(x: widthInset, y: 2))
        for index in 0..<count {
            let x = widthInset + CGFloat(index) * step
            let crest = -1.5 - CGFloat((index * 7 + 3) % 5) * 0.58
            path.addQuadCurve(to: CGPoint(x: x + step, y: 0.3),
                              control: CGPoint(x: x + step * 0.45, y: crest))
        }
        path.addQuadCurve(to: CGPoint(x: right - step * 0.55, y: 2),
                          control: CGPoint(x: right, y: 3.4))
        for index in (0..<(count - 1)).reversed() {
            let x = widthInset + CGFloat(index) * step
            let drop = depth * (0.55 + CGFloat((index * 3 + 1) % 7) * 0.19)
            path.addQuadCurve(to: CGPoint(x: x + step * 0.5, y: 2),
                              control: CGPoint(x: x + step, y: drop + 2))
        }
        path.addQuadCurve(to: CGPoint(x: widthInset, y: 2),
                          control: CGPoint(x: widthInset + step * 0.16, y: 4.5))
        path.closeSubpath()
        return path
    }

    private func dust(radius: CGFloat) -> Path {
        var path = Path()
        for (angle, width) in [(218.0, 1.1), (232.0, 1.7), (246.0, 2.0), (260.0, 1.1)] {
            let t = angle * Double.pi / 180
            let x = radius + (radius - 0.35) * cos(t)
            let y = radius + (radius - 0.35) * sin(t)
            path.addEllipse(in: CGRect(x: x - width / 2, y: y - width / 2, width: width, height: width))
        }
        return path
    }
}

struct IslandSnowfall: View {
    let moving: Bool
    let notchWidth: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !moving)) { timeline in
            Canvas { context, size in
                let time = moving ? timeline.date.timeIntervalSinceReferenceDate : 0
                let count = size.height > 100 ? 34 : 19
                let wing = max(0, (size.width - notchWidth) / 2)
                for index in 0..<count {
                    let fraction = Double((index * 73 + 13) % 101) / 101
                    let base = notchWidth > 0
                        ? (index.isMultiple(of: 2) ? 0 : size.width - wing) + wing * fraction
                        : size.width * fraction
                    let drift = sin(time * 0.82 + Double(index)) * Double(index % 4 + 2)
                    let speed = Double(8 + (index * 7) % 17)
                    let y = (Double(index * 43) + time * speed)
                        .truncatingRemainder(dividingBy: size.height + 12) - 6
                    let scale = 1 + Double(index % 5) * 0.43
                    let center = CGPoint(x: base + drift, y: y)
                    if index.isMultiple(of: 6) {
                        context.stroke(flake(at: center, radius: 1.8),
                                       with: .color(.white.opacity(0.56)), lineWidth: 0.55)
                    } else {
                        let dot = Path(ellipseIn: CGRect(x: center.x, y: center.y, width: scale, height: scale))
                        context.fill(dot, with: .color(.white.opacity(0.30 + Double(index % 4) * 0.08)))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func flake(at center: CGPoint, radius: CGFloat) -> Path {
        var path = Path()
        for axis in 0..<3 {
            let angle = Double(axis) * .pi / 3
            let x = cos(angle) * radius
            let y = sin(angle) * radius
            path.move(to: CGPoint(x: center.x - x, y: center.y - y))
            path.addLine(to: CGPoint(x: center.x + x, y: center.y + y))
        }
        return path
    }
}

struct SnowFrame {
    var cleared = 0.0
    var plow: Double?
    var plowOpacity = 1.0
    var ball: Double?
    var ballSize = 0.0
    var impact = 0.0
}

enum SnowWork: Hashable {
    case idle
    case running(since: Date)
    case finished(at: Date, from: Double)

    static let celebrationTime = 4.8

    var isFinished: Bool {
        if case .finished = self { return true }
        return false
    }

    func frame(at date: Date, moving: Bool) -> SnowFrame {
        switch self {
        case .idle:
            return SnowFrame()
        case .running(let since):
            guard moving else { return SnowFrame(cleared: 0.42, plow: 0.42) }
            let cycle = max(0, date.timeIntervalSince(since)).truncatingRemainder(dividingBy: 8.2)
            return SnowSweep.pass(elapsed: cycle, from: 0, drive: 5.2, recover: 2)
        case .finished(let at, let from):
            let time = moving ? max(0, date.timeIntervalSince(at)) : Self.celebrationTime
            return SnowSweep.pass(elapsed: time, from: from, drive: 2.85)
        }
    }
}

enum SnowSweep {
    static let idleDuration = 8.0
    private static let collisionTime = 0.62

    static func pass(elapsed: TimeInterval, from: Double, drive: Double,
                     recover: Double? = nil) -> SnowFrame {
        let time = max(0, elapsed)
        if time < drive {
            let progress = time / drive
            let front = from + (1 - from) * progress
            return SnowFrame(cleared: front, plow: front, ball: front,
                             ballSize: 5 + 11 * front)
        }

        let roll = min(1, (time - drive) / collisionTime)
        let impact = min(1, max(0, time - drive - collisionTime) / 0.34)
        let remaining = recover.map { max(0, 1 - max(0, time - drive - collisionTime - 0.34) / $0) } ?? 1
        let visible = max(0, 1 - (time - drive) / 0.58)
        return SnowFrame(cleared: remaining,
                         plow: visible > 0 ? 1 : nil,
                         plowOpacity: visible,
                         ball: impact < 1 ? 1 + roll : nil,
                         ballSize: 16 * (1 - impact),
                         impact: impact * remaining)
    }
}

struct WinterWorkRim: View {
    let radius: CGFloat
    let attachesToNotch: Bool
    let state: SnowWork
    let moving: Bool
    @State private var sweepEnded = false
    @State private var idleSweepStarted: Date?

    private var animate: Bool {
        moving && (state == .idle ? idleSweepStarted != nil : !sweepEnded)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !animate)) { context in
            let frame = animationFrame(at: context.date)
            SnowRim(radius: radius, attachesToNotch: attachesToNotch, cleared: frame.cleared)
                .overlay {
                    GeometryReader { geometry in
                        let width = geometry.size.width
                        let floor = geometry.size.height - 8
                        let obstacleX = width - (attachesToNotch ? 18 : 23)
                        let plowTravel = max(0, obstacleX - 58)
                        if let front = frame.plow {
                            WinterPlow()
                                .opacity(frame.plowOpacity)
                                .position(x: 16 + plowTravel * front, y: floor)
                        }
                        if let position = frame.ball {
                            let rolling = max(0, position - 1)
                            let driveX = 34 + plowTravel * min(1, position)
                            let x = driveX + (obstacleX - driveX - 4) * rolling
                            let lift = sin(.pi / 2 * rolling) * 12
                            WinterSnowball()
                                .frame(width: frame.ballSize, height: frame.ballSize)
                                .rotationEffect(.degrees(position * 2050))
                                .position(x: x, y: floor - lift)
                        }
                        Group {
                            if state.isFinished { WinterTrafficCone() } else { WinterIceCream() }
                        }
                        .rotationEffect(.degrees(frame.impact * 77), anchor: .bottom)
                        .offset(x: frame.impact * 5, y: frame.impact * 3)
                        .position(x: obstacleX, y: floor - 12)
                    }
                }
        }
        .task(id: moving ? state : nil) {
            sweepEnded = false
            idleSweepStarted = nil
            guard moving else { return }
            if state == .idle {
                do {
                    try await Task.sleep(for: .seconds(3))
                    while !Task.isCancelled {
                        idleSweepStarted = Date()
                        try await Task.sleep(for: .seconds(SnowSweep.idleDuration))
                        idleSweepStarted = nil
                        try await Task.sleep(for: .seconds(23))
                    }
                } catch {}
            } else if state.isFinished {
                try? await Task.sleep(for: .seconds(SnowWork.celebrationTime))
                if !Task.isCancelled { sweepEnded = true }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func animationFrame(at date: Date) -> SnowFrame {
        if state == .idle, moving, let start = idleSweepStarted {
            return SnowSweep.pass(elapsed: date.timeIntervalSince(start), from: 0, drive: 5.4, recover: 1.6)
        }
        return state.frame(at: date, moving: moving && !sweepEnded)
    }
}

struct WinterSnowball: View {
    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [.white, Color(red: 0.70, green: 0.84, blue: 0.95)],
                                 center: .topLeading, startRadius: 1, endRadius: 13))
            .overlay(alignment: .bottomTrailing) {
                Capsule().fill(.blue.opacity(0.15)).frame(width: 4, height: 1.4).padding(2)
            }
            .shadow(color: .white.opacity(0.32), radius: 1)
    }
}

struct WinterPlow: View {
    var body: some View {
        Canvas { context, _ in
            let gold = Color(red: 1, green: 0.74, blue: 0.22)
            let shadow = Color(red: 0.65, green: 0.34, blue: 0.10)
            let rubber = Color(red: 0.12, green: 0.14, blue: 0.16)
            context.fill(Path(roundedRect: CGRect(x: 2, y: 8, width: 21, height: 7), cornerRadius: 2),
                         with: .color(gold))
            context.fill(Path(roundedRect: CGRect(x: 7, y: 2, width: 10, height: 9), cornerRadius: 2),
                         with: .color(gold))
            context.fill(Path(roundedRect: CGRect(x: 9, y: 4, width: 6, height: 3.8), cornerRadius: 1),
                         with: .color(Color(red: 0.32, green: 0.63, blue: 0.72)))
            for x in [4.0, 16.0] {
                context.fill(Path(ellipseIn: CGRect(x: x, y: 12, width: 6, height: 6)), with: .color(rubber))
                context.fill(Path(ellipseIn: CGRect(x: x + 1.8, y: 13.8, width: 2.4, height: 2.4)),
                             with: .color(shadow))
            }
            var blade = Path()
            blade.move(to: CGPoint(x: 24, y: 10))
            blade.addLine(to: CGPoint(x: 29, y: 13))
            blade.addLine(to: CGPoint(x: 29, y: 16.5))
            blade.addLine(to: CGPoint(x: 23, y: 16.5))
            blade.closeSubpath()
            context.fill(blade, with: .color(gold))
            for (x, y) in [(29.0, 11.0), (31.0, 13.0), (30.0, 16.0)] {
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)),
                             with: .color(.white.opacity(0.8)))
            }
        }
        .frame(width: 33, height: 18)
    }
}

struct WinterTrafficCone: View {
    var body: some View {
        Canvas { context, _ in
            let orange = Color(red: 1, green: 0.49, blue: 0.24)
            var body = Path()
            body.move(to: CGPoint(x: 7, y: 3))
            body.addQuadCurve(to: CGPoint(x: 9, y: 3), control: CGPoint(x: 8, y: 1.2))
            body.addLine(to: CGPoint(x: 13, y: 16))
            body.addLine(to: CGPoint(x: 3, y: 16))
            body.closeSubpath()
            context.fill(body, with: .color(orange))
            var band = context
            band.clip(to: body)
            for y in [7.5, 12] {
                band.fill(Path(CGRect(x: 2, y: y, width: 12, height: 2.4)), with: .color(.white))
            }
            context.fill(Path(roundedRect: CGRect(x: 1, y: 15.5, width: 14, height: 3), cornerRadius: 1),
                         with: .color(orange))
        }
        .frame(width: 16, height: 20)
        .accessibilityHidden(true)
    }
}

struct WinterIceCream: View {
    var body: some View {
        Canvas { context, _ in
            let wafer = Color(red: 0.82, green: 0.54, blue: 0.33)
            var cone = Path()
            cone.move(to: CGPoint(x: 3, y: 9))
            cone.addLine(to: CGPoint(x: 13, y: 9))
            cone.addQuadCurve(to: CGPoint(x: 8, y: 19), control: CGPoint(x: 10, y: 19.5))
            cone.addQuadCurve(to: CGPoint(x: 3, y: 9), control: CGPoint(x: 6, y: 19.5))
            cone.closeSubpath()
            context.fill(cone, with: .color(wafer))
            var waffle = context
            waffle.clip(to: cone)
            var lines = Path()
            for x in [1.0, 5.0, 9.0] {
                lines.move(to: CGPoint(x: x, y: 10))
                lines.addLine(to: CGPoint(x: x + 8, y: 18))
                lines.move(to: CGPoint(x: x + 5, y: 10))
                lines.addLine(to: CGPoint(x: x - 2, y: 18))
            }
            waffle.stroke(lines, with: .color(.white.opacity(0.34)), lineWidth: 0.45)

            let scoop = Path(ellipseIn: CGRect(x: 2.5, y: 2.4, width: 11, height: 9))
            let frosting = Path(roundedRect: CGRect(x: 2, y: 7, width: 12, height: 4.6), cornerRadius: 2.2)
            let vanilla = Color(red: 1, green: 0.88, blue: 0.86)
            context.fill(scoop, with: .color(vanilla))
            context.fill(frosting, with: .color(vanilla))
            context.fill(Path(ellipseIn: CGRect(x: 7.4, y: 0.8, width: 2.5, height: 2.5)),
                         with: .color(Color(red: 0.95, green: 0.38, blue: 0.45)))
        }
        .frame(width: 16, height: 20)
        .accessibilityHidden(true)
    }
}

struct AnimatedSnowman: View {
    let work: SnowWork
    let busy: Bool
    let moving: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !moving)) { timeline in
            let date = timeline.date
            let time = date.timeIntervalSinceReferenceDate
            let cadence = busy ? 0.60 : 2.8
            let wave = sin(2 * .pi * time.truncatingRemainder(dividingBy: cadence) / cadence)
            let blink = time.truncatingRemainder(dividingBy: 4.6) < 0.14
            let jump = celebration(at: date)
            WinterSnowman(blinking: moving && blink)
                .rotationEffect(.degrees(moving ? (busy ? 9 : 4) * wave + 12 * jump : 0), anchor: .bottom)
                .offset(y: moving ? -1.4 - (busy ? 1.5 : 0.8) * wave - jump * 4 : 0)
                .overlay(alignment: .topTrailing) {
                    if moving && jump > 0 {
                        Image(systemName: "sparkle")
                            .font(.system(size: 7, weight: .bold))
                            .foregroundStyle(Color(red: 1, green: 0.87, blue: 0.54))
                            .opacity(jump)
                    }
                }
        }
        .accessibilityHidden(true)
    }

    private func celebration(at date: Date) -> Double {
        guard case .finished(let started, _) = work else { return 0 }
        let time = date.timeIntervalSince(started)
        guard (0..<1.1).contains(time) else { return 0 }
        return abs(sin(2 * .pi * time / 1.1)) * (1 - 0.45 * time / 1.1)
    }
}

struct WinterSnowman: View {
    var blinking = false

    var body: some View {
        Canvas { context, _ in
            let snow = Color(red: 0.92, green: 0.97, blue: 1)
            let red = Color(red: 0.84, green: 0.28, blue: 0.34)
            let coal = Color(red: 0.11, green: 0.23, blue: 0.26)
            context.fill(Path(ellipseIn: CGRect(x: 4, y: 11, width: 14, height: 10)), with: .color(snow))
            context.fill(Path(ellipseIn: CGRect(x: 6, y: 4, width: 10, height: 10)), with: .color(snow))
            context.fill(Path(roundedRect: CGRect(x: 6.5, y: 11.8, width: 9.5, height: 2.6),
                              cornerRadius: 1.2), with: .color(red))
            context.fill(Path(roundedRect: CGRect(x: 13, y: 13, width: 2.5, height: 4.5),
                              cornerRadius: 1), with: .color(red))
            context.fill(Path(roundedRect: CGRect(x: 5, y: 4.5, width: 12, height: 2),
                              cornerRadius: 0.8), with: .color(coal))
            context.fill(Path(roundedRect: CGRect(x: 7.5, y: 1.5, width: 7, height: 4),
                              cornerRadius: 1), with: .color(coal))
            for x in [8.5, 12.0] {
                context.fill(Path(ellipseIn: CGRect(x: x, y: blinking ? 8.5 : 8,
                                                  width: 1.3, height: blinking ? 0.4 : 1.3)),
                             with: .color(coal))
            }
            var nose = Path()
            nose.move(to: CGPoint(x: 10.4, y: 9.7))
            nose.addLine(to: CGPoint(x: 14, y: 10.2))
            nose.addLine(to: CGPoint(x: 10.4, y: 11))
            nose.closeSubpath()
            context.fill(nose, with: .color(.orange))
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }
}
