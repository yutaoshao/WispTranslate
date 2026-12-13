#!/bin/zsh
set -eu
umask 077
cd "${0:A:h}"
directory="$HOME/.config/wisptranslate"
config="$directory/config.json"
mkdir -p "$directory"
if [[ ! -f "$config" ]]; then
    cp config.example.json "$config"
fi
echo "Edit base_url and model, then save. / 修改 base_url 和 model 后保存。"
nano "$config"
python3 -m json.tool "$config" > /dev/null
if grep -qE 'api\.example\.com|your-model' "$config"; then
    echo "Replace the example values first. / 请先替换示例配置。"
    exit 1
fi
echo "API key → macOS Keychain / 输入密钥并保存到系统钥匙串"
security add-generic-password -U -a api-key -s WispTranslate -w
