import SwiftUI

/// Every flock as a fan of cards, newest nearest the thumb.
struct FlockList: View {
    let layout: WindowLayout

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state

    var body: some View {
        let width = layout.pageFrame.width
        ScrollView {
            LazyVStack(spacing: 18) {
                ForEach(store.groups) { group in
                    VStack(alignment: .leading, spacing: 4) {
                        FlockHeader(group: group) { state.deck.open(group) }
                        TabFan(group: group, width: width - 40, layout: layout)
                    }
                    .padding(.horizontal, 20)
                    .acceptsTabs { store.move($0, to: group.flock) }
                }
            }
            .padding(.top, 12)
            .padding(.bottom, layout.rail == nil ? WindowLayout.barThickness + 40 : 20)
            .frame(minHeight: layout.size.height - layout.insets.top - layout.insets.bottom, alignment: .bottom)
        }
        .defaultScrollAnchor(.bottom)
        .scrollIndicators(.hidden)
        .frame(width: width, height: layout.size.height)
        .offset(x: layout.pageFrame.minX)
        .background(Color(.secondarySystemBackground))
        .overlay(alignment: .top) {
            // Keeps the clock readable as cards scroll under it.
            LinearGradient(stops: [.init(color: Color(.secondarySystemBackground), location: 0.7),
                                   .init(color: Color(.secondarySystemBackground).opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: layout.insets.top + 14)
                .allowsHitTesting(false)
        }
        .animation(BrowserState.transition, value: store.groups.map { $0.tabs.count })
    }
}

/// A flock's tabs side by side, overlapping when there are many.
private struct TabFan: View {
    private static let cardSize = CGSize(width: 104, height: 142)

    let group: TabGroup
    let width: CGFloat
    let layout: WindowLayout

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state

    var body: some View {
        let count = group.tabs.count
        let spacing = min((width - Self.cardSize.width) / CGFloat(max(count - 1, 1)), Self.cardSize.width + 10)
        ZStack(alignment: .topLeading) {
            ForEach(Array(group.tabs.enumerated()), id: \.element.id) { index, tab in
                card(tab, isRoomy: spacing >= 44 || count == 1).offset(x: CGFloat(index) * spacing)
            }
        }
        .frame(width: width, height: Self.cardSize.height, alignment: .topLeading)
    }

    /// Cards too close together to tap reliably open the stack instead, at the card that was tapped.
    private func card(_ tab: Tab, isRoomy: Bool) -> some View {
        Button {
            if isRoomy { state.deck.choose(tab, layout) } else { state.deck.open(group, focusing: tab) }
        } label: {
            TabSnapshot(tab: tab)
                .frame(width: Self.cardSize.width, height: Self.cardSize.height)
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: 5) {
                        SiteIcon(url: tab.url, size: 18)
                        Text(tab.displayTitle).font(.caption2.weight(.medium)).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(6)
                    .background(.regularMaterial)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
                .clipShape(.rect(cornerRadius: 14))
                .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.08)) }
                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { state.deck.cardFrames[tab.id] = $0 }
        }
        .buttonStyle(.plain)
        .contentShape(.dragPreview, .rect(cornerRadius: 14))
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 14))
        .draggable(tab.id.uuidString)
        .contextMenu { TabActions(tab: tab, layout: layout) }
        .opacity(state.deck.hero?.tabID == tab.id ? 0 : 1)
        .accessibilityLabel(tab.displayTitle)
        .accessibilityAction(named: "Close tab") { state.deck.close([tab], layout) }
    }
}

/// A group's name and size, with everything that can be done to it.
struct FlockHeader: View {
    let group: TabGroup
    /// Opens the group's stack, where there is one.
    var onOpen: (() -> Void)?

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state
    @State private var isRenaming = false
    @State private var name = ""
    @State private var isSorting = false

