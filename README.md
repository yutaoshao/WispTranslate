# WispTranslate

A featherweight AI translator for macOS. Select text, click **Tr**, and read the translation beside your cursor. **Bring your own API key.**

Native Objective-C and AppKit. No third-party runtime, menu bar icon, clipboard polling or translation history. The app only contacts your provider when you click the button.

[中文使用说明](#中文使用说明) · [Behavior and acceptance](docs/spec/behavior.md) · [MIT](LICENSE)

## Get started

Requires macOS 14 or later, Xcode Command Line Tools and a provider supporting OpenAI-compatible streaming Chat Completions. Build on the Mac you use.

```sh
git clone https://github.com/yutaoshao/WispTranslate.git
cd WispTranslate
make
./setup.command
open build/WispTranslate.app
```

1. In the editor, set your provider's API base URL and model. Save with Control-O, Return, Control-X. Enter the key at the hidden prompt. The script stores it in your login Keychain under service WispTranslate, account api-key.
2. Grant the built app access in **System Settings → Privacy & Security → Accessibility**, then reopen it. Rebuilding changes the ad hoc signature and may require granting access again.
3. Drag across text or double-click a word. Click **Tr** to translate, **Copy** to copy the result. Click outside or press Escape to dismiss. To start at login, add the app to Login Items. Quit with Activity Monitor or `pkill -x WispTranslate`.

### Configuration

Edit `~/.config/wisptranslate/config.json`. Changes apply on the next request. Use a trusted provider only. The app appends `/chat/completions` and sends your key to this host. HTTPS is required except on loopback. Provider charges may apply.

```json
{
  "base_url": "https://api.example.com/v1",
  "model": "your-model",
  "target_language": "zh-Hans"
}
```

Omit `target_language` to follow your first preferred system language. Set it to a language name or code to override it. The interface follows Chinese or falls back to English. To force a UI language independently, run the command below with `en` or `zh`, then restart the app.

```sh
defaults write io.github.yutaoshao.WispTranslate InterfaceLanguage -string en
# Restore automatic interface language
defaults delete io.github.yutaoshao.WispTranslate InterfaceLanguage
```

### Compatibility and privacy

Accessibility support varies across browsers, PDFs and editors. Images and scanned documents require selectable text. The app skips controls marked secure. Avoid selecting sensitive data in apps that fail to mark it.

If an app exposes focus but no selected text, you can opt it into a clipboard fallback by bundle ID. Restart after changing the list. This can show the button on unrelated drags. Only clicking the button triggers simulated Copy. Restoration is best effort. Concurrent copies or slow apps may replace clipboard data or send unintended text. Leave this off for sensitive apps.

```sh
defaults write io.github.yutaoshao.WispTranslate CopyFallbackApps -array com.example.Editor
# Disable fallback
defaults delete io.github.yutaoshao.WispTranslate CopyFallbackApps
```

Run `make test` in a logged-in desktop session with Python 3. Tests open a temporary panel and serve static event streams on loopback. They require no provider key. The printed memory figures describe the test process.

## 中文使用说明

轻量的 macOS 划词翻译工具，需自备支持流式 Chat Completions 的 API 和密钥。按上方命令编译，运行 `./setup.command`，填入服务商的 `base_url` 和 `model`。按 Control-O、回车、Control-X 保存退出，再输入密钥。密钥存入系统钥匙串。

首次打开后，在「系统设置 → 隐私与安全性 → 辅助功能」中授权，再重新打开应用。拖选文本或双击单词，点击「译」或「Tr」才会发送所选文字。点击「复制」取用译文，点外部或按 Esc 收起。可在系统登录项中添加应用，退出时使用活动监视器。

- **译文语言** 默认跟随系统首选语言。在 `~/.config/wisptranslate/config.json` 中添加 `"target_language": "zh-Hans"` 可固定为简体中文，下次点击生效。
- **界面语言** 仅支持中文和英文。执行 `defaults write io.github.yutaoshao.WispTranslate InterfaceLanguage -string zh` 后重启应用可固定为中文，不影响译文语言。
- **取词限制** 部分应用和扫描件无法直接取词。上文的剪贴板兼容模式默认关闭，开启后可能误读或覆盖剪贴板，请勿用于敏感应用。只配置可信服务商，调用费用由服务商收取。
