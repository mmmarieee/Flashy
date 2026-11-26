import SwiftUI
import Observation

// The little black message at the bottom ("Card added").
@Observable @MainActor
final class Toaster {
    private(set) var message: String?
    private(set) var key = 0
    private var hide: Task<Void, Never>?

    func show(_ text: String) {
        key += 1
        message = text
        hide?.cancel()
        let k = key
        hide = Task {
            try? await Task.sleep(for: .seconds(2.2))
            if !Task.isCancelled, key == k { message = nil }
        }
    }
}

struct ToastView: View {
    @Environment(Toaster.self) private var toaster

    var body: some View {
        ZStack {
            if let msg = toaster.message {
                Text(msg)
                    .font(.label)
                    .foregroundStyle(Palette.onDark)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(LinearGradient(colors: [Color(hex: 0x171717), .black], startPoint: .top, endPoint: .bottom), in: Capsule())
                    .shadow(color: .black.opacity(0.15), radius: 5, y: 1)
                    .padding(.horizontal, 24)
                    .id(toaster.key)
                    // in: rises 8pt as it fades in, slowing at the end; out: quicker, speeding up
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 8)).animation(.easeOut(duration: 0.2)),
                        removal: .opacity.combined(with: .offset(y: 4)).animation(.easeIn(duration: 0.15))))
            }
        }
        .padding(.bottom, 96)
        .allowsHitTesting(false)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

// Rubbery letters: one after another each squashes flat and wide against the line, springs up tall
// and thin, then settles, scaled from its foot. Plays once. Words wrap whole. Still with Reduce Motion.
struct StretchText: View {
    var text: String
    var delay: Double = 0.3
    var stagger: Double = 0.04

    var body: some View {
        let words = text.split(separator: " ").map(String.init)
        let starts = words.indices.map { i in words[..<i].reduce(0) { $0 + $1.count } }
        FlowLayout(alignment: .center, spacing: 9, lineSpacing: 2) {
            ForEach(words.indices, id: \.self) { w in
                HStack(spacing: 0) {
                    ForEach(Array(words[w].enumerated()), id: \.offset) { i, ch in
                        StretchLetter(char: String(ch), delay: delay + Double(starts[w] + i) * stagger)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

private struct StretchLetter: View {
    var char: String
    var delay: Double
    @State private var play = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(char)
            .keyframeAnimator(initialValue: CGSize(width: 1, height: 1), trigger: play) { view, s in
                view.scaleEffect(x: s.width, y: s.height, anchor: .bottom)
            } keyframes: { _ in
                LinearKeyframe(CGSize(width: 1, height: 1), duration: delay)
                CubicKeyframe(CGSize(width: 1.32, height: 0.75), duration: 0.162)
                CubicKeyframe(CGSize(width: 0.86, height: 1.18), duration: 0.243)
                CubicKeyframe(CGSize(width: 1.07, height: 0.94), duration: 0.189)
                CubicKeyframe(CGSize(width: 0.98, height: 1.02), duration: 0.162)
                CubicKeyframe(CGSize(width: 1, height: 1), duration: 0.144)
            }
            .onAppear { if !reduceMotion { play = true } }
    }
}

// Lays views out in lines, wrapping when a line is full.
struct FlowLayout: Layout {
    var alignment: HorizontalAlignment = .leading
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = arrange(width: proposal.width ?? .infinity, subviews)
        let height = lines.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(0, lines.count - 1))
        let width = proposal.width ?? lines.map(\.width).max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in arrange(width: bounds.width, subviews) {
            var x: CGFloat
            switch alignment {
            case .center: x = bounds.minX + (bounds.width - line.width) / 2
            case .trailing: x = bounds.maxX - line.width
            default: x = bounds.minX
            }
            for i in line.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (line.height - size.height)), proposal: .unspecified)
                x += size.width + spacing
            }
            y += line.height + lineSpacing
        }
    }

    private struct Line { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }
    private func arrange(width: CGFloat, _ subviews: Subviews) -> [Line] {
        var lines: [Line] = [Line()]
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let extra = lines[lines.count - 1].items.isEmpty ? size.width : size.width + spacing
            if lines[lines.count - 1].width + extra > width, !lines[lines.count - 1].items.isEmpty {
                lines.append(Line())
            }
            let gap = lines[lines.count - 1].items.isEmpty ? 0 : spacing
            lines[lines.count - 1].items.append(i)
            lines[lines.count - 1].width += size.width + gap
            lines[lines.count - 1].height = max(lines[lines.count - 1].height, size.height)
        }
        return lines
    }
}
