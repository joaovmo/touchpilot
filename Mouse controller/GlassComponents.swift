import SwiftUI

/// A rounded Liquid Glass card with an optional title.
struct GlassCard<Content: View>: View {
    var title: String?
    var systemImage: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                Label {
                    Text(title)
                } icon: {
                    if let systemImage {
                        Image(systemName: systemImage)
                    }
                }
                .font(.headline)
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassBackground(cornerRadius: 22)
    }
}

extension View {
    /// Draws Liquid Glass behind the content instead of applying it to the content itself.
    /// `glassEffect` captures the view it modifies to render it into the glass, which stops
    /// buttons and switches inside it from receiving clicks; a background layer keeps them interactive.
    func glassBackground(_ glass: Glass = .regular, cornerRadius: CGFloat) -> some View {
        background {
            Color.clear
                .glassEffect(glass, in: .rect(cornerRadius: cornerRadius))
                .allowsHitTesting(false)
        }
    }
}

/// Soft, colorful backdrop that gives the glass something to refract.
struct GlassBackdrop: View {
    var body: some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: [
                [0, 0], [0.5, 0], [1, 0],
                [0, 0.5], [0.6, 0.45], [1, 0.5],
                [0, 1], [0.5, 1], [1, 1],
            ],
            colors: [
                .indigo, .blue, .cyan,
                .purple, .blue.opacity(0.8), .teal,
                .pink.opacity(0.8), .indigo, .blue,
            ]
        )
        .opacity(0.55)
        .ignoresSafeArea()
    }
}

/// A row with a title (and optional subtitle) on the left and a switch on the right.
struct SwitchRow: View {
    let title: String
    var subtitle: String?
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }
}

/// A circular badge showing a finger count.
struct FingerBadge: View {
    let fingers: Int
    var tint: Color = .accentColor

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "hand.tap.fill")
            Text("\(fingers)")
                .monospacedDigit()
        }
        .font(.callout.weight(.semibold))
        .frame(width: 52, height: 34)
        .glassEffect(.regular.tint(tint.opacity(0.35)), in: .capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(fingers) \(fingers == 1 ? "dedo" : "dedos")")
    }
}

/// A small colored status line with an icon.
struct StatusPill: View {
    let text: String
    let systemImage: String
    let color: Color

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.callout.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .glassEffect(.regular.tint(color.opacity(0.2)), in: .capsule)
    }
}

/// Live view of the Magic Mouse surface, drawing a dot for each finger.
struct TouchSurfaceView: View {
    let controller: MouseController

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                Capsule()
                    .fill(.white.opacity(0.08))
                    .strokeBorder(.white.opacity(0.35), lineWidth: 1)
                ForEach(Array(controller.liveTouches.enumerated()), id: \.offset) { _, point in
                    Circle()
                        .fill(.white.opacity(0.9))
                        .frame(width: 22, height: 22)
                        .shadow(color: .cyan, radius: 8)
                        .position(x: point.x * size.width, y: (1 - point.y) * size.height)
                }
            }
            .animation(.easeOut(duration: 0.08), value: controller.liveTouches)
        }
        .aspectRatio(0.56, contentMode: .fit)
        .onAppear { controller.observeTouches(true) }
        .onDisappear { controller.observeTouches(false) }
        .accessibilityElement()
        .accessibilityLabel("Superfície do Magic Mouse")
        .accessibilityValue("\(controller.liveTouches.count) dedos tocando")
    }
}

/// Shows the most recent recognized gesture.
struct LastGestureView: View {
    let gesture: RecognizedGesture?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: gesture?.action.systemImage ?? "hand.tap")
                .font(.title2)
                .frame(width: 44, height: 44)
                .glassEffect(.regular.tint(.accentColor.opacity(gesture == nil ? 0 : 0.35)), in: .circle)
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 2) {
                if let gesture {
                    Text(gesture.action.title)
                        .font(.headline)
                    Text("\(gesture.fingers) \(gesture.fingers == 1 ? "dedo" : "dedos") · \(gesture.date, style: .relative) atrás")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Nenhum toque ainda")
                        .font(.headline)
                    Text("Toque no mouse para testar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .animation(.snappy, value: gesture)
    }
}
