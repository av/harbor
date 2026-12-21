# gufo integration tests

## Prerequisites

- Run from the Harbor repository with Docker Compose, curl and jq available. Apply defaults with `harbor config update`.
- Runtime tests need an AMD Ryzen AI machine (Strix Halo for Mistral 5 Nano) with `/dev/kfd` and `/dev/dri`, about 70 GB of free memory and 60 GB of disk.
- Point `gufo.workspace` at a folder that already holds `models/nemochonk-nano-95b-a7b-q4` to skip the download.
- In a worktree, run with a separate `COMPOSE_PROJECT_NAME` and `container.prefix` so other Harbor stacks on the host are not recreated.

## Compose

1. `harbor eject --no-defaults gufo`.
2. Expect port 35130 to 8080, `/dev/kfd` and `/dev/dri`, memlock unlimited, a 2-minute stop grace period, a `/ready` healthcheck with a 60-minute start period, no restart policy, the workspace at `/data` and the HF cache read-only at `/hf-cache`.

## Inference

```bash
harbor up --no-defaults gufo
```

1. `GET /v1/models`. Expect `nemochonk-nano-95b-a7b-q4` with `text` and `image` input.
2. Chat completion "What is 17 * 23?", a streamed completion, a tool call with a `get_weather` function, and an image with a red circle, a blue rectangle and the text `HARBOR 42`. Expect `391`, SSE ending in `[DONE]`, a `get_weather` call with the city, and a description naming both shapes, their colors and the text.
3. Decode: 1,200 tokens of code at `temperature: 0` and sampled, then with `gufo.speculative off`. Prefill: 9,000- and 28,000-token prompts with a fresh prefix. Read `usage.completion_tokens_per_second` and `usage.prompt_tokens_per_second`.
4. `harbor down`, then `harbor up --no-defaults gufo` again. Expect healthy again without a download.
5. `docker stop` the container. Expect exit 0 and the GPU memory back to its idle level.
6. Set `gufo.model` to a container path of a GGUF file, `gufo.served_model_name` and `gufo.extra_args "--sessions 2"`. Expect the served name in `/v1/models` and `sessions=2` in the load log.

## Integrations

1. `harbor up gufo webui`, create an admin account, send a prompt. Expect the gufo model in the model list and an answer from it.
2. `harbor up --no-defaults boost gufo`, list Boost models, run a module model such as `klmbr-<model>`. Expect module-prefixed gufo models and a completion.

## Verification record (2026-12-21)

AMD Ryzen AI Max+ 395 (Strix Halo, gfx1151), 128 GB, Fedora 43, kernel 7.0.12, tuned `balanced`, image `gufo-runtime:0.44.0`, Mistral 5 Nano (`nemochonk-nano-95b-a7b-q4`) with MTP and vision projector:

- PASS: clean `.env` from `harbor config update` has every `HARBOR_GUFO_*` default. Compose shape as expected.
- PASS: `gufo model install` fetched 60.29 GB in 379 s. Healthy 22 s after `harbor up`, model load 17 s, 67.6 GB of GPU memory with 1 session and 1,048,576 context.
- PASS: chat `391`, streaming (42 SSE lines, `[DONE]`), tool call `get_weather({"city":"Warsaw"})`, image described as "a red circle on the left, a blue rectangle on the right, and the text HARBOR 42".
- Decode, 1,200 tokens of code, `reasoning_effort: low`: 66.5 tok/s greedy with MTP, 59.4-60.7 sampled with MTP, 39.6 without MTP. Upstream claims 56-62 with MTP and 36 without. Passes the 45 tok/s bar.
- Prefill: 1,261-1,392 tok/s at 9,038 tokens, 1,784-1,977 tok/s at 27,899 tokens. Upstream claims 2,260-2,270. Lower than claimed, about 2-3 times the 610 tok/s of the hand-built llama.cpp previously used on this box.
- PASS: `harbor down` then `harbor up`: healthy in 21 s, install step a no-op, no download.
- PASS: `docker stop` exit 0. GPU memory (VRAM + GTT) 68.4 GB running, 2.1 GB after stop, the same as before start.
- PASS: path mode served the GGUF by path as `mistral-5-nano` with `sessions=2`, text only since a path gets no companions.
- PASS: `harbor up gufo webui`: Open WebUI listed `nemochonk-nano-95b-a7b-q4` and answered "Warsaw" over its API and a prompt in the browser.
- PASS: Boost listed six module models for gufo, `klmbr-nemochonk-nano-95b-a7b-q4` answered `4`.
- `gufo diagnose` in the container: all checks pass, warnings for the 4 GB BIOS GPU reservation and the unused NPU.
