import SwiftUI
import DailyReadingCore
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

public struct ThemePalette: Sendable {
    public let canvasBackground: Color
    public let elevatedCard: Color
    public let subtleSurface: Color
    public let borderHairline: Color
    public let primaryInk: Color
    public let secondaryInk: Color
    public let mutedInk: Color
    public let accent: Color
    public let accentSoftFill: Color
    public let success: Color
    public let warning: Color

    public static func resolve(for theme: ReaderTheme) -> ThemePalette {
        switch theme {
        case .paper:
            return ThemePalette(
                canvasBackground: Color(red: 0.980, green: 0.973, blue: 0.953),
                elevatedCard: Color(red: 1.000, green: 0.998, blue: 0.992),
                subtleSurface: Color(red: 0.949, green: 0.937, blue: 0.910),
                borderHairline: Color(red: 0.867, green: 0.847, blue: 0.808),
                primaryInk: Color(red: 0.110, green: 0.102, blue: 0.090),
                secondaryInk: Color(red: 0.361, green: 0.337, blue: 0.306),
                mutedInk: Color(red: 0.525, green: 0.498, blue: 0.459),
                accent: Color(red: 0.486, green: 0.176, blue: 0.149),
                accentSoftFill: Color(red: 0.486, green: 0.176, blue: 0.149).opacity(0.10),
                success: Color(red: 0.145, green: 0.455, blue: 0.282),
                warning: Color(red: 0.725, green: 0.435, blue: 0.110)
            )
        case .sepia:
            return ThemePalette(
                canvasBackground: Color(red: 0.953, green: 0.914, blue: 0.843),
                elevatedCard: Color(red: 0.980, green: 0.949, blue: 0.894),
                subtleSurface: Color(red: 0.914, green: 0.867, blue: 0.784),
                borderHairline: Color(red: 0.824, green: 0.765, blue: 0.671),
                primaryInk: Color(red: 0.169, green: 0.129, blue: 0.094),
                secondaryInk: Color(red: 0.412, green: 0.345, blue: 0.275),
                mutedInk: Color(red: 0.553, green: 0.478, blue: 0.396),
                accent: Color(red: 0.541, green: 0.231, blue: 0.133),
                accentSoftFill: Color(red: 0.541, green: 0.231, blue: 0.133).opacity(0.12),
                success: Color(red: 0.165, green: 0.439, blue: 0.259),
                warning: Color(red: 0.690, green: 0.396, blue: 0.086)
            )
        case .dark:
            return ThemePalette(
                canvasBackground: Color(red: 0.086, green: 0.086, blue: 0.098),
                elevatedCard: Color(red: 0.129, green: 0.129, blue: 0.149),
                subtleSurface: Color(red: 0.173, green: 0.173, blue: 0.196),
                borderHairline: Color(red: 0.247, green: 0.247, blue: 0.278),
                primaryInk: Color(red: 0.929, green: 0.914, blue: 0.878),
                secondaryInk: Color(red: 0.698, green: 0.678, blue: 0.639),
                mutedInk: Color(red: 0.514, green: 0.498, blue: 0.467),
                accent: Color(red: 0.831, green: 0.608, blue: 0.416),
                accentSoftFill: Color(red: 0.831, green: 0.608, blue: 0.416).opacity(0.16),
                success: Color(red: 0.337, green: 0.725, blue: 0.486),
                warning: Color(red: 0.898, green: 0.659, blue: 0.282)
            )
        }
    }

    public func preferredColorScheme(for theme: ReaderTheme) -> ColorScheme {
        theme == .dark ? .dark : .light
    }
}

private struct UIFontScaleEnvironmentKey: EnvironmentKey {
    static let defaultValue: Double = 1.0
}

public extension EnvironmentValues {
    var uiFontScale: Double {
        get { self[UIFontScaleEnvironmentKey.self] }
        set { self[UIFontScaleEnvironmentKey.self] = newValue }
    }
}

public enum LiteraryTypography {
    @MainActor public static var globalScale: Double = 1.0

    public static func passageFont(family: ReaderFontFamily, size: Double, italic: Bool = false) -> Font {
        let base: Font
        switch family {
        case .newYork:
            base = .system(size: size, weight: .regular, design: .serif)
        case .georgia:
            base = .custom("Georgia", size: size)
        case .palatino:
            base = .custom("Palatino", size: size)
        case .baskerville:
            base = .custom("Baskerville", size: size)
        case .charter:
            base = .custom("Charter", size: size)
        case .sfRounded:
            base = .system(size: size, weight: .regular, design: .rounded)
        case .avenirNext:
            base = .custom("Avenir Next", size: size)
        case .optima:
            base = .custom("Optima", size: size)
        case .gillSans:
            base = .custom("Gill Sans", size: size)
        case .systemSans:
            base = .system(size: size, weight: .regular, design: .default)
        }
        return italic ? base.italic() : base
    }

    public static func uiFont(
        _ baseSize: Double,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        scale: Double
    ) -> Font {
        let resolved = max(9.0, (baseSize * scale * 2.0).rounded() / 2.0)
        return .system(size: resolved, weight: weight, design: design)
    }

