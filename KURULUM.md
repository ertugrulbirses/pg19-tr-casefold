# Kurulum Kılavuzu

Bu kılavuz `pg19.0-tr-casefold-win64.zip` paketini bir Windows sunucusuna kurmayı ve mevcut
veritabanını 19'a taşımayı anlatır. Kaynaktan derlemek için README → "Kaynaktan derleme".

| Şu an elinizde ne var? | Yol | Kesinti |
|---|---|---|
| Yamalı PostgreSQL 18.7 | **A — `pg_upgrade`** (önerilen) | Dakikalar |
| Yamalı PostgreSQL 14 (`XASDB_3.0.0`) | **B — `pg_upgrade` + `reindexdb`** | Dakikalar + indeks yeniden kurulumu |
| Standart (yamasız) PostgreSQL | **C — `pg_dump` / `pg_restore`** | Saatler |
| Hiçbir şey, yeni kurulum | **D — Sıfırdan** | — |

> Bu derleme üretimde **A yoluyla** devreye alındı: yamalı 18.7'den `pg_upgrade --copy`,
> ~16 GB veri, `pg_upgrade` 6,7 dk, toplam uygulama kesintisi ~10 dk. Eski küme bozulmadan
> kaldı (geri dönüş = servis takası). `pg_amcheck` temiz çıktı. Aynı betikle önce test
> kopyasında prova yapıldı; üretime de öyle geçmenizi öneririz.

---

## 0. Her yol için ortak hazırlık

1. **Visual C++ 2015–2022 Yeniden Dağıtılabilir Paketi (x64)** kurulu olmalı (`VCRUNTIME140.dll`).
2. Paketin bütünlüğünü doğrulayın:
   ```powershell
   Get-FileHash .\pg19.0-tr-casefold-win64.zip -Algorithm SHA256
   # RELEASE_NOTES.md / Release sayfasındaki değerle aynı olmalı
   ```
3. Paketi açın. Zip'in içinde `pg19\` klasörü vardır. Örnekte hedef `C:\pg19`:
   ```powershell
   Expand-Archive .\pg19.0-tr-casefold-win64.zip -DestinationPath C:\
   C:\pg19\bin\postgres.exe --version        # postgres (PostgreSQL) 19.0
   ```
4. Bütün işlemleri **yönetici PowerShell** ile yapın.

---

## A. Yamalı 18.7'den geçiş (`pg_upgrade`)

Örnek yollar:

| | Eski (18.7) | Yeni (19) |
|---|---|---|
| Program | `C:\pg18\bin` | `C:\pg19\bin` |
| Veri | `D:\pg18data` | `D:\pg19data` |
| Servis | `pg18` | `pg19` |

### A1. Eski kümeden üç bilgiyi okuyun

```sql
SELECT rolname FROM pg_roles WHERE oid = 10;           -- kurulum kullanıcısı
SHOW data_checksums;                                   -- 18.7 yamalı kümelerde genellikle off
SELECT datname, datcollate, pg_encoding_to_char(encoding)
  FROM pg_database WHERE datname NOT LIKE 'template%'; -- yerel ayar, kodlama
```

`pg_upgrade` bu üçünün yeni kümede **aynı** olmasını ister.

### A2. Yeni kümeyi kurun

```powershell
C:\pg19\bin\initdb.exe -D D:\pg19data -U <kurucu> -A trust -E UTF8 --locale=tr-TR --no-data-checksums
```

Eski kümede checksum açıksa `--no-data-checksums` yazmayın. `-A trust` yalnız geçiş süresi için;
A6'da eski `pg_hba.conf` kopyalanır.

### A3. Windows'a özgü iki hazırlık

1. **Eski veri klasörüne açık izin.** `pg_upgrade`'in çağırdığı `pg_ctl`, Administrators grubu
   düşürülmüş kısıtlı belirteçle çalışır; servisin (LocalSystem) yazdığı dosyalara yazamaz ve
   `postmaster.opts: Permission denied` hatası verir. Servisi durdurmadan önce:
   ```powershell
   $kim = (whoami).Trim()          # SSH oturumunda %USERDOMAIN% yanlış gelebilir, whoami kullanın
   icacls D:\pg18data /grant "${kim}:(OI)(CI)F" /T /C /Q
   ```
2. **Geçici yerel güven.** Eski küme yerelde parola istiyorsa (`md5` / `scram`), `pg_hba.conf`'u
   yedekleyip **başına** ekleyin, geçişten sonra geri koyun:
   ```text
   host all all 127.0.0.1/32 trust
   host all all ::1/128      trust
   ```

### A4. Uygulamayı ve eski servisi durdurun, önce denetleyin

