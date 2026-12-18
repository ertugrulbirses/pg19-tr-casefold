@echo off
rem zlib 1.3.1 + zstd 1.5.7 + lz4 1.10.0 + libxml2 2.13.8 -> MSVC statik kutuphaneler
rem Kaynaklar %LIBS%\src\{zlib,zstd,lz4,libxml2} altina acilmis olmali.
setlocal
call "%~dp0ayarlar.bat"
call "%VCVARS%" >nul || goto hata

echo ===== zlib =====
"%CMAKE%" -S "%LIBS%\src\zlib" -B "%LIBS%\b\zlib" -G "NMake Makefiles" ^
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="%PREFIX%" -DZLIB_BUILD_EXAMPLES=OFF || goto hata
"%CMAKE%" --build "%LIBS%\b\zlib" --target install || goto hata

echo ===== zstd =====
"%CMAKE%" -S "%LIBS%\src\zstd\build\cmake" -B "%LIBS%\b\zstd" -G "NMake Makefiles" ^
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="%PREFIX%" ^
  -DZSTD_BUILD_PROGRAMS=OFF -DZSTD_BUILD_TESTS=OFF -DZSTD_BUILD_SHARED=OFF -DZSTD_BUILD_STATIC=ON || goto hata
"%CMAKE%" --build "%LIBS%\b\zstd" --target install || goto hata

echo ===== lz4 =====
"%CMAKE%" -S "%LIBS%\src\lz4\build\cmake" -B "%LIBS%\b\lz4" -G "NMake Makefiles" ^
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="%PREFIX%" ^
  -DBUILD_SHARED_LIBS=OFF -DBUILD_STATIC_LIBS=ON -DLZ4_BUILD_CLI=OFF || goto hata
"%CMAKE%" --build "%LIBS%\b\lz4" --target install || goto hata

echo ===== libxml2 =====
"%CMAKE%" -S "%LIBS%\src\libxml2" -B "%LIBS%\b\libxml2" -G "NMake Makefiles" ^
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="%PREFIX%" -DBUILD_SHARED_LIBS=OFF ^
  -DLIBXML2_WITH_ICONV=OFF -DLIBXML2_WITH_ICU=OFF -DLIBXML2_WITH_LZMA=OFF -DLIBXML2_WITH_ZLIB=OFF ^
  -DLIBXML2_WITH_PYTHON=OFF -DLIBXML2_WITH_PROGRAMS=OFF -DLIBXML2_WITH_TESTS=OFF ^
  -DLIBXML2_WITH_MODULES=OFF -DLIBXML2_WITH_HTTP=OFF -DLIBXML2_WITH_FTP=OFF || goto hata
"%CMAKE%" --build "%LIBS%\b\libxml2" --target install || goto hata

echo ===== TAMAM =====
exit /b 0
:hata
echo ===== HATA =====
exit /b 1
