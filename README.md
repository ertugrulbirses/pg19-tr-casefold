# pg19-tr-casefold

**PostgreSQL 19 — harf duyarsız metin karşılaştırmalı (Türkçe İ/ı dahil) derleme yaması**

Bazı eski kurumsal uygulamalar, metin karşılaştırmasının büyük/küçük harf ayırmadığı yamalı bir
PostgreSQL 14 derlemesiyle (`XASDB_3.0.0`) dağıtılır. Standart PostgreSQL'de `'A' = 'a'` yanlış
döner; sorgular eksik sonuç verir, tekillik indeksleri farklı davranır. Bu yama aynı davranışı
**PostgreSQL 19** üzerinde kurar.

> Bu proje bağımsızdır; herhangi bir ERP üreticisiyle bağlantısı yoktur. Üreticiye ait hiçbir
> ikili dosya, şema veya kod içermez. Yalnızca PostgreSQL kaynağına uygulanan yamayı, derleme
> betiğini ve doğrulama testini içerir.

## Bu ne işe yarar?

- Yamalı PostgreSQL 14 ya da yamalı 18.7 üzerindeki bir uygulama veritabanını **19'a** taşımak.
- Uygulama koduna dokunmadan eski harf duyarsız davranışı korumak.
- 19'un her küçük sürümünü (19.1, 19.2 …) **tek komutla** derleyip sınamak: indir → SHA256 →
  yama → derle → zip → test, yaklaşık 10 dakika.

**Üretimde kullanılıyor:** 05.12.2026'dan beri bir ERP veritabanı (~16 GB) bu derlemeyle
çalışıyor. Yamalı 18.7'den `pg_upgrade --copy` ile, yaklaşık 10 dakikalık kesintiyle geçildi;
`pg_amcheck` temiz, gece yedekleri (pg_dump ve artırımlı `pg_basebackup`) 19 ile sorunsuz.

Hazır Windows paketi: **Releases** → `pg19.0-tr-casefold-win64.zip`. Kurulum ve geçiş adımları:
[KURULUM.md](KURULUM.md).

## Ne yapabilirim? (senaryolar)

| Durum | Ne yapılır |
|---|---|
| Yamalı 18.7 kullanıyorum, 19'a geçeceğim | Release zip'i → KURULUM.md **A** (`pg_upgrade`, reindex gerekmez, `pg_amcheck` şart) |
| Yamalı 14 (`XASDB_3.0.0`) kullanıyorum | KURULUM.md **B** (`pg_upgrade` + **zorunlu `reindexdb`**) |
| Standart PostgreSQL kullanıyorum | KURULUM.md **C** (`pg_dump` / `pg_restore`) |
| 19.1 çıktı, kendim derleyeceğim | `.\derle.ps1 -Surum 19.1` |
| Derleme yarıda kaldı | `.\derle.ps1 -Surum 19.1 -Adim derle`, ardından `-Adim zip`, `-Adim test` |
| Elimdeki derlemeyi yeniden sınamak | `.\derle.ps1 -Surum 19.0 -Adim test` |

## Davranış

- `=`, `<>`, `<`, `>`, `ORDER BY`, `DISTINCT`, `GROUP BY`, btree ve hash indeksleri aynı
  katlamayı kullanır; indeksli arama ile tam tarama aynı sonucu verir.
- Katlama kuralı: Unicode basit küçük harf + Türkçe `İ` (U+0130) ve `ı` (U+0131) → `i`.
- Aksanlılar ayrı kalır: `O ≠ Ö`, `S ≠ Ş`, `A ≠ Â`.
- `LIKE` / `NOT LIKE` ve düzenli ifadeler harf duyarsız. Planlayıcı bunu bilir; `text_pattern_ops`
  indeksli kolonlarda sonuç **eksik gelmez**.
- `text = int4` / `<>` operatörleri (metinsel: `'1' = 1` doğru, `'01' = 1` yanlış).
- `name`, `char(n)`, `bytea` katlanmaz (eski derlemeyle aynı; `name` katlansaydı katalog
  indeksleri bozulurdu).

## Yama

`patches/0001-tr-casefold.patch` — 7 dosya, +234 / −18. 18.7 yamasından uyarlandı:

| Dosya | Ne yapıyor | 19'da değişen |
|---|---|---|
| `include/utils/tr_casefold.h` | `tr_fold_text()` bildirimi | — |
| `backend/utils/adt/varlena.c` | katlama fonksiyonu; `=`, `<`, sıralama, `strpos` katlı | yalnız satır kayması |
| `backend/utils/adt/like.c` | LIKE harf duyarsız | satır kayması |
| `backend/utils/adt/regexp.c` | `~` harf duyarsız | — |
| `backend/access/hash/hashfunc.c` | hash join / hash indeks / hash gruplama katlı | — |
| `backend/utils/adt/like_support.c` | planlayıcı LIKE/regex ön ekini harf duyarsız çıkarır | **elle uyarlandı**: 19'da `like_fixed_prefix` ikiye bölündü; metin desenlerinde `pattern_fixed_prefix` içinden `like_fixed_prefix_ci` çağrılıyor |
| `backend/catalog/system_functions.sql` | `text = int4` / `<>` işleçleri | dosya sonu değişti, blok sona eklendi |

