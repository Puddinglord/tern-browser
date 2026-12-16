import Foundation
import SwiftData
import Testing
@testable import Tern

struct CloudTabsTests {
    let container = Storage.container(inMemory: true)
    private var context: ModelContext { container.mainContext }
    private func url(_ name: String) -> URL { URL(string: "https://example.com/\(name)")! }

    private func devices() throws -> [DeviceTabs] { try context.fetch(FetchDescriptor<DeviceTabs>()) }

    @Test func sharesSavedTabsNewestFirstAndOnlyOnce() throws {
        context.insert(SavedTab(id: UUID(), url: url("old"), title: "Old", lastActive: .distantPast, position: 0, windowID: "main"))
        context.insert(SavedTab(id: UUID(), url: url("new"), title: "New", lastActive: .now, position: 1, windowID: "second"))
        CloudTabs.publish(from: context, deviceID: "a")
        CloudTabs.publish(from: context, deviceID: "a")
        #expect(try devices().count == 1)
        #expect(try devices().first?.tabs.map(\.title) == ["New", "Old"])
    }

    @Test func leavesOtherDevicesAlone() throws {
        let other = DeviceTabs(deviceID: "b", name: "iPad")
        other.tabs = [SharedTab(url: url("theirs"), title: "Theirs")]
        context.insert(other)
        CloudTabs.publish(from: context, deviceID: "a")
        #expect(try devices().first { $0.deviceID == "b" }?.tabs.map(\.title) == ["Theirs"])
    }

    @Test func privateTabsAreNeverShared() throws {
        let store = TabStore(context: context, settings: AppSettings(defaults: UserDefaults(suiteName: UUID().uuidString)!))
        store.open(url("secret"), isPrivate: true)
        store.open(url("open"))
        store.save()
        CloudTabs.publish(from: context, deviceID: "a")
        #expect(try devices().first?.tabs.map(\.url) == [url("open")])
    }

    @Test func savingAPageAgainMarksItUnread() throws {
        CloudTabs.addToReadingList(url("read"), title: "Read", in: context)
        CloudTabs.readingItem(for: url("read"), in: context)?.isRead = true
        CloudTabs.addToReadingList(url("read"), title: "Read", in: context)
        let items = try context.fetch(FetchDescriptor<ReadingItem>())
        #expect(items.count == 1)
        #expect(items.first?.isRead == false)
    }

    @Test func removesCopiesMadeOnTwoDevices() throws {
        for position in 0..<3 { context.insert(Favorite(url: url("same"), title: "Same", position: position)) }
        context.insert(Favorite(url: url("other"), title: "Other", position: 5))
        CloudTabs.removeDuplicates(in: context)
        #expect(try context.fetch(FetchDescriptor<Favorite>()).map(\.url.lastPathComponent).sorted() == ["other", "same"])
    }
}
