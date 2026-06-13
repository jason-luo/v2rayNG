# compile-hevtun.ps1
# =============================================================================
# Build hev-socks5-tunnel .so for Android (Windows PowerShell version)
#
# Equivalent to compile-hevtun.sh. Uses NDK's ndk-build.cmd on Windows.
#
# Prerequisites:
#   - Android NDK installed
#   - NDK_HOME environment variable set, e.g.:
#       $env:NDK_HOME = "C:\Android\ndk\27.0.12077973"
# $env:NDK_HOME = $env:ANDROID_HOME\ndk\27.0.12077973
#   - hev-socks5-tunnel/third-part submodules initialized:
#       git -C hev-socks5-tunnel submodule update --init --recursive
#
# Output:
#   libs/
#   ├── arm64-v8a/libhev-socks5-tunnel.so
#   ├── armeabi-v7a/libhev-socks5-tunnel.so
#   ├── x86/libhev-socks5-tunnel.so
#   └── x86_64/libhev-socks5-tunnel.so
# =============================================================================

$ErrorActionPreference = "Stop"

# ---- helper functions ----

function Write-Step ($msg) {
    Write-Host "==> $msg" -ForegroundColor Cyan
}

function Die ($msg) {
    Write-Host "ERROR: $msg" -ForegroundColor Red
    exit 1
}

# ---- 1. check NDK_HOME ----

$MYDIR = Split-Path -Parent $MyInvocation.MyCommand.Path
Write-Step "Project root: $MYDIR"

if ([string]::IsNullOrEmpty($env:NDK_HOME)) {
    Die "NDK_HOME not set. Please set it, e.g.: `$env:NDK_HOME = 'C:\Android\ndk\27.0.12077973'"
}

$NDK = Join-Path $env:NDK_HOME "ndk-build.cmd"
if (-not (Test-Path $NDK)) {
    Die "ndk-build.cmd not found at: $NDK"
}
Write-Step "NDK: $NDK"

# ---- 2. check source ----

$HEV_SRC = Join-Path $MYDIR "hev-socks5-tunnel"
if (-not (Test-Path $HEV_SRC)) {
    Die "hev-socks5-tunnel/ not found at: $HEV_SRC"
}

# Quick check: third-part submodules are present
$LWIP = Join-Path $HEV_SRC "third-part\lwip\Android.mk"
$HEV_TASK = Join-Path $HEV_SRC "third-part\hev-task-system\Android.mk"
$YAML = Join-Path $HEV_SRC "third-part\yaml\Android.mk"
foreach ($check in @($LWIP, $HEV_TASK, $YAML)) {
    if (-not (Test-Path $check)) {
        Write-Host "WARNING: $check not found. Submodules may not be initialized." -ForegroundColor Yellow
        Write-Host "  Run: git -C $HEV_SRC submodule update --init --recursive" -ForegroundColor Yellow
    }
}

# ---- 3. create temp build directory ----

$TMPDIR = Join-Path ([System.IO.Path]::GetTempPath()) "hevtun-$(Get-Random)"
New-Item -ItemType Directory -Path (Join-Path $TMPDIR "jni") -Force | Out-Null
Write-Step "Temp build dir: $TMPDIR"

