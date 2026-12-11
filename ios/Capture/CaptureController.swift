import UIKit
import Vision
import PhotosUI
import ImageIO
import CryptoKit

final class CaptureController: UIViewController, UITextViewDelegate, PHPickerViewControllerDelegate {
    let editor = UITextView()
    let status = UILabel()
    private let photo = UIButton(type: .system)
    private let done = UIButton(type: .system)
    private var db: ClipDatabase?
    var draftID: String?
    var attachment: NSItemProvider?
    var finished: (() -> Void)?
    private var active = true
    private var id = UUID().uuidString

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let heading = UILabel()
        heading.font = .preferredFont(forTextStyle: .title2)
        heading.text = "剪报草稿"
        done.setTitle("完成", for: .normal)
        done.addTarget(self, action: #selector(save), for: .touchUpInside)
        let close = UIButton(type: .system)
        close.setTitle("关闭", for: .normal)
        close.addTarget(self, action: #selector(leave), for: .touchUpInside)
        let bar = UIStackView(arrangedSubviews: [close, heading, done])
        bar.distribution = .equalSpacing
        photo.setTitle("从相册选截图", for: .normal)
        photo.addTarget(self, action: #selector(pick), for: .touchUpInside)
        editor.font = .systemFont(ofSize: 18)
        editor.delegate = self
        status.font = .preferredFont(forTextStyle: .footnote)
        status.numberOfLines = 0
        let stack = UIStackView(arrangedSubviews: [bar, editor, status, photo])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            stack.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -8)
        ])
        do {
            let database = try ClipDatabase()
            db = database
            if let draftID = draftID {
                id = draftID
                let (body, interrupted) = try database.draft(id)
                editor.text = body
                status.text = interrupted ? "识别中断，可重新选图或保存已有文字" : "草稿已保存"
            } else {
                try database.execute("INSERT INTO clips(id,created) VALUES(?,?)", [id,String(Int(Date().timeIntervalSince1970 * 1000))])
                if let provider = attachment { receive(provider) }
            }
        } catch {
            status.text = error.localizedDescription
            editor.isEditable = false
            photo.isEnabled = false
        }
        done.isEnabled = !editor.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @objc private func pick() {
        var config = PHPickerConfiguration()
        config.filter = .images
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        present(picker, animated: true)
    }
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        if let provider = results.first?.itemProvider { receive(provider) }
    }
    private func receive(_ provider: NSItemProvider) {
        if provider.hasItemConformingToTypeIdentifier("public.image") {
            do { try db?.execute("UPDATE clips SET reading=1 WHERE id=?", [id]) }
            catch { status.text = error.localizedDescription; return }
            photo.isEnabled = false
            status.text = "正在识别截图"
            done.setTitle("保存当前文字", for: .normal)
            provider.loadDataRepresentation(forTypeIdentifier: "public.image") { [weak self] data, _ in
                guard let data = data else { self?.receiveResult(nil); return }
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["zh-Hans","en-US"]
                do {
                    let source = CGImageSourceCreateWithData(data as CFData, nil)
                    let props = source.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString:Any] }
                    let rotation = (props?[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value ?? 1
                    try VNImageRequestHandler(data: data, orientation: CGImagePropertyOrientation(rawValue: rotation) ?? .up).perform([request])
                    let lines = request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
                    DispatchQueue.main.async { [weak self] in self?.addLines(lines, index: 0) }
                } catch { self?.receiveResult(nil) }
            }
        } else {
            let type = provider.hasItemConformingToTypeIdentifier("public.plain-text") ? "public.plain-text" : "public.url"
            provider.loadItem(forTypeIdentifier: type, options: nil) { [weak self] item, _ in
                self?.receiveResult((item as? String) ?? (item as? URL)?.absoluteString)
            }
        }
    }
    private func addLines(_ lines: [String], index: Int) {
        guard active, let db = db else { return }
        do {
            guard index < lines.count else {
                try db.execute("UPDATE clips SET reading=0 WHERE id=?", [id])
                status.text = lines.isEmpty ? "未识别到文字，可重新选图" : "草稿已保存"
                photo.isEnabled = true
                done.setTitle("完成", for: .normal)
                return
            }
            let line = lines[index]
            let hash = Data(SHA256.hash(data: Data(line.utf8))).base64EncodedString()
            let separator = editor.text.isEmpty ? "" : "\n"
            if try db.appendRecognized(line, key: String(index) + ":" + hash, id: id, separator: separator) {
                editor.textStorage.append(NSAttributedString(string: separator + line, attributes: editor.typingAttributes))
            }
            done.isEnabled = !editor.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            DispatchQueue.main.async { [weak self] in self?.addLines(lines, index: index + 1) }
        } catch {
            photo.isEnabled = true
            status.text = error.localizedDescription
        }
    }
    private func receiveResult(_ text: String?) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.active else { return }
            self.photo.isEnabled = true
            self.done.setTitle("完成", for: .normal)
            guard let text = text, !text.isEmpty else { self.status.text = "未读取到文字，可补字或重新选图"; return }
            let body = [self.editor.text ?? "",text].filter { !$0.isEmpty }.joined(separator: "\n\n")
            do {
                try self.db?.execute("UPDATE clips SET body=?,reading=0 WHERE id=? AND draft=1", [body,self.id])
                self.editor.text = body
                self.status.text = "草稿已保存"
                self.done.isEnabled = true
            } catch { self.status.text = error.localizedDescription }
        }
    }
    func textViewDidChange(_ textView: UITextView) {
        do {
            try db?.execute("UPDATE clips SET body=? WHERE id=? AND draft=1", [editor.text,id])
            done.isEnabled = !editor.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            status.text = "草稿已保存"
        } catch { status.text = error.localizedDescription }
    }
    @objc private func save() {
        do {
            try db?.execute("UPDATE clips SET body=?,draft=0,reading=0,pending=1 WHERE id=? AND draft=1", [editor.text,id])
            leave()
        } catch { status.text = error.localizedDescription }
    }
    @objc private func leave() {
        active = false
        finished?()
    }
}

