#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p runtime/include
cd runtime
fetch() {
    if [[ ! -f "$1" ]]; then
        curl --proto '=https' --proto-redir '=https' -fL --retry 2 "$2" -o "$1.part"
        echo "$3  $1.part" | shasum -a 256 -c -
        mv "$1.part" "$1"
    else
        echo "$3  $1" | shasum -a 256 -c -
    fi
}
fetch llama.zip https://github.com/ggml-org/llama.cpp/releases/download/b6000/llama-b6000-bin-macos-arm64.zip 31dae7dd02b57cf96291742b79c8ac5dd1be88e70835e8a57a2556f35e7f87a0
fetch src.tar.gz https://codeload.github.com/ggml-org/llama.cpp/tar.gz/refs/tags/b6000 9be103102d597a9820a525158f91d349ba84e19e12a9177bd591b67c82d2fc0f
fetch model.gguf https://huggingface.co/Qwen/Qwen3-4B-GGUF/resolve/main/Qwen3-4B-Q4_K_M.gguf 7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5
unzip -oq llama.zip
tar -xzf src.tar.gz -C include --strip-components 2 llama.cpp-b6000/include
tar -xzf src.tar.gz -C include --strip-components 3 llama.cpp-b6000/ggml/include
cd ..
bash build.sh
