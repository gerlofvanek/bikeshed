#!/bin/sh
# Cross-compiles tor from the pinned submodules into <out>/<abi>/libtor.so.
# Usage: build.sh <ndk-dir> <min-sdk> <work-dir> <out-dir> <abi>...
set -eu

ndk=$1 api=$2 work=$3 out=$4
shift 4
src=$(cd "$(dirname "$0")" && pwd)

for tool in autoreconf automake libtoolize make perl pkg-config tar git; do
    command -v "$tool" >/dev/null || { echo "build.sh: $tool is not installed" >&2; exit 1; }
done
for lib in tor openssl libevent; do
    [ -f "$src/$lib/.git" ] || [ -d "$src/$lib/.git" ] ||
        { echo "build.sh: run git submodule update --init android/tor" >&2; exit 1; }
done

toolchain=$ndk/toolchains/llvm/prebuilt/$(uname -s | tr '[:upper:]' '[:lower:]')-x86_64/bin
jobs=$(getconf _NPROCESSORS_ONLN)

export PATH="$toolchain:$PATH" ANDROID_NDK_ROOT="$ndk"
export SOURCE_DATE_EPOCH=$(git -C "$src/tor" log -1 --format=%ct) TZ=UTC LC_ALL=C

unpack() {
    mkdir -p "$2"
    git -C "$src/$1" archive --format=tar HEAD | tar -x -C "$2"
}

for abi in "$@"; do
    case $abi in
        arm64-v8a) host=aarch64-linux-android clang=aarch64-linux-android openssl=android-arm64 ;;
        armeabi-v7a) host=arm-linux-androideabi clang=armv7a-linux-androideabi openssl=android-arm ;;
        *) echo "build.sh: unsupported ABI $abi" >&2; exit 1 ;;
    esac
    dir=$work/$abi
    prefix=$dir/prefix
    rm -rf "$dir"

    cflags="-O2 -fPIC -ffile-prefix-map=$dir=."
    ldflags="-Wl,-z,max-page-size=16384 -Wl,--build-id=none"
    cc=$toolchain/$clang$api-clang

    unpack openssl "$dir/openssl"
    (cd "$dir/openssl" &&
        CFLAGS="$cflags" ./Configure "$openssl" -D__ANDROID_API__="$api" \
            no-shared no-tests no-docs no-apps no-legacy no-engine \
            --prefix="$prefix" --libdir=lib &&
        make -j"$jobs" build_libs && make install_dev)

    unpack libevent "$dir/libevent"
    (cd "$dir/libevent" && ./autogen.sh &&
        ./configure --host="$host" --prefix="$prefix" \
            --disable-shared --enable-static --disable-openssl \
            --disable-samples --disable-libevent-regress --disable-debug-mode \
            CC="$cc" AR=llvm-ar RANLIB=llvm-ranlib CFLAGS="$cflags" &&
        make -j"$jobs" && make install)

    unpack tor "$dir/tor"
    (cd "$dir/tor" && ./autogen.sh &&
        PKG_CONFIG_LIBDIR="$prefix/lib/pkgconfig" ./configure --host="$host" \
            --enable-static-openssl --with-openssl-dir="$prefix" \
            --enable-static-libevent --with-libevent-dir="$prefix" \
            --disable-module-relay --disable-module-dirauth \
            --disable-lzma --disable-zstd --disable-seccomp --disable-libscrypt \
            --disable-systemd --disable-system-torrc --disable-unittests \
            --disable-asciidoc --disable-manpage --disable-html-manual \
            --disable-tool-name-check \
            CC="$cc" AR=llvm-ar RANLIB=llvm-ranlib CFLAGS="$cflags" LDFLAGS="$ldflags" &&
        make -j"$jobs" src/app/tor)

    mkdir -p "$out/$abi"
    llvm-strip --strip-all -o "$out/$abi/libtor.so" "$dir/tor/src/app/tor"
done
