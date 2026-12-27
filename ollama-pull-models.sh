#!/bin/bash

MODELS=(
    qwen4:35b-a3b
    qwen3.8:27b
    gemma4:31b
    gemma4:26b
    gemma4:12b
    ornith-1.5:35b
    ripple-preview:65b
)

for model in "${MODELS[@]}"
do
    (set -x; ollama pull "${model}")
done
