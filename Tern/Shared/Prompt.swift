import UIKit

extension UIApplication {
    /// The view controller in front, for system screens that SwiftUI can't present from here.
    var topPresenter: UIViewController? {
        let scenes = connectedScenes.compactMap { $0 as? UIWindowScene }
        guard var presenter = scenes.first(where: { $0.activationState == .foregroundActive })?.keyWindow?.rootViewController else { return nil }
        while let next = presenter.presentedViewController, !next.isBeingDismissed { presenter = next }
        return presenter
    }
}

/// System alerts asked for from outside a view.
enum Prompt {
    static func confirm(_ title: LocalizedStringResource, message: String, action: LocalizedStringResource) async -> Bool {
        guard let presenter = UIApplication.shared.topPresenter else { return false }
        return await withCheckedContinuation { continuation in
            let alert = UIAlertController(title: String(localized: title), message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String(localized: "Cancel"), style: .cancel) { _ in continuation.resume(returning: false) })
            alert.addAction(UIAlertAction(title: String(localized: action), style: .default) { _ in continuation.resume(returning: true) })
            presenter.present(alert, animated: true)
        }
    }

    static func tell(_ title: LocalizedStringResource, message: String) async {
        guard let presenter = UIApplication.shared.topPresenter else { return }
        await withCheckedContinuation { continuation in
            let alert = UIAlertController(title: String(localized: title), message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default) { _ in continuation.resume() })
            presenter.present(alert, animated: true)
        }
    }
}
