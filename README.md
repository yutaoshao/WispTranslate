<p align="center"><img src="icon.svg" width="80" alt="WispTranslate"></p>
<p align="right"><a href="README.zh-CN.md">简体中文</a></p>

# WispTranslate

A lightweight macOS translator. Select text, then click **Tr** to translate it with your own API key.

macOS 14+ · OpenAI-compatible streaming Chat Completions · [MIT](LICENSE)

## Install with AI

Copy this prompt into an assistant that can run commands on your Mac.

```text
Install https://github.com/yutaoshao/WispTranslate on my Mac. Ask for my Base URL and prompt for the API key locally with hidden input. Query GET /models at that URL, show me the available model IDs, and ask me to choose. If the list is unavailable, ask me for the model ID. Wait for my answer before testing a short streaming translation or saving settings. Use only my chosen model, store the key only in macOS Keychain, and guide me through granting Accessibility access.
```

## Install manually

```sh
git clone https://github.com/yutaoshao/WispTranslate.git
cd WispTranslate && make install
```

Grant Accessibility access, then open **文 A → Settings** in the menu bar to set your Base URL, model, API key and languages.
