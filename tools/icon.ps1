#requires -Version 5.1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

# The showcase film's title card: a glowing R standing on the red line's waterline, drawn
# directly at each Windows shell size. Below 40 px the reflection and glow are dropped, and
# the R grows to fill the space.
function Get-Letter([single] $X, [single] $Y, [single] $Width, [single] $Height) {
    $path = [Drawing.Drawing2D.GraphicsPath]::new()
    $family = [Drawing.FontFamily]::new('Times New Roman')
    $path.AddString('R', $family, 1, 200, [Drawing.PointF]::new(0, 0), [Drawing.StringFormat]::GenericTypographic)
    $matrix = [Drawing.Drawing2D.Matrix]::new($path.GetBounds(), [Drawing.PointF[]] @(
        [Drawing.PointF]::new($X, $Y), [Drawing.PointF]::new($X + $Width, $Y),
        [Drawing.PointF]::new($X, $Y + $Height)))
    $path.Transform($matrix)
    $matrix.Dispose()
    $family.Dispose()
    return $path
}

function Add-Glow($Graphics, $Path, [int] $Reach) {
    for ($width = $Reach; $width -ge 4; $width -= 4) {
        $pen = [Drawing.Pen]::new([Drawing.Color]::FromArgb(11, 255, 58, 44), $width)
        $pen.LineJoin = 'Round'
        $Graphics.DrawPath($pen, $Path)
        $pen.Dispose()
    }
}

function New-Frame([int] $Size) {
    $small = $Size -lt 40
    $bitmap = [Drawing.Bitmap]::new($Size, $Size)
    $g = [Drawing.Graphics]::FromImage($bitmap)
    $tile = [Drawing.Drawing2D.GraphicsPath]::new()
    $trace = [Drawing.Drawing2D.GraphicsPath]::new()
    $letter = if ($small) { Get-Letter 46 32 164 164 } else { Get-Letter 50 36 160 142 }
    $wine = [Drawing.Drawing2D.LinearGradientBrush]::new(
        [Drawing.Point]::new(0, -1), [Drawing.Point]::new(0, 257),
        [Drawing.Color]::FromArgb(22, 5, 9), [Drawing.Color]::FromArgb(66, 6, 19))
    $edge = [Drawing.Pen]::new([Drawing.Color]::FromArgb(120, 255, 96, 84), 2)
    $hot = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(255, 74, 62))
    $mirror = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(92, 226, 28, 40))
    # Two whole pixels at small sizes; a fixed share of the tile above that.
    $weight = if ($small) { 512.0 / $Size } else { [Math]::Max(9, 512.0 / $Size) }
    $pale = [Drawing.Pen]::new([Drawing.Color]::FromArgb(255, 222, 212), $weight)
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
        $g.FillPath($wine, $tile)
        $g.SetClip($tile)
        # Centre the line on a pixel boundary so its rows stay solid.
        $base = if ($small) { 210 } else { 187 }
        $y = [single] ([Math]::Round($base * $Size / 256.0) * 256.0 / $Size)
        $trace.AddLine([single] -8, $y, [single] 264, $y)
        if (!$small) {
            $state = $g.Save()
            $g.TranslateTransform(0, 2 * $y)
            $g.ScaleTransform(1, -1)
            $g.FillPath($mirror, $letter)
            $g.Restore($state)
            Add-Glow $g $letter 28
            Add-Glow $g $trace 24
        }
        $g.FillPath($hot, $letter)
        $g.DrawPath($pale, $trace)
        $g.ResetClip()
        $g.DrawPath($edge, $tile)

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
        foreach ($item in $stream, $pale, $hot, $mirror, $edge, $wine, $letter, $trace, $tile, $g, $bitmap) {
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
