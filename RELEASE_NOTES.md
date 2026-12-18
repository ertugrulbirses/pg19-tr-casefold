# Sürüm notları

## v19.0-tr1 — PostgreSQL 19.0 + tr-casefold (07.12.2026)

İlk 19 yayını. PostgreSQL **19.0** + `0001-tr-casefold.patch` (18.7 yamasından uyarlandı).

**Paket:** `pg19.0-tr-casefold-win64.zip` — 15,6 MB, içinde tek klasör `pg19\`, `.pdb`'siz.
SHA256 `1a26b62607e8e1469686a003361ab8b14cf7fd0ab373466fa9b86b6e25575423`

**Davranış 18.7 yamasıyla aynı:** harf duyarsız `=`, sıralama, btree/hash indeks, `LIKE`, regex;
Türkçe `İ`/`ı` → `i`; aksanlılar ayrı; `text = int4` operatörleri; `name` / `char(n)` / `bytea`
katlanmaz.

**19'a uyarlama:**
- `like_support.c`: 19'da `like_fixed_prefix` ikiye bölündü. Metin desenlerinde
  `pattern_fixed_prefix` artık harf duyarsız `like_fixed_prefix_ci`'yi çağırıyor; indeksli
  `LIKE 'abc%'` ve `~ '^abc'` sonuçları tam taramayla aynı.
- `system_functions.sql`: `text = int4` bloğu yeni dosya sonuna taşındı.

**Test:** `test\dogrulama.sql` 25/25 `ok` (16 ifade, 9 planlayıcı yolu, tekillik denemesi),
`tr-TR` yerel ayarlı yeni kümede.

**Üretim:** 05.12.2026'dan beri bir ERP veritabanı (~16 GB) yamalı 18.7'den `pg_upgrade --copy`
ile bu derlemeye geçti; kesinti ~10 dk, `pg_amcheck` temiz, gece `pg_dump` ve artırımlı
`pg_basebackup` yedekleri 19 ile sorunsuz.

**Derleme:** MSVC 19.44 (VS 2022), x64, meson/ninja. Statik: zlib, zstd, lz4, libxml2.
Kapalı: ICU, OpenSSL, LDAP, GSSAPI, NLS, PL/Perl, PL/Python, PL/Tcl, uuid, libxslt.

**Derleme betiği (`derle.ps1`):** sonraki küçük sürümler için `.\derle.ps1 -Surum 19.1` —
indir, SHA256 doğrula, yamayı kuru dene, derle, zip, test.
