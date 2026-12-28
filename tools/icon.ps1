#requires -Version 5.1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

# Draw directly at each Windows shell size. The open bowl and separated
# tach-red leg keep the silhouette clear even in the notification area.
function New-Frame([int] $Size) {
    $bitmap = [Drawing.Bitmap]::new($Size, $Size)
    $g = [Drawing.Graphics]::FromImage($bitmap)
    $tile = [Drawing.Drawing2D.GraphicsPath]::new()
    $letter = [Drawing.Drawing2D.GraphicsPath]::new()
    $graphite = [Drawing.Drawing2D.LinearGradientBrush]::new(
        [Drawing.Point]::new(0, 0), [Drawing.Point]::new(32, 256),
        [Drawing.Color]::FromArgb(51, 55, 62), [Drawing.Color]::FromArgb(18, 20, 25))
    $edge = [Drawing.Pen]::new([Drawing.Color]::FromArgb(92, 158, 165, 176), 2)
    $white = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(247, 248, 245))
    $red = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(255, 55, 64))
    $stream = [IO.MemoryStream]::new()
    try {
        $g.SmoothingMode = 'AntiAlias'
        $g.PixelOffsetMode = 'Half'
        $g.ScaleTransform($Size / 256.0, $Size / 256.0)
        $tile.AddArc(5, 5, 108, 108, 180, 90)
        $tile.AddArc(143, 5, 108, 108, 270, 90)
        $tile.AddArc(143, 143, 108, 108, 0, 90)
        $tile.AddArc(5, 143, 108, 108, 90, 90)
        $tile.CloseFigure()
        $g.FillPath($graphite, $tile)
        $g.DrawPath($edge, $tile)

        $letter.AddLine(44, 204, 76, 52)
        $letter.AddLine(76, 52, 163, 52)
        $letter.AddBezier(163, 52, 201, 52, 216, 74, 208, 106)
        $letter.AddBezier(208, 106, 202, 133, 182, 147, 154, 147)
        $letter.AddLine(154, 147, 111, 147)
        $letter.AddLine(111, 147, 118, 115)
        $letter.AddLine(118, 115, 151, 115)
        $letter.AddBezier(151, 115, 171, 115, 176, 86, 156, 86)
        $letter.AddLine(156, 86, 109, 86)
        $letter.AddLine(109, 86, 84, 204)
        $letter.CloseFigure()
        $g.FillPath($white, $letter)
        $g.FillPolygon($red, [Drawing.Point[]] @(
            [Drawing.Point]::new(114, 159), [Drawing.Point]::new(164, 159),
            [Drawing.Point]::new(205, 204), [Drawing.Point]::new(153, 204)))
        # Classic BGRA DIBs also work with resource readers that predate PNG icons.
        $stride = 4 * $Size
        $maskStride = 4 * [int][Math]::Ceiling($Size / 32.0)
        $mask = [byte[]]::new($maskStride * $Size)
        $row = [byte[]]::new($stride)
        $dib = [IO.BinaryWriter]::new($stream)
        $dib.Write(40)
        $dib.Write($Size)
        $dib.Write(2 * $Size)
        $dib.Write([uint16] 1)
        $dib.Write([uint16] 32)
        $dib.Write([byte[]]::new(24))
        $rect = [Drawing.Rectangle]::new(0, 0, $Size, $Size)
        $pixels = $bitmap.LockBits($rect, 'ReadOnly', 'Format32bppArgb')
        try {
            for ($y = 0; $y -lt $Size; $y++) {
                $ptr = [IntPtr]::Add($pixels.Scan0, ($Size - 1 - $y) * $pixels.Stride)
                [Runtime.InteropServices.Marshal]::Copy($ptr, $row, 0, $stride)
                $dib.Write($row)
                for ($x = 0; $x -lt $Size; $x++) {
                    if (!$row[4 * $x + 3]) {
                        $index = $y * $maskStride + ($x -shr 3)
                        $mask[$index] = $mask[$index] -bor (128 -shr ($x % 8))
                    }
                }
            }
            $dib.Write($mask)
        } finally {
            $bitmap.UnlockBits($pixels)
            $dib.Dispose()
        }
        return ,$stream.ToArray()
    } finally {
        foreach ($item in $stream, $red, $white, $edge, $graphite, $letter, $tile, $g, $bitmap) {
            $item.Dispose()
        }
    }
}

$assets = [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot '../assets'))
$sizes = 16, 20, 24, 32, 40, 48, 64, 96, 128, 256
$frames = foreach ($size in $sizes) { New-Frame $size }
$writer = [IO.BinaryWriter]::new([IO.File]::Create((Join-Path $assets.FullName 'redline.ico')))
try {
    $writer.Write([uint16] 0)
    $writer.Write([uint16] 1)
    $writer.Write([uint16] $sizes.Count)
    $offset = 6 + 16 * $sizes.Count
    for ($i = 0; $i -lt $sizes.Count; $i++) {
        $side = [byte] ($sizes[$i] % 256)
        $writer.Write([byte[]] ($side, $side, 0, 0))
        $writer.Write([uint16] 1)
        $writer.Write([uint16] 32)
        $writer.Write([uint32] $frames[$i].Length)
        $writer.Write([uint32] $offset)
        $offset += $frames[$i].Length
    }
    foreach ($frame in $frames) { $writer.Write([byte[]] $frame) }
} finally {
    $writer.Dispose()
}
