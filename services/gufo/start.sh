#!/bin/bash
# A model ID is installed into the workspace (a no-op once present) and served
# with the companions its install recorded: draft model, vision projector.
set -euo pipefail

model="${GUFO_MODEL:-}"
if [[ -z "$model" ]]; then
  echo "gufo: no model configured, set one with: harbor config set gufo.model <id or /path/to/model.gguf>" >&2
  exit 1
fi

args=(--model "$model" --context "$GUFO_CONTEXT")

if [[ "$model" != /* ]]; then
  gufo model install "$model"
  # gufo runs as root for the GPU devices; hand the downloads back to the host user
  chown -R "${TARGET_UID:-1000}:${TARGET_GID:-1000}" /data
  while IFS=$'\t' read -r option entry; do
    case "$option" in
    --mtp-model) mode=mtp ;;
    --dflash-model) mode=dflash2 ;;
    --dspark-model) mode=dspark ;;
    *) mode="" ;;
    esac
    if [[ -n "$mode" ]]; then
      [[ "$GUFO_SPECULATIVE" == off ]] && continue
      args+=(--speculative "$mode")
    fi
    args+=("$option" "$GUFO_MODELS_DIR/$model/$entry")
  done < <(jq -r --arg id "$model" \
    '.models[] | select(.id == $id) | .components[] | select(.role != "weights") | [.option, .entry] | @tsv' \
    "$GUFO_MODELS_DIR/installed.json")
fi

if [[ "$GUFO_SPECULATIVE" == off ]]; then
  args+=(--speculative off)
fi
if [[ -n "${GUFO_SERVED_MODEL_NAME:-}" ]]; then
  args+=(--served-model-name "$GUFO_SERVED_MODEL_NAME")
fi

# shellcheck disable=SC2086
exec gufo serve --host 0.0.0.0 --port 8080 llm "${args[@]}" ${GUFO_EXTRA_ARGS:-}
