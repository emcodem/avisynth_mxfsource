#!/usr/bin/env bash
# Configures, builds and installs a static FFmpeg; run by FetchFFmpeg.cmake.
#   build_ffmpeg.sh <source> <build dir> <install dir> <jobs> <tool dir>... -- <configure options>
set -euo pipefail
# Inherited from some callers' shells; they would stop make from handing
# Windows paths to cl.
unset MSYS_NO_PATHCONV MSYS2_ARG_CONV_EXCL

abspath() { if command -v cygpath >/dev/null; then cygpath -u "$1"; else echo "$1"; fi; }
src=$(abspath "$1"); build=$(abspath "$2"); prefix=$(abspath "$3"); jobs=$4
shift 4
tools=
while [[ $1 != -- ]]; do tools+="$(abspath "$1"):"; shift; done
shift
export PATH="$tools$PATH"
# MSVC's link.exe before the "link" that comes with the shell.
if cl=$(command -v cl); then PATH="$(dirname "$cl"):$PATH"; fi

rm -rf "$build"
mkdir -p "$build" "$prefix"
cd "$build"
# Relative paths: cl does not understand the shell's absolute ones everywhere.
if ! "$(realpath --relative-to=. "$src")/configure" --prefix="$(realpath --relative-to=. "$prefix")" "$@"; then
  tail -n 30 ffbuild/config.log
  exit 1
fi
make -j"$jobs"
make install
# MSVC's libraries are named avcodec.lib or libavcodec.a depending on the version.
if [[ " $* " == *" --toolchain=msvc "* ]]; then
  for lib in avcodec avutil; do
    [[ -f "$prefix/lib/$lib.lib" ]] || cp "$prefix/lib/lib$lib.a" "$prefix/lib/$lib.lib"
  done
fi
