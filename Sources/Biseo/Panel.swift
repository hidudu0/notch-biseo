import AppKit
import SwiftUI

extension NSScreen {
    /// 하드웨어 노치 자리. 노치가 없으면 nil.
    var notchRect: NSRect? {
        guard safeAreaInsets.top > 0, let l = auxiliaryTopLeftArea, let r = auxiliaryTopRightArea else { return nil }
        return NSRect(x: frame.minX + l.width, y: frame.maxY - safeAreaInsets.top,
                      width: frame.width - l.width - r.width, height: safeAreaInsets.top)
    }
}

/// 화면 맨 위 가운데에 붙는 투명 창. 패널 모양은 SwiftUI가 그린다.
/// 패널이 접혔을 때 크기 = 그 화면의 노치 크기 (노치 없으면 폭 180, 높이 0).
final class PanelLayout: ObservableObject {
    @Published var notch = CGSize(width: 180, height: 0)
}

final class NotchPanel: NSPanel {
    let layout = PanelLayout()

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(model: Assistant) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 2)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        // 화면 구성은 한 번만 만든다. 다시 만들면 내려오는 애니메이션이 사라진다.
        let host = NSHostingView(rootView: PanelView(model: model, layout: layout))
        host.sizingOptions = []
        contentView = host
    }

    /// 마우스가 있는 화면 맨 위에 맞춘다. 폭 40%, 최대 높이 60%.
    func placeOnMouseScreen() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main else { return }
        let f = screen.frame
        let width = (f.width * 0.4).rounded()
        let height = (f.height * 0.6).rounded()
        setFrame(NSRect(x: f.midX - width / 2, y: f.maxY - height, width: width, height: height), display: false)
        layout.notch = screen.notchRect?.size ?? CGSize(width: 180, height: 0)
    }
}

/// 위 모서리는 화면에 붙어 바깥으로 벌어지고, 아래 모서리는 크게 둥글다.
struct NotchShape: Shape {
    var flare: CGFloat = 10
    var radius: CGFloat = 24

    func path(in r: CGRect) -> Path {
        // 접힌(노치 크기) 상태에서도 모서리가 뒤집히지 않게 줄인다.
        let radius = max(0, min(radius, r.height - flare, (r.width - 2 * flare) / 2))
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + flare, y: r.minY + flare), control: CGPoint(x: r.minX + flare, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + flare, y: r.maxY - radius))
        p.addQuadCurve(to: CGPoint(x: r.minX + flare + radius, y: r.maxY), control: CGPoint(x: r.minX + flare, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - flare - radius, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - flare, y: r.maxY - radius), control: CGPoint(x: r.maxX - flare, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - flare, y: r.minY + flare))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - flare, y: r.minY))
        p.closeSubpath()
        return p
    }
}

struct PanelView: View {
    @ObservedObject var model: Assistant
    @ObservedObject var layout: PanelLayout
    @FocusState private var focused: Bool

    private let spring = Animation.spring(response: 0.38, dampingFraction: 0.86)
    private let flare: CGFloat = 10

    var body: some View {
        // 창 크기 = 화면 폭 40% × 높이 60% (NotchPanel.placeOnMouseScreen).
        // 검은 모양은 노치 크기에서 시작해 늘어나고, 글자는 다 늘어난 뒤 나타난다.
        GeometryReader { geo in
            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    if model.visible {
                        content(maxHeight: geo.size.height)
                            .padding(.leading, 28).padding(.trailing, 28)
                            .padding(.bottom, 16)
                            .transition(.asymmetric(
                                insertion: .opacity.animation(.easeOut(duration: 0.18).delay(0.12)),
                                removal: .opacity.animation(.easeIn(duration: 0.08))))
                    }
                }
                .frame(width: shapeWidth(full: geo.size.width), alignment: .leading)
                .frame(minHeight: model.visible ? 0 : layout.notch.height, alignment: .top)
                .background(NotchShape(flare: flare).fill(Color.black))
                Spacer(minLength: 0)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .animation(spring, value: model.visible)
        .animation(spring, value: model.listening)
        .animation(spring, value: model.working)
        .animation(.easeOut(duration: 0.15), value: model.answer)
        .environment(\.colorScheme, .dark)
        .onChange(of: model.focusToken) { _, _ in focused = true }
    }

