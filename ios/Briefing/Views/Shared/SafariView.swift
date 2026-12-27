import SafariServices
import SwiftUI

// A link to open in the in-app browser. Only web links are allowed
// (SFSafariViewController crashes on anything that isn't http/https).
struct SafariLink: Identifiable {
    let url: URL
    var id: String { url.absoluteString }

    init?(_ text: String?) {
        guard let text, let url = URL(string: text),
              url.scheme == "https" || url.scheme == "http" else { return nil }
        self.url = url
    }
}

// SFSafariViewController is UIKit, so this wrapper lets SwiftUI show it.
struct SafariView: UIViewControllerRepresentable {
    let url: URL
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.dismissButtonStyle = .close
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onClose: { dismiss() }) }

    // Safari tells this object when its Close button is tapped,
    // and we close the SwiftUI screen that's showing it.
    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        let onClose: () -> Void
        init(onClose: @escaping () -> Void) { self.onClose = onClose }

        func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
            onClose()
        }
    }
}

extension View {
    /// Show `link` in the in-app browser whenever it's set; tapping Close sets it back to nil.
    func safariSheet(_ link: Binding<SafariLink?>) -> some View {
        fullScreenCover(item: link) { link in
            SafariView(url: link.url).ignoresSafeArea()
        }
    }
}
