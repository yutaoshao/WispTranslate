<p align="center"><img src="icon.svg" width="80" alt="WispTranslate"></p>
<h1 align="center">WispTranslate</h1>
<p align="center">A lightweight AI translator for macOS. Bring your own API key.</p>
<p align="center"><strong>English</strong> · <a href="README.zh-CN.md">简体中文</a></p>
<p align="center">macOS 14+ · OpenAI-compatible streaming Chat Completions · <a href="LICENSE">MIT</a></p>

After launch, the source build used <strong>43.3 MiB</strong> at idle, about 1.8 MiB more than a native macOS app with just a menu bar icon. Both figures measure physical footprint on the same Mac mini running macOS 27.2.1.

<p align="center"><a href="https://github.com/yutaoshao/WispTranslate/releases/download/v0.1.1/WispTranslate-0.1.1-arm64.zip"><strong>Download v0.1.1 for Apple Silicon</strong></a></p>

Unzip and move WispTranslate to Applications. This build is not notarized by Apple. If macOS blocks it, verify the [checksum](https://github.com/yutaoshao/WispTranslate/releases/download/v0.1.1/SHA256SUMS) before choosing **System Settings → Privacy & Security → Open Anyway**.

Grant Accessibility access, then open **文 A → Settings** in the menu bar to set your Base URL, model, API key and languages. Select text and click **Tr** to translate.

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

## Build from source

```sh
git clone https://github.com/yutaoshao/WispTranslate.git
cd WispTranslate && make install
```

For consistent local signing across updates, store your signing identity’s SHA-1 fingerprint in `~/.config/wisptranslate/signing-identity`.
