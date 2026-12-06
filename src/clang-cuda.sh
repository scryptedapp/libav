#!/bin/bash
# FFmpeg appends -m64 for x86_64 when probing CUDA-LLVM. Newer clang builds
# reject that flag; device-only PTX compilation does not need it.
args=()
for arg in "$@"; do
  if [ "$arg" != "-m64" ]; then
    args+=("$arg")
  fi
done
exec clang "${args[@]}"
