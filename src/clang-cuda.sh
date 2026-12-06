#!/bin/bash
# FFmpeg appends -m64 for x86_64 when probing CUDA-LLVM. Newer clang builds
# reject that flag; device-only PTX compilation does not need it.
args=()
for arg in "$@"; do
  if [ "$arg" != "-m64" ]; then
    args+=("$arg")
  fi
done

# MSYS2's clang package is built without the NVPTX backend. The GitHub-hosted
# Windows image ships a full LLVM toolchain with NVPTX; prefer it when present.
llvm_clang="/c/Program Files/LLVM/bin/clang.exe"
if [ -f "$llvm_clang" ]; then
  exec "$llvm_clang" "${args[@]}"
fi

exec clang "${args[@]}"
