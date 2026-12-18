@echo off
rem ============================================================
rem  1_kutuphaneler.bat icin ortak ayarlar - kendi makinenize gore duzenleyin
rem  (derle.ps1 bu dosyayi kullanmaz; onun yollari parametre / yerel_ayarlar.ps1)
rem ============================================================
rem Calisma koku: bu betiklerin bulundugu klasorun bir ustu (= depo klasoru)
for %%I in ("%~dp0..") do set "KOK=%%~fI"
set "LIBS=%KOK%\libs"
set "PREFIX=%LIBS%\prefix"

set "VCVARS=C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
rem PATH'te ise sadece ad yeterli
set "CMAKE=cmake"
