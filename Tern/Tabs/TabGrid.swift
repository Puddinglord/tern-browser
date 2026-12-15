import SwiftUI

/// Every flock at once in columns, where there's room: on iPad, and on iPhone Duo's inner screen with one
/// on each side of the fold.
struct TabGrid: View {
    let layout: WindowLayout

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state

    var body: some View {
        let area = layout.columnsFrame
        let gutter: CGFloat = 28
        let columns = layout.tabColumns
        let width = (area.width - gutter * CGFloat(columns + 1)) / CGFloat(columns)
        let size = CGSize(width: width, height: width * min(layout.pageFrame.height / layout.pageFrame.width, 1.1))

        ZStack(alignment: .topLeading) {
            Color(.secondarySystemBackground)
                .onTapGesture { if let tab = store.selected { state.deck.choose(tab, layout) } }
                .accessibilityHidden(true)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(width), spacing: gutter), count: columns), spacing: 22) {
                    ForEach(store.groups) { group in
                        Section {
                            ForEach(group.tabs) { card($0, size: size) }
                        } header: {
                            // With nothing grouped, a heading would only take up space.
                            if store.groups.count > 1 || group.flock != nil || group.tabs.count >= FlockSorter.minimumTabs {
                                FlockHeader(group: group)
                                    .padding(.horizontal, gutter)
                                    .acceptsTabs { store.move($0, to: group.flock) }
                            }
                        }
                    }
                }
                .padding(.top, 20)
                .padding(.bottom, layout.rail == nil ? WindowLayout.barThickness + 28 : 20)
                .frame(minHeight: layout.size.height - layout.insets.top - layout.insets.bottom,
                       alignment: layout.rail == nil ? .top : .bottom)
            }
            .defaultScrollAnchor(.bottom)
            .scrollIndicators(.hidden)
            .frame(width: area.width, height: layout.size.height)
            .offset(x: area.minX)
        }
    }

    private func card(_ tab: Tab, size: CGSize) -> some View {
        TabCard(tab: tab, size: size, closeAxis: .horizontal) {
            state.deck.choose(tab, layout)
        } onClose: {
            state.deck.close([tab], layout)
        } onFrame: { frame in
            state.deck.cardFrames[tab.id] = frame
        }
        .draggable(tab.id.uuidString)
        .opacity(state.deck.hero?.tabID == tab.id ? 0 : 1)
        .transition(.asymmetric(insertion: .opacity, removal: .identity))
    }
}

struct TabCard: View {
    static let cornerRadius: CGFloat = 26

    let tab: Tab
    let size: CGSize
    /// The direction that flicks the card away: up in the stack, left in the grid.
    let closeAxis: Axis
    var headerOpacity: CGFloat = 1
    /// The part of the header that other cards don't cover. Only the site icon shows when it's narrow.
    var headerWidth: CGFloat?
    var showsClose = true
    var cornerRadius = Self.cornerRadius
    var loadsPicture = true
    let onOpen: () -> Void
    let onClose: () -> Void
    var onFrame: (CGRect) -> Void = { _ in }

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state
    @State private var drag: CGFloat = 0
    @State private var isClosingDrag: Bool?

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                SiteIcon(url: tab.url, size: 20)
                Text(tab.displayTitle).font(.subheadline.weight(.medium)).lineLimit(1)
                    .opacity(headerWidth.map { min(max(($0 - 80) / 40, 0), 1) } ?? 1)
                if tab.isPrivate { Icon.privateTab.image.font(.caption).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
                Button(action: onClose) {
                    Icon.close.image.font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
                .opacity(showsClose ? 1 : 0)
                .animation(.easeOut(duration: 0.15), value: showsClose)
                .allowsHitTesting(showsClose)
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.leading, 10)
            .padding(.trailing, -4)
            .frame(width: headerWidth.map { min($0, size.width) }, height: DeckGeometry.headerHeight - 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(headerOpacity)

            Group {
                if loadsPicture { TabSnapshot(tab: tab) } else { SnapshotImage(image: nil, placeholderURL: tab.url) }
            }
                .frame(width: size.width, height: size.height)
                .clipShape(.rect(cornerRadius: cornerRadius))
                .contentShape(.contextMenuPreview, .rect(cornerRadius: cornerRadius))
                .contextMenu { TabActions(tab: tab, layout: state.layout) }
                .overlay { RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(.primary.opacity(0.08)) }
                .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onFrame($0) }
        }
        .frame(width: size.width)
        .offset(x: closeAxis == .horizontal ? drag : 0, y: closeAxis == .vertical ? drag : 0)
        .opacity(1 - min(abs(drag) / (size.height * 1.2), 0.7))
        .contentShape(.rect)
        .onTapGesture(perform: onOpen)
        .simultaneousGesture(closeGesture)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.displayTitle)
        .accessibilityValue(tab.isPrivate ? "Private" : "")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onOpen)
        .accessibilityAction(named: "Close tab", onClose)
    }

    private var closeGesture: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { value in
                let (along, across) = components(value.translation)
                if isClosingDrag == nil { isClosingDrag = along < 0 && abs(along) > abs(across) * 1.2 }
                if isClosingDrag == true { drag = min(along, 0) }
            }
            .onEnded { value in
                let wasClosing = isClosingDrag == true
                isClosingDrag = nil
                guard wasClosing else { return }
                if components(value.predictedEndTranslation).along < -size.height * 0.4 {
                    withAnimation(.snappy(duration: 0.2)) {
                        drag = -size.height * 1.4
                    } completion: {
                        onClose()
                    }
                } else {
                    withAnimation(BrowserState.transition) { drag = 0 }
                }
            }
    }

    private func components(_ size: CGSize) -> (along: CGFloat, across: CGFloat) {
        closeAxis == .vertical ? (size.height, size.width) : (size.width, size.height)
    }
}

struct UndoToast: View {
    @Environment(TabStore.self) private var store

    var body: some View {
        let closed = store.recentlyClosed.map(\.tab)
        HStack(spacing: 14) {
            Group {
                if closed.count == 1, let tab = closed.first {
                    Text("Closed \(tab.displayTitle)")
                } else {
                    Text("Closed \(closed.count) tabs")
                }
            }
            .font(.subheadline).lineLimit(1)
            Button("Undo") { withAnimation(BrowserState.transition) { store.undoClose() } }
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 44)
        .readableGlass()
        .padding(.horizontal, 24)
        .task(id: closed.map(\.id)) {
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { withAnimation { store.discardRecentlyClosed() } }
        }
    }
}
