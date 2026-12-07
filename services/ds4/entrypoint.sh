#!/usr/bin/env bash
set -euo pipefail

# DS4_MODEL is either a path inside the container or "<hf-repo>:<file.gguf>",
# fetched into the shared Hugging Face cache on first start.
model="${DS4_MODEL:-}"

if [[ -z "$model" ]]; then
  echo "ds4: no model configured, set one with: harbor config set ds4.model <hf-repo>:<file.gguf>" >&2
  exit 1
fi

if [[ "$model" != /* && "$model" == *:* ]]; then
  repo="${model%%:*}"
  file="${model#*:}"
  echo "ds4: resolving ${file} from huggingface.co/${repo}"
  model="$(hf download "$repo" "$file" --quiet)"
fi

if [[ ! -e "$model" ]]; then
  echo "ds4: model file not found: $model" >&2
  exit 1
fi

exec ds4-server -m "$model" --host 0.0.0.0 --port 8000 "$@"
