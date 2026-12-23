@echo off
title Flash Bellek Araclari
net session >nul 2>&1
if %errorlevel% neq 0 (
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
set "SELF=%~f0"

:menu
cls
echo ===============================
echo     FLASH BELLEK ARACLARI
echo ===============================
echo  1. Gizlenen dosyalari geri getir (E:)
echo  2. Flash bellegi sil ve yeniden olustur
echo  3. Cikis
echo.
choice /c 123 /n /m "Seciminiz (1-3): "
if errorlevel 3 exit /b
if errorlevel 2 goto sifirla
goto goster

:goster
echo.
if not exist E:\ (
    echo E: surucusu bulunamadi. Flash bellegi takip tekrar deneyin.
    goto son
)

rem E: cikarilabilir surucu degilse onay iste
powershell -NoProfile -Command "if((Get-CimInstance Win32_LogicalDisk -Filter \"DeviceID='E:'\").DriveType -ne 2){exit 1}"
if errorlevel 1 (
    echo DIKKAT: E: cikarilabilir surucu olarak gorunmuyor.
    choice /c EH /m "Yine de devam edilsin mi"
    if errorlevel 2 goto son
)

echo Dosyalar gorunur yapiliyor, lutfen bekleyin...
attrib -s -h "E:\*.*" /s /d

echo.
if exist "E:\*.lnk" (
    echo Ana dizinde su kisayollar var:
    dir /b /a "E:\*.lnk"
    choice /c EH /m "Bu kisayollar silinsin mi"
    if not errorlevel 2 del /a /f /q "E:\*.lnk"
)

echo.
echo Islem tamamlandi.


:son
echo.
pause
goto menu

:sifirla
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:SELF); iex ($t -split '#PS#')[-1]"
goto son

#PS#
$maxGB = 256   # bundan buyuk USB diskler (harici HDD vb.) listelenmez

function Get-UsbDisk {
    Get-Disk | Where-Object {
        $_.BusType -eq 'USB' -and -not $_.IsBoot -and -not $_.IsSystem -and
        $_.Size -gt 0 -and $_.Size -le ($maxGB * 1GB)
    }
}

$diskler = @(Get-UsbDisk)
if ($diskler.Count -eq 0) { Write-Host "Uygun USB disk bulunamadi." -ForegroundColor Yellow; return }

Write-Host "`nTakili USB diskler:`n"
foreach ($d in $diskler) {
    $harf = (Get-Partition -DiskNumber $d.Number -ErrorAction SilentlyContinue |
             Where-Object DriveLetter | ForEach-Object { "$($_.DriveLetter):" }) -join ' '
    Write-Host ("  Disk {0}  |  {1}  |  {2:N1} GB  |  {3}" -f $d.Number, $d.FriendlyName, ($d.Size/1GB), $harf)
}

$secim = Read-Host "`nSilinecek disk numarasi (iptal icin Enter)"
$disk = $diskler | Where-Object { "$($_.Number)" -eq $secim.Trim() }
if (-not $disk) { Write-Host "Iptal edildi."; return }

Write-Host "`nDisk $($disk.Number) ($($disk.FriendlyName)) uzerindeki HER SEY silinecek!" -ForegroundColor Red
if ((Read-Host "Onaylamak icin SIL yazin") -cne 'SIL') { Write-Host "Iptal edildi."; return }

# Onay beklerken disk degismis mi kontrol et
$simdi = Get-UsbDisk | Where-Object { $_.Number -eq $disk.Number }
if (-not $simdi -or $simdi.UniqueId -ne $disk.UniqueId -or $simdi.Size -ne $disk.Size) {
    Write-Host "Disk degismis, islem durduruldu." -ForegroundColor Red; return
}

$dosya = Join-Path $env:TEMP 'flash_diskpart.txt'
@"
select disk $($disk.Number)
clean
convert mbr noerr
create partition primary
select partition 1
format quick fs=ntfs
active
assign noerr
exit
"@ | Set-Content -Path $dosya -Encoding ASCII

diskpart /s $dosya
$kod = $LASTEXITCODE
Remove-Item $dosya -ErrorAction SilentlyContinue

if ($kod -eq 0) { Write-Host "`nFlash bellek hazir." -ForegroundColor Green }
else { Write-Host "`nDiskpart hata verdi (kod $kod). Yukaridaki mesaji kontrol edin." -ForegroundColor Red }