```powershell
Stop-Service pg18
cd D:\gecis_calisma               # pg_upgrade günlüklerini buraya yazar
$env:PGHOSTADDR = '127.0.0.1'
$o = '-b','C:\pg18\bin','-B','C:\pg19\bin','-d','D:\pg18data','-D','D:\pg19data','-U','<kurucu>','-p','50432','-P','50433'
C:\pg19\bin\pg_upgrade.exe @o --check
```

`*Clusters are compatible*` görmeden devam etmeyin.

### A5. Yükseltin

```powershell
C:\pg19\bin\pg_upgrade.exe @o --copy --jobs 4
```

- `--copy` eski kümeye dokunmaz; geri dönüş için eski servisi yeniden başlatmak yeterli.
  Disk yetiyorsa bunu seçin.
- Bitince `delete_old_cluster.bat` üretilir. **Çalıştırmayın**; eski kümeyi ancak birkaç gün
  sorunsuz geçtikten sonra elle kaldırın.

### A6. Ayarları taşıyın, servisi kaydedin

```powershell
Copy-Item D:\pg18data\pg_hba.conf.yedek D:\pg18data\pg_hba.conf -Force   # A3.2'yi geri al
Copy-Item D:\pg18data\postgresql.conf      D:\pg19data\ -Force
Copy-Item D:\pg18data\postgresql.auto.conf D:\pg19data\ -Force
C:\pg19\bin\pg_ctl.exe register -N pg19 -D D:\pg19data -S auto -w
Set-Service pg18 -StartupType Manual
Start-Service pg19
```

### A7. İstatistik ve bütünlük

```powershell
$c = '--host=127.0.0.1','--port=5432','--username=<kurucu>'
C:\pg19\bin\vacuumdb.exe @c --all --analyze-in-stages --missing-stats-only
C:\pg19\bin\pg_amcheck.exe @c --all --install-missing --jobs=4
```

- `pg_upgrade` istatistikleri taşır; `--missing-stats-only` yalnız eksikleri toplar.
- `pg_amcheck` çıkış kodu **0** olmalı. `amcheck already exists` NOTICE'ı zararsızdır
  (bkz. README → Windows tuzakları: PowerShell 5 bunu hata sayabilir).
- Temiz değilse: `reindexdb --all --concurrently --jobs=4`, sonra `pg_amcheck` yeniden.

### A8. Asıl erişim ayarı ve yedekler

```powershell
Copy-Item D:\pg18data\pg_hba.conf D:\pg19data\ -Force
C:\pg19\bin\pg_ctl.exe reload -D D:\pg19data
```

- Yedek betiklerindeki `C:\pg18\bin` yollarını `C:\pg19\bin` yapın (`pg_dump` sürümü sunucuyla
  aynı ya da yeni olmalı).
- Artırımlı `pg_basebackup` kullanıyorsanız **yeni tam yedekle yeni zincir** başlatın: `pg_upgrade`
  sistem kimliğini değiştirir, eski zincire artırımlı eklenemez. `summarize_wal = on`
  `postgresql.conf` ile taşınmış olur.
- Uygulamayla bir duman testi: oturum açma (büyük/küçük harfli kullanıcı adı), `LIKE` araması,
  son kayıtlar.

### Geri dönüş

```powershell
Stop-Service pg19; Set-Service pg19 -StartupType Manual
Set-Service pg18 -StartupType Automatic; Start-Service pg18
```

Geçişten sonra 19'a yazılan veriler eski kümede **yoktur**.

---

## B. Yamalı 14'ten (`XASDB_3.0.0`)

A ile aynı adımlar (`-b` eski 14'ün `bin` klasörü). **Fark:** 14'ün indeks sıralaması bu
derlemeden farklıdır. A7'de `pg_amcheck`'ten **önce** bütün veritabanlarında indeksleri yeniden
kurun:

```powershell
C:\pg19\bin\reindexdb.exe @c --all --concurrently --jobs=4
```

Gerekçe: eski derlemenin metin indeksleri yeni sürümün sıralamasıyla uyuşmaz; yeniden kurulmazsa indeksli aramalar eksik sonuç verebilir.

## C. Standart PostgreSQL'den

`pg_upgrade` **kullanmayın**. Yeni kümeyi A2 gibi kurun, sonra:

```powershell
pg_dump -Fd -j 4 -Z zstd -f D:\dump\vt <kaynak bağlantı> <veritabanı>
C:\pg19\bin\createdb.exe -T template0 <veritabanı>
C:\pg19\bin\pg_restore.exe -j 4 -d <veritabanı> D:\dump\vt
```

Yalnız harf büyüklüğüyle ayrışan tekil değerler (`KESIM1` / `KESİM1`) `pg_restore`'da tekillik
hatası verir; önce temizleyin.

## D. Sıfırdan

A2 ile kümeyi kurun (yeni kurulumda checksum'ı açık bırakabilirsiniz: `--no-data-checksums`
yazmayın), `pg_ctl register` ile servis yapın, `test\dogrulama.sql` ile doğrulayın.