## Kaynaktan derleme (Windows, MSVC)

**Gerekenler:** Visual Studio 2022 Build Tools (C++), Git for Windows (`patch`, `tar`),
Strawberry Perl, Python + `meson` + `ninja`, `pkgconf`, `win_flex` / `win_bison`, CMake (yalnız
kütüphaneler için).

```text
<depo>\
  derle.ps1
  patches\0001-tr-casefold.patch
  test\dogrulama.sql
  build\1_kutuphaneler.bat, ayarlar.bat
  tools\                 win_flex.exe, win_bison.exe      (siz koyarsınız)
  libs\src\zlib|zstd|lz4|libxml2                          (siz açarsınız)
```

```powershell
build\1_kutuphaneler.bat          # bir kez: zlib, zstd, lz4, libxml2 -> libs\prefix (statik)
.\derle.ps1 -Surum 19.0           # indir, doğrula, yamala, derle, zip, test
```

- Çıktılar: `dist\pg19.0\`, `pg19.0-tr-casefold-win64.zip` (içinde tek klasör `pg19\`),
  `test_19.0.txt`, günlükler `derle_19.0.log` ve `derle_19.0_komut.log`.
- `meson` / `pkgconf` PATH'te değilse `-PyScr`, `-PkgConf` ile verin. Çalışma klasörü depodan
  ayrı olacaksa `-Kok D:\pgbuild`. Makineye özel yolları depo klasöründe `yerel_ayarlar.ps1`
  dosyasına yazabilirsiniz (git'e girmez), ör. `$Kok = 'D:\pgbuild'`.
- Yama önce **kuru** denenir; oturmazsa betik durur, kaynak ağacına dokunmaz ve tutmayan
  parçaları yazar.
- Son satır `TEST TAMAM` olmalı.

Statik bağlı: zlib, zstd, lz4, libxml2. Kapalı: ICU, OpenSSL, LDAP, GSSAPI, NLS, PL/Perl,
PL/Python, PL/Tcl, uuid, libxslt.

## Doğrulama

```powershell
psql -X -d <veritabanı> -f test\dogrulama.sql
```

16 ifade + 9 planlayıcı yolu (sıralı tarama, `text_pattern_ops` indeksi, btree, hash indeks,
hash join, hash `GROUP BY`) ve bir tekillik denemesi. Her satırda `durum = ok` olmalı, sonda
`NOTICE: ok: kesim1 tekillik ihlali verdi` yazmalı.

## Windows tuzakları (betikte çözüldü)

- **win_flex paralel çakışması:** ninja aynı anda birkaç `.l` dosyası işlerse hepsi
  `%TEMP%\~flex_out_main_N` kullanır → `error deleting file` ya da **bozuk `.c`**. Betik flex
  çıktılarını silip önce `-j1` ile üretir.
- **`pg_ctl start`'ı PowerShell borusuna bağlamayın** (`| Out-Null`, `*>>`): arka planda kalan
  postgres boru kolunu açık tutar, betik sonsuza dek bekler. `cmd /c "... >nul 2>&1"` ile başlatın.
- **Windows PowerShell 5 + `$ErrorActionPreference='Stop'`:** stderr'e yazılan her satır
  (`NOTICE: extension "amcheck" already exists` gibi) **hata** sayılır ve betik yarıda kalır.
  Yerel komutları `cmd /c "... >> log 2>&1"` ile çalıştırıp `%errorlevel%`'e bakın.
- **Yamayı boruyla vermeyin** (`Get-Content | patch`): baytlar bozulabilir → `patch -i dosya`.
- PowerShell'de `Cmd` adında fonksiyon yazmayın: adlar harf duyarsız, `cmd /c` kendini çağırır.

## Taşıma notları

- **Yamalı 18.7'den:** `pg_upgrade` uygundur; katlama ve sıralama aynıdır. Yine de geçişten sonra
  `pg_amcheck` çalıştırın; temiz değilse `reindexdb`.
- **Yamalı 14'ten (`XASDB_3.0.0`):** `pg_upgrade` kullanılabilir ama indeks sıralaması farklıdır:
  geçişten hemen sonra **`reindexdb` zorunlu**, ardından `pg_amcheck`.
- **Standart PostgreSQL'den `pg_upgrade` kullanmayın:** indeksler harf duyarlı kurulmuştur.
  `pg_dump` → `pg_restore` ile taşıyın. Yalnız harf büyüklüğüyle ayrışan tekil değerler
  (`KESIM1` / `KESİM1`) varsa önce temizleyin.
- `pg_upgrade` yeni bir sistem kimliği üretir: artırımlı `pg_basebackup` zincirine devam
  edilemez, geçişten sonra **yeni tam yedek** alın.
- Katlama her karşılaştırmada bellek ayırır; metin ağırlıklı sıralama ve birleştirmeler standart
  derlemeden biraz yavaştır.

19'un yenilikleri için PostgreSQL'in resmî sürüm notları:
<https://www.postgresql.org/docs/19/release-19.html>

## Lisans

[PostgreSQL License](LICENSE). Yama, PostgreSQL ile aynı lisansla dağıtılır.
