# PostgreSQL 19.x + tr-casefold yamasi - tek komutla derleme paketi (Windows, MSVC)
#
#   .\derle.ps1 -Surum 19.1            # indir -> sha256 -> ac -> yama -> derle -> kur -> zip -> test
#   .\derle.ps1 -Surum 19.1 -TestYok   # testi atla
#   .\derle.ps1 -Surum 19.1 -Adim test # yalniz test (dist zaten varsa)
#
# Yama 19.x kucuk surumlerinde (19.1, 19.2 ...) genelde aynen oturur. Oturmazsa betik
# DURUR ve hangi dosyanin hangi parcasinin tutmadigini yazar; kaynak agaci degismez.
#
# Gerekenler: VS 2022 BuildTools (C++), Git for Windows (patch/tar), Strawberry Perl, Python + meson/ninja,
# pkgconf, win_flex/win_bison (-Araclar), statik zlib/zstd/lz4/libxml2 (-Libs; build\1_kutuphaneler.bat uretir).
# Yollar bos birakilirsa PATH'ten bulunur. Makineye ozel yollar icin ayni klasore yerel_ayarlar.ps1 koyun
# (git'e girmez), ornek:  $Kok = 'D:\pgbuild'; $PyScr = 'C:\Python312\Scripts'
param(
    [Parameter(Mandatory)][string]$Surum,
    [string]$Kok     = '',   # calisma klasoru: indir\, postgresql-<surum>\, dist\, zip, test   (bos: depo klasoru)
    [string]$Libs    = '',   # statik kutuphane prefix'i (bos: <Kok>\libs\prefix)
    [string]$Araclar = '',   # win_flex.exe / win_bison.exe klasoru (bos: <Kok>\tools)
    [string]$PyScr   = '',   # meson.exe / ninja.exe klasoru (bos: PATH)
    [string]$PkgConf = '',   # pkgconf.exe (bos: PATH)
    [string]$VcVars  = 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat',
    [string]$GitBin  = 'C:\Program Files\Git\usr\bin',
    [string]$Perl    = 'C:\Strawberry\perl',
    [ValidateSet('hepsi', 'kaynak', 'derle', 'zip', 'test')][string]$Adim = 'hepsi',
    [switch]$TestYok,
    [int]$TestPort = 5499
)
$ErrorActionPreference = 'Stop'
$Paket   = $PSScriptRoot
$yerel   = Join-Path $Paket 'yerel_ayarlar.ps1'
if (Test-Path $yerel) { . $yerel }     # bos birakilan parametreleri makineye gore doldurur
function Bul([string]$ad) { $c = Get-Command $ad -ErrorAction SilentlyContinue; if ($c) { $c.Source } else { throw "$ad bulunamadi: PATH'e ekleyin ya da parametreyle verin" } }
if (-not $Kok)     { $Kok = $Paket }
if (-not $Libs)    { $Libs = Join-Path $Kok 'libs\prefix' }
if (-not $Araclar) { $Araclar = Join-Path $Kok 'tools' }
if (-not $PyScr)   { $PyScr = Split-Path (Bul 'meson.exe') }
if (-not $PkgConf) { $PkgConf = Bul 'pkgconf.exe' }
$Ana     = ($Surum -split '\.')[0]          # 19
$Yama    = Join-Path $Paket 'patches\0001-tr-casefold.patch'
$Kaynak  = Join-Path $Kok "postgresql-$Surum"
$Hedef   = Join-Path $Kok "dist\pg$Surum"
$Tar     = Join-Path $Kok "indir\postgresql-$Surum.tar.bz2"
$VCVARS  = $VcVars
$PKGCONF = $PkgConf
$Log     = Join-Path $Kok "derle_$Surum.log"          # adim ozeti
$KLog    = Join-Path $Kok "derle_${Surum}_komut.log"  # meson/ninja/initdb ham ciktisi
New-Item -ItemType Directory -Force -Path $Kok, (Split-Path $Tar) | Out-Null
function Yaz([string]$m) { $s = "{0:HH:mm:ss}  {1}" -f (Get-Date), $m; Write-Host $s; Add-Content $Log $s }
function Calistir([string]$c) {
    # vcvars ortamiyla gecici bir .bat icinde calistir (tirnak sorunu olmasin); cikti komut log'una
    $bat = Join-Path $Kok '_komut.bat'
    @(
        '@echo off'
        "call `"$VCVARS`" >nul || exit /b 91"
        'set "MSYS2_ARG_CONV_EXCL=*"'
        'set "MSYS_NO_PATHCONV=1"'
        "set `"PATH=$PyScr;$Araclar;$Perl\bin;$Perl\site\bin;%PATH%`""
        "set `"PKG_CONFIG=$PKGCONF`""
        "set `"PKG_CONFIG_PATH=$($Libs -replace '\\','/')/lib/pkgconfig`""
        "$c >> `"$KLog`" 2>&1"
        'exit /b %errorlevel%'
    ) | Set-Content $bat -Encoding Ascii
    & cmd.exe /c $bat
    if ($LASTEXITCODE -ne 0) { throw "komut basarisiz ($LASTEXITCODE): $c  -> ayrinti: $KLog" }
}

function Kaynak {
    if (-not (Test-Path $Tar)) {
        $url = "https://ftp.postgresql.org/pub/source/v$Surum/postgresql-$Surum.tar.bz2"
        Yaz "indiriliyor: $url"
        Invoke-WebRequest "$url.sha256" -OutFile "$Tar.sha256" -UseBasicParsing
        Invoke-WebRequest $url -OutFile $Tar -UseBasicParsing
    }
    if (Test-Path "$Tar.sha256") {
        $bek = ((Get-Content "$Tar.sha256" -Raw) -split '\s+')[0].ToLower()
        $ger = (Get-FileHash $Tar -Algorithm SHA256).Hash.ToLower()
        if ($bek -ne $ger) { throw "SHA256 tutmuyor: $ger (beklenen $bek)" }
        Yaz "sha256 dogru: $ger"
    }
    if (Test-Path $Kaynak) {
        $eski = "$Kaynak.eski_$(Get-Date -Format yyyyMMdd_HHmm)"
        Yaz "mevcut kaynak kenara aliniyor: $eski"; Rename-Item $Kaynak $eski
    }
    Yaz 'kaynak aciliyor'
    Push-Location $Kok; & "$GitBin\tar.exe" xjf ($Tar -replace '\\', '/' -replace '^C:', '/c'); Pop-Location
    if ($LASTEXITCODE -ne 0) { throw 'tar acilamadi' }
    Yaz 'yama deneniyor (kuru)'
    Push-Location $Kaynak
    # -i ile ver: PowerShell borusu Turkce/UTF-8 baytlari bozabilir
    $kuru = & "$GitBin\patch.exe" -p1 --dry-run -i $Yama 2>&1
    if ($LASTEXITCODE -ne 0) {
        Pop-Location
        $kuru | ForEach-Object { Yaz "   $_" }
        throw 'YAMA OTURMADI - yukaridaki FAILED parcalari elle uyarlanmali (kaynak agaci degismedi)'
    }
    & "$GitBin\patch.exe" -p1 --no-backup-if-mismatch -i $Yama *>> $KLog
    Pop-Location
    $kuru | Where-Object { $_ -match 'fuzz|offset' } | ForEach-Object { Yaz "   not: $_" }
    Yaz 'yama uygulandi'
}

function Derle {
    Push-Location $Kaynak
    try {
        if (-not (Test-Path 'build-zx\build.ninja')) {
            if (Test-Path 'build-zx') {
                $y = "build-zx.yarim_$(Get-Date -Format yyyyMMdd_HHmmss)"
                Yaz "yarim kalmis build-zx kenara aliniyor: $y"; Rename-Item 'build-zx' $y
            }
            Yaz 'meson setup'
            Calistir ("`"$PyScr\meson.exe`" setup build-zx --prefix=`"$Hedef`" --buildtype=release " +
                 '-Dzlib=enabled -Dlz4=enabled -Dzstd=enabled -Dlibxml=enabled -Dssl=none -Dicu=disabled ' +
                 '-Dreadline=disabled -Dlibxslt=disabled -Dnls=disabled -Dplperl=disabled -Dplpython=disabled ' +
                 '-Dpltcl=disabled -Ddocs=disabled -Dtap_tests=disabled -Dgssapi=disabled -Dldap=disabled ' +
                 '-Duuid=none -Dbonjour=disabled -Dselinux=disabled -Dsystemd=disabled -Dpam=disabled')
        }
        # win_flex paralel calisinca ayni gecici dosyada (%TEMP%\~flex_out_main_N) cakisir ve BOZUK .c
        # uretebilir. Bu yuzden .l -> .c hedefleri once silinip TEK is parcacigiyla (-j1) uretilir.
        $flex = @(Select-String -Path 'build-zx\build.ninja' -Pattern '^build ([^:|]+\.c): CUSTOM_COMMAND \S+\.l(\s|$)' |
                  ForEach-Object { $_.Matches[0].Groups[1].Value })
        foreach ($f in $flex) { $yol = Join-Path 'build-zx' $f; if (Test-Path $yol) { Remove-Item $yol -Force } }
        Yaz "flex uretimleri tek tek: $($flex.Count) dosya"
        Calistir ("`"$PyScr\ninja.exe`" -C build-zx -j1 " + ($flex -join ' '))
        Yaz 'ninja (derleme, ~4-10 dk)'
        Calistir "`"$PyScr\ninja.exe`" -C build-zx"
        Yaz 'meson install'
        Calistir "`"$PyScr\meson.exe`" install -C build-zx"
    } finally { Pop-Location }
    $v = & (Join-Path $Hedef 'bin\postgres.exe') --version
    Yaz "kuruldu: $Hedef  ($v)"
}

function Zip {
    $zip = Join-Path $Kok "pg$Surum-tr-casefold-win64.zip"
    $gec = Join-Path $Kok "_zip_$Surum"
    if (Test-Path $gec) { Remove-Item $gec -Recurse -Force }
    $ic = Join-Path $gec "pg$Ana"                       # zip icinde tek ust klasor: pg19\
    New-Item -ItemType Directory -Force -Path $gec | Out-Null
    Copy-Item $Hedef $ic -Recurse
    Get-ChildItem $ic -Recurse -Filter *.pdb | Remove-Item -Force
    # pgxs Makefile.global derleme makinesinin python yolunu tasir (kullanici adi) -> sade 'python3'
    $mg = Join-Path $ic 'lib\postgresql\pgxs\src\Makefile.global'
    if (Test-Path $mg) { (Get-Content $mg) -replace '^(PYTHON\s*=\s*).*$', '$1python3' | Set-Content $mg -Encoding Ascii }
    if (Test-Path $zip) { Remove-Item $zip -Force }
    Compress-Archive -Path $ic -DestinationPath $zip
    Remove-Item $gec -Recurse -Force
    Yaz ("zip: {0}  {1:N1} MB  sha256 {2}" -f $zip, ((Get-Item $zip).Length / 1MB), (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower())
}

function Test {
    $bin = Join-Path $Hedef 'bin'
    $veri = Join-Path $Kok "test_$Surum"
    if (Test-Path $veri) { Remove-Item $veri -Recurse -Force }
    Yaz "test kumesi: initdb tr-TR, port $TestPort"
    & "$bin\initdb.exe" -D $veri -U postgres -A trust -E UTF8 --locale=tr-TR --no-data-checksums *>> $KLog
    if ($LASTEXITCODE -ne 0) { throw 'initdb basarisiz' }
    # pg_ctl'yi PowerShell borusuna BAGLAMA: arka planda kalan postgres boru kolunu acik tutar,
    # betik sonsuza dek bekler. cmd icinden >nul ile baslat.
    & cmd.exe /c "`"$bin\pg_ctl.exe`" -D `"$veri`" -o `"-p $TestPort`" -l `"$veri\sunucu.log`" -w start >nul 2>&1"
    if ($LASTEXITCODE -ne 0) { throw "test sunucusu baslamadi: $veri\sunucu.log" }
    $env:PGCLIENTENCODING = 'UTF8'; [Console]::OutputEncoding = [Text.Encoding]::UTF8
    try {
        # Windows PowerShell 5: stderr'deki NOTICE ErrorAction Stop altinda HATA sayilir -> burada Continue
        $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
        $sonuc = & "$bin\psql.exe" -X -p $TestPort -U postgres -d postgres -v ON_ERROR_STOP=1 -f (Join-Path $Paket 'test\dogrulama.sql') 2>&1
        $psqlKod = $LASTEXITCODE; $ErrorActionPreference = $eap
        if ($psqlKod -ne 0) { $sonuc += "HATA: psql cikis kodu $psqlKod" }
        $sonuc | ForEach-Object { "$_" } | Set-Content (Join-Path $Kok "test_$Surum.txt") -Encoding UTF8
        $sonuc | ForEach-Object { Write-Host "   $_" }
        $hata = @($sonuc | Where-Object { "$_" -match 'HATA|ERROR|FAIL' })
        if ($hata.Count -gt 0) { Yaz "TEST BASARISIZ: $($hata.Count) satir"; $hata | ForEach-Object { Yaz "   $_" }; exit 2 }
        Yaz 'TEST TAMAM: tum kontroller beklenen sonucu verdi'
    } finally {
        & "$bin\pg_ctl.exe" -D $veri -m fast -w stop *>> $KLog
    }
}

Yaz "=== PostgreSQL $Surum tr-casefold  adim=$Adim ==="
if ($Adim -in 'hepsi', 'kaynak') { Kaynak }
if ($Adim -in 'hepsi', 'derle')  { Derle }
if ($Adim -in 'hepsi', 'zip')    { Zip }
if (($Adim -eq 'hepsi' -and -not $TestYok) -or $Adim -eq 'test') { Test }
Yaz '=== BITTI ==='
