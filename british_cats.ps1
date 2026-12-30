$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$PackUrl  = "https://github.com/rixivee/british-cats-pack/releases/download/v1.0/cats_win.zip"
$CacheDir = Join-Path $env:TEMP "british_cats_v1"
$ZipPath  = Join-Path $env:TEMP "british_cats_v1.zip"
$WavPath  = Join-Path $CacheDir "music.wav"

if (!(Test-Path $WavPath) -or !(Test-Path (Join-Path $CacheDir "cat_0.jpg"))) {
    New-Item -ItemType Directory -Force -Path $CacheDir | Out-Null
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) {
        & $curl.Source -fsSL $PackUrl -o $ZipPath
        if ($LASTEXITCODE -ne 0) { throw "Download failed ($LASTEXITCODE)" }
    } else {
        $wc = New-Object System.Net.WebClient
        $wc.DownloadFile($PackUrl, $ZipPath)
        $wc.Dispose()
    }

    $tar = Get-Command tar.exe -ErrorAction SilentlyContinue
    if ($tar) {
        & $tar.Source -xf $ZipPath -C $CacheDir
        if ($LASTEXITCODE -ne 0) {
            Expand-Archive -Path $ZipPath -DestinationPath $CacheDir -Force
        }
    } else {
        Expand-Archive -Path $ZipPath -DestinationPath $CacheDir -Force
    }
    Remove-Item $ZipPath -Force -ErrorAction SilentlyContinue
}

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
if (-not ("BCWin" -as [type])) {
    Add-Type @"
using System;
using System.Runtime.InteropServices;

public static class BCWin {
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int idx);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int idx, int val);

    public static void MaxVolume() {
        for (int i = 0; i < 50; i++) {
            keybd_event(0xAF, 0, 0, UIntPtr.Zero);
            keybd_event(0xAF, 0, 2, UIntPtr.Zero);
        }
    }

    public static void MakeClickThrough(IntPtr h) {
        int ex = GetWindowLong(h, -20);
        SetWindowLong(h, -20, ex | 0x80000 | 0x20 | 0x80 | 0x08000000);
    }
}
"@
}

[BCWin]::MaxVolume()
$player = New-Object System.Media.SoundPlayer($WavPath)
$player.PlayLooping()

$streams = New-Object System.Collections.Generic.List[System.IO.MemoryStream]
$cats = @(Get-ChildItem -Path $CacheDir -Filter "cat_*.jpg" | Sort-Object Name | ForEach-Object {
    $bytes = [System.IO.File]::ReadAllBytes($_.FullName)
    $ms = New-Object System.IO.MemoryStream(,$bytes)
    $streams.Add($ms)
    [System.Drawing.Bitmap]::new($ms)
})

if ($cats.Count -eq 0) {
    $player.Stop()
    $player.Dispose()
    throw "No cat images found in $CacheDir"
}

$vs = [System.Windows.Forms.SystemInformation]::VirtualScreen
$bmp = New-Object System.Drawing.Bitmap($vs.Width, $vs.Height)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'
$g.InterpolationMode = 'HighQualityBilinear'
$g.Clear([System.Drawing.Color]::Magenta)

$form = New-Object System.Windows.Forms.Form
$form.FormBorderStyle = 'None'
$form.StartPosition = 'Manual'
$form.Bounds = $vs
$form.TopMost = $true
$form.ShowInTaskbar = $false
$form.BackColor = [System.Drawing.Color]::Magenta
$form.TransparencyKey = [System.Drawing.Color]::Magenta

$pic = New-Object System.Windows.Forms.PictureBox
$pic.Dock = 'Fill'
$pic.BackColor = [System.Drawing.Color]::Magenta
$pic.Image = $bmp
$form.Controls.Add($pic)

$rng = New-Object System.Random
$script:count = 0
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 140
$timer.Add_Tick({
    $script:count++
    if ($script:count % 90 -eq 0) {
        $g.Clear([System.Drawing.Color]::Magenta)
    }
    $src = $cats[$rng.Next($cats.Count)]
    if ($src.Width -le 0) { return }
    $w = $rng.Next(170, 380)
    $h = [int]($w * $src.Height / $src.Width)
    $x = $rng.Next(0, $vs.Width)
    $y = $rng.Next(0, $vs.Height)
    $angle = $rng.Next(-26, 27)
    $g.TranslateTransform($x, $y)
    $g.RotateTransform($angle)
    $g.DrawImage($src, [int](-$w / 2), [int](-$h / 2), $w, $h)
    $g.ResetTransform()
    $pic.Invalidate()
})

$form.Add_Shown({
    [BCWin]::MakeClickThrough($form.Handle)
    $timer.Start()
})

$form.Show()
try {
    while ($form.Visible -and !$form.IsDisposed) {
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 15
    }
} finally {
    $timer.Stop()
    $timer.Dispose()
    $player.Stop()
    $player.Dispose()
    if (!$form.IsDisposed) { $form.Close(); $form.Dispose() }
    $g.Dispose()
    $bmp.Dispose()
    $cats | ForEach-Object { $_.Dispose() }
    $streams | ForEach-Object { $_.Dispose() }
}