    private func shapeWidth(full: CGFloat) -> CGFloat {
        guard model.visible else { return layout.notch.width + 2 * flare }
        return model.listening ? min(340, full) : full
    }

    private func content(maxHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            notchRow

            // 여기부터 노치 아래. 긴 글도 노치에 가리지 않는다.
            if model.listening {
                Text(model.heard.isEmpty ? "듣는 중…" : model.heard)
                    .lineLimit(2)
                    .foregroundStyle(.white)
            } else if model.working {
                Text(model.progress).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
            }

            if !model.question.isEmpty && !model.listening {
                Text(model.question)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            }

            if !model.answer.isEmpty && !model.listening {
                answerView(maxHeight: maxHeight)
            }

            if let error = model.error {
                Text(error).font(.callout).foregroundStyle(.orange)
            }

            if !model.listening && !model.working {
                TextField(model.question.isEmpty ? "무엇이든 물어보세요" : "이어서 물어보기", text: $model.draft, axis: .vertical)
                    .lineLimit(1...4)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .foregroundStyle(.white)
                    .focused($focused)
                    .onSubmit { model.send(model.draft) }
                Text("⌥ Space 누른 채 말하기 · Enter 보내기 · Esc 닫기")
                    .font(.caption2).foregroundStyle(.white.opacity(0.4))
            }
        }
        .font(.body)
    }

    /// 노치와 같은 높이의 맨 윗줄. 노치 왼쪽에 상태(파형·돌아가는 표시), 오른쪽에 정지 버튼만 둔다.
    private var notchRow: some View {
        HStack(spacing: 0) {
            Group {
                if model.listening { Waveform(level: model.level) }
                else if model.working { ProgressView().controlSize(.small) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: layout.notch.width) // 노치 자리 (패널 가운데)
            Group {
                if model.working {
                    Button { model.stopWork() } label: { Image(systemName: "stop.circle.fill").font(.title3) }
                        .buttonStyle(.plain).foregroundStyle(.white.opacity(0.8)).help("멈추기")
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: max(layout.notch.height, 24)) // 노치 없는 화면에서도 줄은 남긴다
    }

    private func answerView(maxHeight: CGFloat) -> some View {
        let text = Text(markdown(model.answer))
            .foregroundStyle(.white)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        // 짧은 답은 글 높이만큼만, 긴 답은 최대 높이에서 스크롤. (ViewThatFits는 남는 높이를 다 차지해서 안 쓴다)
        return ScrollView { text }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: max(120, maxHeight - 210))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}

/// 소리 크기에 반응하는 흰 막대 5개.
struct Waveform: View {
    let level: Float
    private let weights: [CGFloat] = [0.5, 0.8, 1, 0.75, 0.45]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(weights.indices, id: \.self) { i in
                Capsule()
                    .fill(Color.white)
                    .frame(width: 3, height: 4 + 16 * CGFloat(level) * weights[i])
            }
        }
        .frame(height: 20)
        .animation(.easeOut(duration: 0.08), value: level)
    }
}

/// 맥북 노치 위에 겹치는 보이지 않는 클릭 영역.
/// 노치가 없는 화면에서는 만들지 않는다.
final class NotchTrigger: NSPanel {
    var onClick: () -> Void = {}

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3) // 패널(+2) 위: 열린 뒤에도 노치 클릭으로 닫힌다
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = ClickView()
        view.onClick = { [weak self] in self?.onClick() }
        contentView = view
    }

    func placeOnNotch() {
        guard let rect = NSScreen.screens.lazy.compactMap(\.notchRect).first else { return orderOut(nil) }
        setFrame(rect, display: true)
        orderFrontRegardless()
    }

    private final class ClickView: NSView {
        var onClick: () -> Void = {}
        // 거의 투명하게 칠한다. 완전히 투명하면 클릭이 아래로 빠지고, 검게 칠하면 노치 둥근 모서리 옆이 각져 보인다.
        override func draw(_ dirtyRect: NSRect) {
            NSColor.black.withAlphaComponent(0.01).setFill()
            bounds.fill()
        }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { onClick() }
    }
}
