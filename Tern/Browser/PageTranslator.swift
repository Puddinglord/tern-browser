import SwiftUI
import Translation

/// Translates the page in place with Apple's on-device translation.
private struct PageTranslator: ViewModifier {
    @Environment(BrowserState.self) private var state
    @Environment(TabStore.self) private var store

    func body(content: Content) -> some View {
        content.translationTask(state.translation) { session in
            await translate(with: session)
        }
    }

    private func translate(with session: TranslationSession) async {
        guard let page = store.selected?.page, !page.isTranslated else { return }
        do {
            let text = try await page.collectText()
            let requests = text.enumerated().map { TranslationSession.Request(sourceText: $0.element, clientIdentifier: String($0.offset)) }
            guard !requests.isEmpty else { return }
            page.isTranslated = true
            // Show the translation as it arrives, a few pieces at a time.
            var ready: [(Int, String)] = []
            for try await response in session.translate(batch: requests) {
                guard let index = response.clientIdentifier.flatMap(Int.init) else { continue }
                ready.append((index, response.targetText))
                if ready.count >= 25 {
                    await page.replaceText(ready)
                    ready = []
                }
            }
            await page.replaceText(ready)
        } catch is CancellationError {
            return
        } catch {
            page.isTranslated = false
            store.message = String(localized: "This page couldn't be translated")
        }
    }
}

extension View {
    func translatesPages() -> some View { modifier(PageTranslator()) }
}

extension BrowserState {
    /// Starts a translation into the person's own language.
    func translate(_ store: TabStore) async {
        guard let page = store.selected?.page else { return }
        let language = await page.language()
        let source = language.map { Locale.Language(identifier: $0) }
        let target = Locale.Language(identifier: Locale.preferredLanguages.first ?? "en")
        if let source, source.languageCode == target.languageCode {
            store.message = String(localized: "This page is already in your language")
            return
        }
        if let source, await LanguageAvailability().status(from: source, to: target) == .unsupported {
            store.message = String(localized: "This page's language isn't supported yet")
            return
        }
        // The same languages as last time need a nudge to run again.
        let configuration = TranslationSession.Configuration(source: source, target: target)
        if translation?.source == source, translation?.target == target {
            translation?.invalidate()
        } else {
            translation = configuration
        }
    }
}
