# 剪报笔记

Flutter 移动端工程，同时包含 Android 分享接收页和 iOS Share Extension。用户可以在系统分享菜单中发送文字或单张截图，也可以在首页右上角导入。编辑器自动保存草稿，点“完成”后入册。长按卡片可改分类，详情页可手动添加标签。

## 本地运行

工程使用 Flutter 3.50.3 和 Dart 3.14。当前 Windows 开发机的独立 SDK 位于 `F:\Codex Apps\.tools\wordscut\flutter`。从项目根目录在 PowerShell 运行：

```powershell
$env:Path = 'F:\Codex Apps\.tools\wordscut\flutter\bin;' + $env:Path
flutter pub get
flutter analyze
flutter test
flutter devices
flutter run
```

Android 构建需要 Android SDK、JDK 和模拟器或真机。iOS 需要 macOS、Xcode 和 iOS 15 或更高版本。真机签名时，Runner 和 ShareExtension 选择同一个开发团队，并为两个 target 启用同一个 App Group。源码中的开发标识是 `group.app.wordscut.library`，替换时同步修改共享 entitlements 和 ClipDatabase.swift。

## 自动分类

服务端适配接受 Chat Completions 格式的模型服务。用 Node.js 22 或更高版本运行。在服务端环境中设置 `MODEL_URL`（完整的 chat/completions 地址）、`MODEL_NAME` 和 `MODEL_KEY` 后运行：

```sh
node server/classifier.mjs
```

服务默认监听 127.0.0.1:8787。手机开发包通过可从设备访问的 HTTPS 开发代理连接服务：

```sh
flutter run --dart-define=CLASSIFIER_URL=https://your-dev-host.example/classify
```

该服务供本地开发，公开部署需配置访问控制与调用限额。客户端只发送已入册卡片的正文。没有配置服务或网络出错时，卡片先留在全部剪报中，已配置的客户端下次启动或回到前台时重试。模型明确返回 null 后保留空分类。用户手动改过的分类优先于在途模型结果。

## 数据与平台

草稿和卡片存放在设备上的 SQLite 数据库。Android 使用随包中文 ML Kit，iOS 使用 Vision。截图只用于当次识别；数据库保存文字以及已处理段落的指纹。在同一份草稿中重新导入同一张图时，已识别的相同段落会跳过。两端原生编辑器支持在识别结果补入时修改现有文字。

目前实现文字段落与基础阅读样式。多栏、表格、代码块的视觉结构还原，以及两端真机上的分享和 OCR 效果仍需验证。

