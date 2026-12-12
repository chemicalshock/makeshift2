# Git Bash can emulate ln -s by copying. Require a real directory junction.
windows_link() {
    native_source=$(cygpath -aw "$1")
    native_link=$(cygpath -aw "$2")
    MS_SOURCE="$native_source" MS_LINK="$native_link" powershell.exe -NoProfile -NonInteractive -Command '
        $ErrorActionPreference = "Stop"
        $item = Get-Item -LiteralPath $env:MS_LINK -Force -ErrorAction SilentlyContinue
        $created = $false
        if (!$item) {
            $item = New-Item -ItemType Junction -Path $env:MS_LINK -Target $env:MS_SOURCE
            $created = $true
        }
        if ($item.LinkType -ne "Junction" -or $item.Target[0] -ne $env:MS_SOURCE) {
            throw "Conflicting dependency junction at $env:MS_LINK"
        }
        if ($created) { "created" }
    '
}

