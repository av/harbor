# Strata integration tests

## Prerequisites

- Run from the Harbor repository with Docker Compose, curl and jq available. Apply defaults with `harbor config update`.
- Runtime tests need an NVIDIA GPU (driver 580+ for `cuda13`) or a supported AMD GPU with the matching `strata.rocm_flavor`.
- Reuse a local GGUF snapshot to avoid a download: Qwen3.6-35B-A3B `UD-Q4_K_XL` from `unsloth/Qwen3.6-35B-A3B-GGUF` in `HARBOR_HF_CACHE`.
- In a worktree, run with a separate `COMPOSE_PROJECT_NAME` and `container.prefix` so other Harbor stacks on the host are not recreated.

## Compose

1. `harbor eject --no-defaults strata` with the `nvidia`, `cdi` and `rocm` capabilities.
2. Expect port 35120 to 8080, `API_KEY` set from `strata.api_key`, memlock unlimited, 2 GB shm, a 2-minute stop grace period, no restart policy, the workspace at `/data`, the HF cache read-only at `/hf-cache`, and `strata-init` before `strata`.
3. Expect the `cuda13` image with an NVIDIA (or CDI) reservation, or the `strata.rocm_flavor` image with `/dev/kfd` and `/dev/dri`.

## Inference

```bash
harbor config set strata.family qwen36
harbor config set strata.model UD-Q4_K_XL
harbor config set strata.model_path /hf-cache/hub/models--unsloth--Qwen3.6-35B-A3B-GGUF/snapshots/<revision>
harbor up --no-defaults strata
```

1. `GET /v1/models` without a key, with a wrong key and with `strata.api_key`. Expect 401, 401, one model.
2. Chat completion "What is 17 * 23?", a streamed completion, a tool call with a `get_weather` function, and `POST /v1/messages` (Anthropic). Expect `391`, SSE ending in `[DONE]`, a `get_weather` call with the city, and a text block.
3. `harbor down`, then `harbor up --no-defaults strata` again. Expect healthy again without preparing the model a second time.
4. `docker stop` the container. Expect exit 0 and the GPU memory released.

## Integrations

1. `harbor up --no-defaults webui strata`, create an admin account, send a prompt. Expect an answer from the Strata model.
2. `harbor up --no-defaults boost strata`, list Boost models, run a module model such as `eli5-<model>`. Expect module-prefixed Strata models and a completion.

## Verification record (2026-12-07)

AMD Ryzen AI Max (Strix Halo, gfx1151), 128 GB, image `0.2.28-rocm-gfx1151` (engine 0.1.73), Qwen3.6-35B-A3B UD-Q4_K_XL from the HF cache:

- PASS: compose shape for `rocm`, `nvidia`, `cdi` and no capability.
- PASS: healthy about 60 s after the first `harbor up`, 22 s on later starts. Keys: 401 / 401 / 200.
- PASS: chat `391`, streaming, tool call `get_weather({"city":"Warsaw"})`, Anthropic `/v1/messages`.
- PASS: restart after `harbor down`. The first version of `strata-init` chowned the whole workspace and the second start failed with `runtime directory must be owner-only`. It now hands only `Strata-data/` to the host user.
- PASS: `docker stop` exit 0 in 8 s, GPU memory back to 0.5 GB.
- PASS: Open WebUI answered through Strata. Boost listed six module models and `eli5` answered.
- Speed against Harbor's `llamacpp` (`server-rocm`) on the same file, one request, thinking off: generation 55.7 vs 51.0 tokens/s, prompt reading of 7,030 tokens 715 vs 1,121 tokens/s.
- Without a GPU the `cuda13` image stops with exit 3 and says the engine does not match the card.

NVIDIA L4 24 GB on Modal (driver 620), image `0.2.28-cuda13`, same model downloaded by Strata (22.9 GB). The image was run directly, not through Harbor's compose, because no NVIDIA host was reachable:

- PASS: serving 270 s after start including the download, 401 without the key, chat `391`, tool call `get_weather({"city":"Warsaw"})`, generation 76.3 tokens/s, clean stop with exit 0.
