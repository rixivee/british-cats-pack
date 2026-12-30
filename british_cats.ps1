$PackUrl = "https://github.com/rixivee/british-cats-pack/releases/download/v1.0/cats_win.zip"
$CacheDir = Join-Path $env:TEMP "british_cats_v1"
$ZipPath  = Join-Path $env:TEMP "british_cats_v1.zip"

$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

if (!(Test-Path (Join-Path $CacheDir "music.wav")) -or !(Test-Path (Join-Path $CacheDir "cat_0.jpg"))) {
    New-Item -ItemType Directory -Force -Path $CacheDir | Out-Null
    Invoke-WebRequest -Uri $PackUrl -OutFile $ZipPath -UseBasicParsing
    Expand-Archive -Path $ZipPath -DestinationPath $CacheDir -Force
    Remove-Item $ZipPath -Force -ErrorAction SilentlyContinue
}

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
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

$cats = @(Get-ChildItem -Path $CacheDir -Filter "cat_*.jpg" | Sort-Object Name | ForEach-Object {
    $bytes = [System.IO.File]::ReadAllBytes($_.FullName)
    $ms = New-Object System.IO.MemoryStream(,$bytes)
    [System.Drawing.Bitmap]::new($ms)
})
$wavPath = Join-Path $CacheDir "music.wav"

if ($cats.Count -eq 0 -or !(Test-Path $wavPath)) {
    throw "Failed to load assets from $CacheDir"
}

[BCWin]::MaxVolume()
$player = New-Object System.Media.SoundPlayer($wavPath)
$player.PlayLooping()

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
$count = 0
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 140
$timer.Add_Tick({
    $script:count++
    if ($script:count % 90 -eq 0) {
        $g.Clear([System.Drawing.Color]::Magenta)
    }
    $src = $cats[$rng.Next($cats.Count)]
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
}
