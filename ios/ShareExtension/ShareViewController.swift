import UIKit

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let inputs = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let providers = inputs.flatMap { $0.attachments ?? [] }
        let editor = CaptureController()
        editor.attachment = providers.first { p in
            ["public.image", "public.plain-text", "public.url"].contains { p.hasItemConformingToTypeIdentifier($0) }
        }
        editor.finished = { [weak self] in self?.extensionContext?.completeRequest(returningItems: nil) }
        addChild(editor)
        editor.view.frame = view.bounds
        editor.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(editor.view)
        editor.didMove(toParent: self)
    }
}

