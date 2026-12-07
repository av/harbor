#!/bin/sh
# Strata runs as root (GPU device files, page-locked memory). Hand the model
# folder, where the large downloads live, back to the host user before every
# start so it can be cleaned up without sudo. Strata's private state (state/,
# config/) must stay owned by the account that runs it, or Strata refuses to
# start, so it is left alone.
set -e
mkdir -p /workspace/Strata-data
chown "${TARGET_UID:-1000}:${TARGET_GID:-1000}" /workspace
chown -R "${TARGET_UID:-1000}:${TARGET_GID:-1000}" /workspace/Strata-data
