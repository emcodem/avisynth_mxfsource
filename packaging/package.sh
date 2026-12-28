#!/usr/bin/env bash
# Packages the AviSynth and VapourSynth plugins of a finished build into
# dist/, the way releases ship them:
#   mxfsource-avisynth-<version>-<platform>.(zip|tar.gz)
#   mxfsource-vapoursynth-<version>-<platform>.(zip|tar.gz)
# each with the plugin (a single file: FFmpeg, curl and on Linux OpenSSL are
# linked into it), NOTICE.txt, the plugin's own licence
# (LICENSE.txt) and the licences of the libraries inside.
#
#   packaging/package.sh <build dir> <platform: win64 | linux-x86_64>
#
# <version> is `git describe --tags --match "v[0-9]*" --always --dirty`: the tag itself on a
# release tag (e.g. v0.2.0-beta.1).
set -euo pipefail

build=$1
platform=$2
version=$(git describe --tags --match "v[0-9]*" --always --dirty)
root=$(pwd)
deps="$build/_deps"
rm -rf "$root/dist" "$root/stage"
mkdir -p "$root/dist"

package() {
  local host=$1 dir=$2 plugin=$3
  local name="mxfsource-$host-$version-$platform"
  local stage="$root/stage/$name"
  mkdir -p "$stage"
  cp "$dir/$plugin" "$stage/"
  cp "$root/LICENSE" "$stage/LICENSE.txt"
  cp "$deps/ffmpeg-static/LICENSE.txt" "$stage/FFmpeg-LICENSE.txt"
  cp "$deps/curl-src/COPYING" "$stage/curl-LICENSE.txt"
  if [[ $platform == win64 ]]; then
    cat "$root/packaging/NOTICE-windows.txt" "$deps/ffmpeg-static/BUILDINFO.txt" > "$stage/NOTICE.txt"
    (cd "$stage" && 7z a -tzip -bso0 "$root/dist/$name.zip" .)
  else
    strip --strip-unneeded "$stage/$plugin"
    cp "$deps/openssl-static/LICENSE.txt" "$stage/OpenSSL-LICENSE.txt"
    cat "$root/packaging/NOTICE-linux.txt" "$deps/ffmpeg-static/BUILDINFO.txt" > "$stage/NOTICE.txt"
    tar -czf "$root/dist/$name.tar.gz" -C "$stage" .
  fi
  echo "packaged $name:"
  ls -l "$stage"
}

if [[ $platform == win64 ]]; then
  package avisynth "$build/src/avs/Release" mxfsource.dll
  package vapoursynth "$build/src/vs/Release" mxfsource_vs.dll
else
  package avisynth "$build/src/avs" mxfsource_avs.so
  package vapoursynth "$build/src/vs" mxfsource_vs.so
fi
ls -l "$root/dist"
