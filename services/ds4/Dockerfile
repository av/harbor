ARG BUILD_IMAGE=ubuntu:24.04
ARG RUNTIME_IMAGE=ubuntu:24.04

# Optional extra apt repository (AMD ROCm), configured in both stages
ARG APT_SOURCE=""
ARG APT_KEY_URL=""

FROM ${BUILD_IMAGE} AS build-setup
ARG APT_SOURCE
ARG APT_KEY_URL
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ca-certificates curl gnupg \
    && mkdir -p /etc/apt/keyrings \
    && if [ -n "${APT_SOURCE}" ]; then \
        curl -fsSL "${APT_KEY_URL}" | gpg --dearmor -o /etc/apt/keyrings/extra.gpg \
        && echo "deb [signed-by=/etc/apt/keyrings/extra.gpg] ${APT_SOURCE}" > /etc/apt/sources.list.d/extra.list; \
    fi \
    && rm -rf /var/lib/apt/lists/*

FROM build-setup AS build

ARG BUILD_PACKAGES=""
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        build-essential git ${BUILD_PACKAGES} \
    && rm -rf /var/lib/apt/lists/* \
    && for d in /opt/rocm/core-*; do [ -d "$d" ] && ln -sfn "$d" /opt/rocm/core; done; true

# AMD's ROCm 10 packages install under /opt/rocm/core-<version>
ENV ROCM_PATH=/opt/rocm/core \
    HIP_PATH=/opt/rocm/core \
    PATH=/opt/rocm/core/bin:/opt/rocm/core/lib/llvm/bin:$PATH \
    LD_LIBRARY_PATH=/opt/rocm/core/lib:/opt/rocm/core/lib/rocm_sysdeps/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}

ARG DS4_REPO=https://github.com/antirez/ds4.git
ARG DS4_REF=main
WORKDIR /src
RUN git init -q . \
    && git remote add origin "${DS4_REPO}" \
    && git fetch -q --depth 1 origin "${DS4_REF}" \
    && git checkout -q FETCH_HEAD \
    # HIP's rsqrtf is device-only; this host-side call breaks every ROCm build (antirez/ds4#1019)
    && sed -i 's|const float alpha = rsqrtf((float)head_dim);|const float alpha = 1.0f / sqrtf((float)head_dim);|' \
        rocm/ds4_rocm_deepseek4_vision.cuh

# cpu | strix-halo | cuda, plus backend variables such as ROCM_ARCH=gfx1151 or CUDA_ARCH=sm_89.
# The image is built on the machine that runs it, so the Makefile's -march=native stays.
ARG DS4_MAKE_TARGET=cpu
ARG DS4_MAKE_ARGS=""
RUN make -j"$(nproc)" ${DS4_MAKE_TARGET} ${DS4_MAKE_ARGS} \
    && mkdir -p /out \
    && cp ds4 ds4-server ds4-bench ds4-eval ds4-agent /out/

FROM ${RUNTIME_IMAGE} AS runtime-setup
ARG APT_SOURCE
ARG APT_KEY_URL
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ca-certificates curl gnupg \
    && mkdir -p /etc/apt/keyrings \
    && if [ -n "${APT_SOURCE}" ]; then \
        curl -fsSL "${APT_KEY_URL}" | gpg --dearmor -o /etc/apt/keyrings/extra.gpg \
        && echo "deb [signed-by=/etc/apt/keyrings/extra.gpg] ${APT_SOURCE}" > /etc/apt/sources.list.d/extra.list; \
    fi \
    && rm -rf /var/lib/apt/lists/*

FROM runtime-setup

ARG RUNTIME_PACKAGES=""
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        libgomp1 python3 python3-pip ${RUNTIME_PACKAGES} \
    && pip install --no-cache-dir --break-system-packages 'huggingface_hub[hf_xet]' \
    && rm -rf /var/lib/apt/lists/* /root/.cache/pip \
    && for d in /opt/rocm/core-*; do [ -d "$d" ] && ln -sfn "$d" /opt/rocm/core; done; true

ENV ROCM_PATH=/opt/rocm/core \
    LD_LIBRARY_PATH=/opt/rocm/core/lib:/opt/rocm/core/lib/rocm_sysdeps/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}

COPY --from=build /out/ /usr/local/bin/
COPY entrypoint.sh /usr/local/bin/ds4-entrypoint

WORKDIR /data
ENTRYPOINT ["/usr/local/bin/ds4-entrypoint"]
