#!/bin/bash

MODELS=(
    qwen4:35b-a3b
    qwen3.8:27b
    qwen3.6:35b
    qwen3.6:27b
    gemma4:31b
    gemma4:26b
    gemma4:12b
    gemma4:e4b
    ornith-1.5:35b
    ornith-1.5:9b
)

for model in "${MODELS[@]}"
do
    (set -x; ollama pull "${model}")
done
