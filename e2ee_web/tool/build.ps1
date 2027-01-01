# Run from any working directory. Only touches this package's generated output.
param([switch]$Check)
$ErrorActionPreference = 'Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    $output = if ($Check) { 'build/check' } else { 'build/web' }
    $assets = Join-Path $output 'assets'
    if (Test-Path -LiteralPath $assets -PathType Container) {
        # Some Windows installations mark generated asset folders read-only.
        $root = (Get-Location).Path
        $folders = @(Get-Item -LiteralPath $assets) + @(Get-ChildItem -LiteralPath $assets -Directory -Recurse -Force)
        foreach ($folder in $folders) {
            if (!$folder.FullName.StartsWith((Join-Path $root 'build')) -or
                ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw 'Unexpected asset folder'
            }
            if ($folder.Attributes -band [IO.FileAttributes]::ReadOnly) {
                $folder.Attributes = $folder.Attributes -band (-bnot [IO.FileAttributes]::ReadOnly)
            }
        }
    }
    flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'Could not resolve Web dependencies' }
    $target = if ($Check) { 'tool/check.dart' } else { 'lib/main.dart' }
    flutter build web --no-pub --no-web-resources-cdn --no-wasm-dry-run --dart-define=LOCAL_PREVIEW=true --target $target --output $output
    if ($LASTEXITCODE -ne 0) { throw 'Web build failed' }
} finally {
    Pop-Location
}