    var body: some View {
        HStack(spacing: 6) {
            Button { onOpen?() } label: {
                HStack(spacing: 6) {
                    Text(group.name).font(.headline).lineLimit(1)
                    Text(group.tabs.count, format: .number).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(onOpen == nil || group.tabs.count < 2)
            .accessibilityLabel("\(group.name), \(group.tabs.count) tabs")
            Spacer(minLength: 0)
            if group.flock == nil, FlockSorter.isAvailable, group.tabs.count >= FlockSorter.minimumTabs {
                Button(action: sort) {
                    if isSorting { ProgressView().controlSize(.small) } else { Text("Sort into Flocks").font(.subheadline.weight(.medium)).lineLimit(1).fixedSize() }
                }
                .buttonStyle(.glass)
                .disabled(isSorting)
            }
            Menu {
                if let flock = group.flock {
                    Button("Rename") { name = flock.name; isRenaming = true }
                    Button("Let Tabs Go Loose") { withAnimation(BrowserState.transition) { store.move(group.tabs, to: nil) } }
                }
                Button("Close \(group.tabs.count) Tabs", role: .destructive) { state.deck.close(group.tabs, state.layout) }
            } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Options for \(group.name)")
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .alert("Rename Flock", isPresented: $isRenaming) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") { if let flock = group.flock { store.rename(flock, to: name) } }
        }
    }

    private func sort() {
        isSorting = true
        Task {
            defer { isSorting = false }
            do {
                let flocks = try await FlockSorter.sort(group.tabs)
                if flocks.isEmpty { store.message = String(localized: "These tabs don't have much in common") }
                withAnimation(BrowserState.transition) {
                    for flock in flocks {
                        // Some may have been closed or moved while the model was thinking.
                        let members = flock.tabs.filter { tab in tab.flock == nil && store.tabs.contains { $0.id == tab.id } }
                        if members.count > 1 { store.makeFlock(members, named: flock.name) }
                    }
                }
            } catch {
                store.message = String(localized: "Sorting didn't work this time. Try again.")
            }
        }
    }
}

/// Everything that can be done to a tab from its card.
struct TabActions: View {
    let tab: Tab
    let layout: WindowLayout

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state

    var body: some View {
        let groups = store.groups
        let group = groups.first { $0.tabs.contains { $0.id == tab.id } }
        if let url = tab.url {
            Button { state.share(url) } label: { Label("Share", icon: .share) }
            Button { UIPasteboard.general.url = url } label: { Label("Copy Link", icon: .copy) }
            Divider()
        }
        Menu("Move to Flock") {
            ForEach(groups) { other in
                if let flock = other.flock, flock.id != group?.flock?.id {
                    Button(flock.name) { withAnimation(BrowserState.transition) { store.move([tab], to: flock) } }
                }
            }
            Button("New Flock") { withAnimation(BrowserState.transition) { _ = store.makeFlock([tab]) } }
        }
        if group?.flock != nil {
            Button("Remove from Flock") { withAnimation(BrowserState.transition) { store.move([tab], to: nil) } }
        }
        Divider()
        Button(role: .destructive) { state.deck.close([tab], layout) } label: { Label("Close Tab", icon: .close) }
        if let others = group?.tabs.filter({ $0.id != tab.id }), !others.isEmpty {
            Button("Close Others Here", role: .destructive) { state.deck.close(others, layout) }
        }
        if let host = tab.url?.displayHost {
            let sameSite = store.tabs.filter { $0.url?.displayHost == host }
            if sameSite.count > 1 {
                Button("Close \(sameSite.count) Tabs from \(host)", role: .destructive) { state.deck.close(sameSite, layout) }
            }
        }
    }
}

extension View {
    /// Takes tabs dragged from another flock.
    func acceptsTabs(_ action: @escaping ([Tab]) -> Void) -> some View { modifier(TabDrop(action: action)) }
}

private struct TabDrop: ViewModifier {
    let action: ([Tab]) -> Void
    @Environment(TabStore.self) private var store
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .background(.tint.opacity(isTargeted ? 0.14 : 0), in: .rect(cornerRadius: 22))
            .contentShape(.rect)
            .dropDestination(for: String.self) { ids, _ in
                let tabs = store.tabs.filter { ids.contains($0.id.uuidString) }
                guard !tabs.isEmpty else { return false }
                withAnimation(BrowserState.transition) { action(tabs) }
                return true
            } isTargeted: { isTargeted = $0 }
    }
}