    public static func scaled(_ value: CGFloat, by scale: Double) -> CGFloat {
        (value * CGFloat(scale)).rounded()
    }

    @MainActor
    public static func displayTitleFont(size: Double = 28) -> Font {
        .system(size: size * globalScale, weight: .semibold, design: .serif)
    }

    @MainActor
    public static func sectionHeadingFont(size: Double = 19) -> Font {
        .system(size: size * globalScale, weight: .semibold, design: .serif)
    }
}

public enum ClipboardHelper {
    public static func copyText(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #elseif canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
    }

    public static func readText() -> String? {
        #if os(macOS)
        return NSPasteboard.general.string(forType: .string)
        #elseif canImport(UIKit)
        return UIPasteboard.general.string
        #else
        return nil
        #endif
    }
}

public extension View {
    @ViewBuilder
    func inlineNavigationBarIfIOS() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    func literaryCard(palette: ThemePalette, cornerRadius: CGFloat = 14) -> some View {
        self
            .background(palette.elevatedCard)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(palette.borderHairline, lineWidth: 1)
            )
    }
}

#if os(macOS)
public struct MacWindowChromeAccessor: NSViewRepresentable {
    public let backgroundColor: Color

    public init(backgroundColor: Color) {
        self.backgroundColor = backgroundColor
    }

    public func makeNSView(context: Context) -> ChromeView {
        let view = ChromeView()
        view.desiredBackground = NSColor(backgroundColor)
        return view
    }

    public func updateNSView(_ nsView: ChromeView, context: Context) {
        nsView.desiredBackground = NSColor(backgroundColor)
        nsView.applyWindowStyle()
    }

    public final class ChromeView: NSView {
        var desiredBackground: NSColor?

        public override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            applyWindowStyle()
        }

        func applyWindowStyle() {
            guard let window else { return }
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            if !window.styleMask.contains(.fullSizeContentView) {
                window.styleMask.insert(.fullSizeContentView)
            }
            window.toolbar = nil
            window.isMovableByWindowBackground = false
            if let desiredBackground {
                window.backgroundColor = desiredBackground
            }
        }
    }
}

public struct MacWindowDragStrip: NSViewRepresentable {
    public init() {}

    public func makeNSView(context: Context) -> DragStripView {
        DragStripView()
    }

    public func updateNSView(_ nsView: DragStripView, context: Context) {}

    public final class DragStripView: NSView {
        public override var mouseDownCanMoveWindow: Bool { true }
    }
}
#endif

public struct ResizableSplitDivider: View {
    @Binding public var width: CGFloat
    public let minWidth: CGFloat
    public let maxWidth: CGFloat
    public let defaultWidth: CGFloat
    public let growsFromTrailingEdge: Bool
    public let palette: ThemePalette

    @State private var dragStartWidth: CGFloat? = nil
    @State private var isHovering: Bool = false
    @State private var isDragging: Bool = false
    #if os(macOS)
    @State private var cursorPushed: Bool = false
    #endif

    public init(
        width: Binding<CGFloat>,
        minWidth: CGFloat,
        maxWidth: CGFloat,
        defaultWidth: CGFloat,
        growsFromTrailingEdge: Bool,
        palette: ThemePalette
    ) {
        self._width = width
        self.minWidth = minWidth
        self.maxWidth = maxWidth
        self.defaultWidth = defaultWidth
        self.growsFromTrailingEdge = growsFromTrailingEdge
        self.palette = palette
    }

    public var body: some View {
        ZStack {
            Rectangle()
                .fill(
                    (isHovering || isDragging)
                        ? palette.accent.opacity(0.65)
                        : palette.borderHairline.opacity(0.9)
                )
                .frame(width: (isHovering || isDragging) ? 2 : 1)

            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(
                    (isHovering || isDragging)
                        ? palette.accent
                        : palette.mutedInk.opacity(0.45)
                )
                .frame(width: 3, height: (isHovering || isDragging) ? 38 : 26)
                .opacity((isHovering || isDragging) ? 0.95 : 0.45)
        }
        .frame(width: 8)
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.12)) {
                isHovering = hovering
            }
            #if os(macOS)
            if hovering && !cursorPushed {
                NSCursor.resizeLeftRight.push()
                cursorPushed = true
            } else if !hovering && cursorPushed {
                NSCursor.pop()
                cursorPushed = false
            }
            #endif
        }
        .onDisappear {
            #if os(macOS)
            if cursorPushed {
                NSCursor.pop()
                cursorPushed = false
            }
            #endif
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    if dragStartWidth == nil {
                        dragStartWidth = width
                    }
                    isDragging = true
                    let base = dragStartWidth ?? width
                    let delta = growsFromTrailingEdge ? -value.translation.width : value.translation.width
                    width = min(maxWidth, max(minWidth, (base + delta).rounded()))
                }
                .onEnded { _ in
                    dragStartWidth = nil
                    isDragging = false
                }
        )
        .onTapGesture(count: 2) {
            withAnimation(.easeInOut(duration: 0.18)) {
                width = min(maxWidth, max(minWidth, defaultWidth))
            }
        }
        .help("Drag to resize panel width (double-click to reset)")
    }
}
