<p align="center"><img src="icon.svg" width="80" alt="WispTranslate"></p>
<h1 align="center">WispTranslate</h1>
<p align="center">轻量的 macOS 划词翻译工具，需自备 API Key。</p>
<p align="center"><a href="README.md">English</a> · <strong>简体中文</strong></p>
<p align="center">macOS 14+ · 兼容 OpenAI 的流式 Chat Completions 接口 · <a href="LICENSE">MIT</a></p>

源码版启动后空闲时占用 <strong>43.3 MiB</strong>，比只显示菜单栏图标的原生 macOS 应用多约 1.8 MiB。两者均在同一台 Mac mini（macOS 27.2.1）上测量物理内存占用。

<p align="center"><a href="https://github.com/yutaoshao/WispTranslate/releases/download/v0.1.1/WispTranslate-0.1.1-arm64.zip"><strong>下载 v0.1.1（Apple 芯片）</strong></a></p>

解压后将 WispTranslate 拖入「应用程序」。此版本未经 Apple 公证。若 macOS 阻止打开，请先核对[校验值](https://github.com/yutaoshao/WispTranslate/releases/download/v0.1.1/SHA256SUMS)，再到「系统设置 → 隐私与安全性」选择「仍要打开」。

开启辅助功能权限后，点击菜单栏「文 A → 设置」，填写 Base URL、模型和 API Key，选择界面语言和译文语言。选中文字，点击「译」即可翻译。

## 用 AI 安装

将下面的提示词复制给能操作 Mac 的 AI 助手。

```text
请在我的 Mac 上安装以下项目：
https://github.com/yutaoshao/WispTranslate
向我询问 Base URL，让我在本机隐藏输入 API Key。
调用 GET /models，列出可用的模型 ID，让我选择。
如果无法获取列表，请让我手动输入模型 ID。
等我选定后，用该模型测试一句流式翻译，再保存设置。
密钥仅存入 macOS 钥匙串，并引导我开启辅助功能权限。
```

## 从源码构建

```sh
git clone https://github.com/yutaoshao/WispTranslate.git
cd WispTranslate && make install
```

如需在本机更新时沿用签名，将代码签名证书的 SHA-1 指纹写入 `~/.config/wisptranslate/signing-identity`。
