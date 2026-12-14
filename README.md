<p align="center"><img src="icon.svg" width="80" alt="WispTranslate"></p>
<h1 align="center">WispTranslate</h1>
<p align="center">A lightweight AI translator for macOS. Bring your own API key.</p>
<p align="center"><strong>English</strong> · <a href="README.zh-CN.md">简体中文</a></p>
<p align="center">macOS 14+ · OpenAI-compatible streaming Chat Completions · <a href="LICENSE">MIT</a></p>

## Install with AI

Copy this prompt into an assistant that can run commands on your Mac.

```text
Install https://github.com/yutaoshao/WispTranslate on my Mac.
Ask for my Base URL and let me enter my API key in a hidden local prompt.
Call GET /models, list the available model IDs, and ask me to choose one.
If the list is unavailable, ask me to enter a model ID.
Wait for my choice, then test a short streaming translation with that
model and save the settings. Store the key only in macOS Keychain.
Guide me through granting Accessibility access.
```

## Install manually

```sh
git clone https://github.com/yutaoshao/WispTranslate.git
cd WispTranslate && make install
```

Grant Accessibility access, then open **文 A → Settings** in the menu bar to set your Base URL, model, API key and languages. Select text and click **Tr** to translate.

For consistent local signing across updates, store your signing identity’s SHA-1 fingerprint in `~/.config/wisptranslate/signing-identity`.
