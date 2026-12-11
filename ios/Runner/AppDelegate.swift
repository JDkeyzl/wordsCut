import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
    func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
        GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
        let channel = FlutterMethodChannel(name: "words_cut/capture", binaryMessenger: engineBridge.applicationRegistrar.messenger())
        channel.setMethodCallHandler { call, result in
            switch call.method {
            case "database":
                do { result(try ClipDatabase().path) }
                catch { result(FlutterError(code: "database", message: error.localizedDescription, details: nil)) }
            case "edit":
                let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                guard let root = scenes.flatMap({ $0.windows }).first(where: { $0.isKeyWindow })?.rootViewController,
                      root.presentedViewController == nil else {
                    result(FlutterError(code: "editor", message: "编辑器暂不可用", details: nil)); return
                }
                let editor = CaptureController()
                editor.draftID = call.arguments as? String
                editor.modalPresentationStyle = .fullScreen
                editor.finished = { [weak editor] in editor?.dismiss(animated: true) { channel.invokeMethod("changed", arguments: nil) } }
                root.present(editor, animated: true)
                result(nil)
            default: result(FlutterMethodNotImplemented)
            }
        }
    }
}