try {
    # ---- 4. copy source tree into jni/ ----

    Write-Step "Copying hev-socks5-tunnel into jni/ ..."
    Copy-Item -Recurse -Path $HEV_SRC -Destination (Join-Path $TMPDIR "jni\hev-socks5-tunnel")

    # Remove .git metadata to avoid broken submodule references after copy
    # (build.mk runs `git rev-parse`, which fails cleanly → fallback to "unknown")
    Write-Step "Removing .git metadata from copied source ..."
    Get-ChildItem -Recurse -Force -Path $TMPDIR -Filter ".git" -ErrorAction SilentlyContinue | ForEach-Object {
        if ($_.PSIsContainer) {
            Remove-Item -Recurse -Force $_.FullName -ErrorAction SilentlyContinue
        } else {
            Remove-Item -Force $_.FullName -ErrorAction SilentlyContinue
        }
    }
    Get-ChildItem -Recurse -Force -Path $TMPDIR -Filter ".gitmodules" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue

    # ---- 4b. fix flattened symlinks ----
    # hev-task-system/include/*.h are symlinks → ../src/... in the repo.
    # Copy-Item on Windows turns them into one-line text files containing the
    # target path. Detect these and replace with a copy of the real file.
    Write-Step "Fixing flattened symlinks ..."
    $symlink_candidates = Get-ChildItem -Recurse -Path $TMPDIR -File |
        Where-Object {
            $_.Length -gt 0 -and $_.Length -lt 512 -and
            (Get-Content -TotalCount 1 -Path $_.FullName) -match '^\.\./'
        }
    foreach ($cand in $symlink_candidates) {
        $target_path = Get-Content -TotalCount 1 -Path $cand.FullName
        # Resolve relative to the symlink's directory
        $resolved = Join-Path $cand.DirectoryName $target_path
        $resolved = [System.IO.Path]::GetFullPath($resolved)
        if (Test-Path $resolved -PathType Leaf) {
            Copy-Item -Path $resolved -Destination $cand.FullName -Force
        } else {
            Write-Host "  WARNING: symlink target not found: $resolved" -ForegroundColor Yellow
        }
    }

    # ---- 5. create top-level Android.mk ----

    $top_mk = Join-Path $TMPDIR "jni\Android.mk"
    "include `$(call all-subdir-makefiles)" | Out-File -FilePath $top_mk -Encoding ascii
    Write-Step "Created jni/Android.mk"

    # ---- 6. run ndk-build ----

    $libs_out = Join-Path $TMPDIR "libs"
    $obj_out  = Join-Path $TMPDIR "obj"

    $ndk_args = @(
        "NDK_PROJECT_PATH=.",
        "APP_BUILD_SCRIPT=jni/Android.mk",
        "APP_ABI=armeabi-v7a,arm64-v8a,x86,x86_64",
        "APP_PLATFORM=android-24",
        "APP_CFLAGS=-O3 -DPKGNAME=com/v2ray/ang/service",
        "APP_LDFLAGS=-Wl,--build-id=none -Wl,--hash-style=gnu",
        "NDK_LIBS_OUT=$libs_out",
        "NDK_OUT=$obj_out"
    )

    Write-Step "Running ndk-build ..."
    Write-Host "  ABI: armeabi-v7a, arm64-v8a, x86, x86_64"
    Write-Host "  Platform: android-24"
    Write-Host "  PKGNAME: com/v2ray/ang/service"

    Push-Location $TMPDIR
    try {
        & $NDK @ndk_args
        if ($LASTEXITCODE -ne 0) {
            Die "ndk-build failed with exit code $LASTEXITCODE"
        }
    } finally {
        Pop-Location
    }

    # ---- 7. copy output to project libs/ ----

    #$dest_libs = Join-Path $MYDIR "libs"
    $dest_libs = [System.IO.Path]::Combine($MYDIR, "V2rayNG", "app", "libs")
    Write-Step "Copying output .so files to $dest_libs ..."

    if (-not (Test-Path $dest_libs)) {
        New-Item -ItemType Directory -Path $dest_libs | Out-Null
    }

    # Clean old .so files before copying new ones
    $old_so = Get-ChildItem -Recurse -Path $dest_libs -Filter "libhev-socks5-tunnel.so" -ErrorAction SilentlyContinue
    if ($old_so) {
        $old_so | Remove-Item -Force
    }

    Copy-Item -Recurse -Path "$libs_out\*" -Destination $dest_libs -Force

    # Print summary
    Write-Step "Build completed. Output:"
    Get-ChildItem -Recurse -Path $dest_libs -Filter "*.so" | ForEach-Object {
        $size = "{0:N0}" -f ($_.Length / 1KB)
        Write-Host "  $($_.Directory.Name)/$($_.Name)  ($size KB)"
    }

} finally {
    # ---- 8. clean up temp directory ----
    if (Test-Path $TMPDIR) {
        Write-Step "Cleaning up temp dir: $TMPDIR"
        Remove-Item -Recurse -Force $TMPDIR -ErrorAction SilentlyContinue
    }
}
