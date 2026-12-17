#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .local
cd .local
fetch() {
    if [[ ! -f "$1" ]]; then
        curl --fail --location --retry 3 -o "$1.part" "$2"
        mv "$1.part" "$1"
    fi
    echo "$3  $1" | shasum -a 256 -c -
}
fetch model.gguf https://www.modelscope.cn/models/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/master/qwen2.5-0.5b-instruct-q4_k_m.gguf 74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db
fetch engine.tgz https://github.com/ggml-org/llama.cpp/releases/download/b13418/llama-b13418-bin-macos-arm64.tar.gz b6e79526234c31dc9f464cc192ef40458c392471823652b1ad437bde417f2b8f
tar xzf engine.tgz
cd ..
bash build.sh
