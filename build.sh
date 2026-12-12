#!/bin/zsh
set -euo pipefail

cd "${0:A:h}"

# Печатает допустимые режимы сборки.
usage() {
    printf '%s\n' 'Использование: zsh ./build.sh [arm64|x86_64|all|universal]'
}

if (( $# > 1 )); then
    usage >&2
    exit 2
fi

host_architecture="$(uname -m)"
requested="${1-$host_architecture}"
case "$requested" in
    arm64|x86_64) architectures=("$requested") ;;
    all|universal) architectures=(arm64 x86_64) ;;
    -h|--help) usage; exit 0 ;;
    *)
        printf 'Неизвестная архитектура «%s».\n' "$requested" >&2
        usage >&2
        exit 2
        ;;
esac

# Упаковывает подписанное приложение и ссылку на папку программ в сжатый образ.
create_install_image() {
    local bundle="$1"
    local image="$2"
    local contents="$3"
    local name="${bundle:t:r}"

    mkdir -p "$contents"
    ditto "$bundle" "$contents/${bundle:t}"
    ln -s /Applications "$contents/Applications"
    hdiutil create -quiet -volname "$name" -srcfolder "$contents" -fs HFS+ -format UDZO "$image"
}

# Собирает пакет для одной или двух архитектур и публикует готовые файлы.
build_app() (
    platform="macos-$1"
    shift
    output="./out/bin/$platform"
    build="./.tmp/build/$platform"

    mkdir -p "$build/module-cache" "$build/temp"
    export TMPDIR="$PWD/$build/temp"
    export CLANG_MODULE_CACHE_PATH="$PWD/$build/module-cache"
    scratch="$(mktemp -d "$build/temp/product.XXXXXXXX")"
    trap 'rm -rf -- "$scratch"' EXIT
    bundle="$scratch/Архиватор 7z.app"

    for architecture in "$@"; do
        target="$architecture-apple-macosx14.4"
        slice="$scratch/$architecture"
        mkdir -p "$slice"
        build_args=(--scratch-path "$build/swift-$architecture" --cache-path "$build/cache"
            --config-path "$build/config" --security-path "$build/security" --manifest-cache none
            --configuration release --triple "$target" --product Arc7z)
        swift build "${build_args[@]}"
        bin_path="$(swift build "${build_args[@]}" --show-bin-path)"
        cp "$bin_path/Arc7z" "$slice/Arc7z"
        swiftc -target "$target" -module-cache-path "$build/module-cache" -o "$slice/MakeIcon" ./Tools/MakeIcon.swift
    done

    executable="$scratch/$1/Arc7z"
    make_icon="$scratch/$1/MakeIcon"
    if (( $# == 2 )); then
        executable="$scratch/Arc7z"
        make_icon="$scratch/MakeIcon"
        lipo -create "$scratch/$1/Arc7z" "$scratch/$2/Arc7z" -output "$executable"
        lipo -create "$scratch/$1/MakeIcon" "$scratch/$2/MakeIcon" -output "$make_icon"
    fi

    icon_tool="$make_icon"
    if (( $# == 1 )) && [[ "$1" != "$host_architecture" ]]; then
        icon_tool="$scratch/MakeIcon-$host_architecture"
        swiftc -target "$host_architecture-apple-macosx14.4" -module-cache-path "$build/module-cache" \
            -o "$icon_tool" ./Tools/MakeIcon.swift
    fi
    mkdir -p "$scratch/AppIcon.iconset"
    "$icon_tool" "$scratch/AppIcon.iconset"
    iconutil --convert icns --output "$scratch/AppIcon.icns" "$scratch/AppIcon.iconset"

    mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
    cp ./Info.plist "$bundle/Contents/Info.plist"
    ditto ./Sources/Localization/Resources "$bundle/Contents/Resources"
    mv "$executable" "$bundle/Contents/MacOS/Arc7z"
    mv "$scratch/AppIcon.icns" "$bundle/Contents/Resources/AppIcon.icns"
    codesign --force --sign - "$bundle"
    if [[ "$platform" == macos-universal ]]; then
        image="$scratch/Архиватор 7z.dmg"
        create_install_image "$bundle" "$image" "$scratch/image"
    fi

    mkdir -p "$output"
    ditto "$bundle" "$output/${bundle:t}"
    mv "$make_icon" "$output/MakeIcon"
    printf '%s\n' "$output/${bundle:t}"
    if [[ "$platform" == macos-universal ]]; then
        mv "$image" "$output/${image:t}"
        printf '%s\n' "$output/${image:t}"
    fi
)

if [[ "$requested" == universal ]]; then
    build_app universal "${architectures[@]}"
else
    for architecture in "${architectures[@]}"; do
        build_app "$architecture" "$architecture"
    done
fi
