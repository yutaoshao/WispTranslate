<p align="center"><img src="icon.svg" width="80" alt="WispTranslate"></p>
<p align="right"><a href="README.md">English</a></p>

# WispTranslate

轻量的 macOS 划词翻译工具。选中文字，点击「译」即可翻译。需自备 API Key。

macOS 14+ · 兼容 OpenAI 的流式 Chat Completions 接口 · [MIT](LICENSE)

## 用 AI 安装

将下面的提示词复制给能操作 Mac 的 AI 助手。

```text
请从 https://github.com/yutaoshao/WispTranslate 安装到我的 Mac。向我询问 Base URL，让我在本机通过隐藏输入提供 API Key。用该地址调用 GET /models，列出可用的模型 ID，让我选择。如果无法获取列表，请让我手动输入模型 ID。等我选定后，只用我选择的模型测试一句流式翻译，再保存设置。密钥仅存入 macOS 钥匙串，并引导我开启辅助功能权限。
```

## 手动安装

```sh
git clone https://github.com/yutaoshao/WispTranslate.git
cd WispTranslate && make install
```

开启辅助功能权限后，点击菜单栏「文 A → 设置」，填写 Base URL、模型和 API Key，选择界面语言和译文语言。
