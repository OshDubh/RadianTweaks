// The buttons for a capture, and the short messages.
import SwiftUI

struct CaptureActions {
    let undo, redo, retake, share, save, copy, close: () -> Void
}

struct CaptureBar: View {
    let markup: Markup
    let isNarrow: Bool
    let actions: CaptureActions
    let penMoved: (CGFloat) -> Void
    @Namespace private var highlight

    var body: some View {
        let layout = isNarrow ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        GlassEffectContainer(spacing: 0) {
            layout {
                group { tools }
                group { results }
            }
        }
        .fixedSize()
        .coordinateSpace(.named("bar"))
        .animation(Motion.animation, value: markup.tool)
    }

    private func group(@ViewBuilder _ buttons: () -> some View) -> some View {
        HStack(spacing: 2, content: buttons)
            .padding(4)
            .glassEffect(.regular.interactive(), in: .capsule)
    }

    @ViewBuilder private var tools: some View {
        ForEach(MarkTool.allCases, id: \.self) { tool in
            let isFilled = markup.filled.contains(tool)
            CaptureButton(name: isFilled ? "Filled \(tool.rawValue)" : tool.rawValue, key: (isFilled ? "⇧" : "") + tool.key.uppercased(), symbol: isFilled ? tool.symbol + ".fill" : tool.symbol, isOn: markup.tool == tool) { markup.press(tool) }
                // Like the one behind Radian's selected tab.
                .background { if markup.tool == tool { Capsule().fill(.primary.opacity(0.24)).matchedGeometryEffect(id: "tool", in: highlight) } }
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("bar")).midX } action: { if tool == .pen { penMoved($0) } }
        }
        divider
        ForEach(Mark.colors.indices, id: \.self) { index in
            let isOn = markup.color == index
            Button { markup.use(color: index) } label: {
                Circle()
                    .fill(Color(nsColor: Mark.colors[index].color))
                    .strokeBorder(.primary.opacity(0.25), lineWidth: 0.5)
                    .frame(width: 14, height: 14)
                    .padding(3)
                    .overlay { if isOn { Circle().strokeBorder(.primary, lineWidth: 1.5) } }
                    .frame(width: 22, height: 28)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help(Mark.colors[index].name)
            .accessibilityLabel(Mark.colors[index].name)
            .accessibilityAddTraits(isOn ? .isSelected : [])
        }
        divider
        CaptureButton(name: "Undo", symbol: "arrow.uturn.backward", action: actions.undo).disabled(!markup.canUndo)
        CaptureButton(name: "Redo", symbol: "arrow.uturn.forward", action: actions.redo).disabled(!markup.canRedo)
    }

    @ViewBuilder private var results: some View {
        CaptureButton(name: "Retake", symbol: "camera.viewfinder", action: actions.retake)
        CaptureButton(name: "Share", symbol: "square.and.arrow.up", action: actions.share)
        CaptureButton(name: "Save to Downloads", symbol: "square.and.arrow.down", action: actions.save)
        CaptureButton(name: "Copy", symbol: "doc.on.doc", action: actions.copy)
        divider
        CaptureButton(name: "Close", symbol: "xmark", action: actions.close)
    }

    private var divider: some View { Divider().frame(height: 16).padding(.horizontal, 4) }
}

/// Like the pens on iOS, each shown as thick as it draws.
struct PenWidths: View {
    let markup: Markup
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Mark.widths.indices, id: \.self) { index in
                let (name, width) = Mark.widths[index], isOn = markup.width == index
                Button { markup.use(width: index) } label: {
                    Path { path in
                        path.move(to: CGPoint(x: 11, y: 21))
                        path.addLine(to: CGPoint(x: 21, y: 11))
                    }
                    .stroke(.primary, style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .frame(width: 32, height: 32)
                    .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .background { if isOn { Circle().fill(.primary.opacity(0.24)).matchedGeometryEffect(id: "width", in: highlight) } }
                .help(name)
                .accessibilityLabel(name)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(4)
        .glassEffect(.regular.interactive(), in: .capsule)
        .fixedSize()
        .animation(Motion.animation, value: markup.width)
    }
}

private struct CaptureButton: View {
    let name: String
    var key: String?
    let symbol: String
    var isOn = false
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .opacity(isEnabled ? 1 : 0.3)
                .frame(width: 28, height: 28)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(key.map { "\(name) (\($0))" } ?? name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct CaptureNote: View {
    let text: String
    var symbol: String?

    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol) }
            Text(text)
        }
        .font(.system(size: 13, weight: .medium))
        .padding(.horizontal, 14)
        .frame(height: 34)
        .glassEffect(.regular, in: .capsule)
        .fixedSize()
    }
}
