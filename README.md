# Midyatziv Panel — web sitesi

Toptan ve perakende ticaret için stok, cari, alış/satış faturası, kasa/tahsilat ve raporlar.
Telefondan ve bilgisayardan tarayıcıyla, kullanıcı adı ve şifreyle kullanılır. Veriler Supabase'de durur.

```
Tarayıcı (Midyatziv Panel)  --HTTPS-->  Supabase (PostgreSQL + giriş)
Logo GO3 Start  --LogoAktarim.exe (yalnızca okur)-->  aktarım dosyası (.json)  --site: Logo'dan veri aktar-->  Supabase
```

- `app/` – web sitesinin kaynak kodu (Flutter web). `app/web/` sayfa iskeleti, `app/lib/` ekranlar.
- `supabase/` – veritabanı şeması ve fonksiyonları. SQL Editor'de sırayla 01, 02, 03, 04, 05, 06 çalıştırılır; 06'dan önce Supabase'de admin@ticari.app hesabı açılır
  (`04_guvenlik.sql` içine kendi kullanıcı adınızı yazın).
- `logo_aktarim/` – Logo verilerini bir kez siteye aktarmak için çift tıklanan Windows programı (`logo_aktarim/KURULUM.txt`).
- `.github/workflows/derle.yml` – `main` dalına her gönderimde testleri çalıştırır, siteyi ve Logo Aktarım programını derler.
  Derlenen site `gh-pages` dalına konur ve GitHub Pages ile yayınlanır: https://mehmetvail1.github.io/midyatziv-panel/
  Logo Aktarım programı (`LogoAktarim.zip`) her sürümde `ciktilar` dalına konur.

Bütün proje bu depodadır (eskiden kaynak kod ayrı `ticari-mobil` deposundaydı).

Bilgisayarda deneme: `cd app && flutter run -d chrome --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
(ayarlar olmadan açılırsa demo moduyla örnek verilerle çalışır).

## Testler
- `cd app && flutter test` – ekran, işlem (ürün, cari, fatura, iptal, tahsilat) ve hesap testleri; demo veritabanıyla çalışır.
- `supabase/test/calistir.sh` – SQL fonksiyonlarını ve güvenlik kurallarını boş bir test veritabanında dener
  (gerçek Supabase'de çalıştırmayın).
- `python -m unittest discover -s logo_aktarim/test` – Logo Aktarım programı, sahte Logo verisiyle.
  Hepsi her derlemede otomatik çalışır.

## Sürümler
| Sürüm | İçerik |
|---|---|
| 0.1.0 – 0.5.0 | Android uygulaması dönemi (Logo'yu köprü servis üzerinden okuyan sürümler) |
| 0.6.0 | Supabase bulut veritabanı, kullanıcı girişi, koli/paket/adet birimleri, doğrudan fatura/kasa kaydı, Logo aktarımı |
| 0.9.0 | Vade takibi ve firma bilgileri (`07_vade.sql`, sonra 02 ve 03), fatura ve ekstre PDF / yazdırma / paylaşma |
| 0.8.0 | Yönetim panelinden kullanıcı ekleme / silme, yedek ve Logo aktarımı izinleri |
| 0.7.0 | Yönetici paneli: roller, kullanıcı izinleri, işlem günlüğü (`06_yonetim.sql`) |
| 0.6.9 | Geri yükleme düzeltmesi (Supabase WHERE koruması), ana sayfada Yedekleme kutusu |
| 0.6.8 | Bilgisayara şifreli yedek indirme ve geri yükleme (`05_yedek.sql`), Logo aktarım kontrol raporu |
| 0.6.5 | Koli / paket / adet girişi netleştirildi |
| 0.6.4 | Sitenin adı Midyatziv Panel oldu |
| 0.6.3 | Köprü servis yerine yalnızca aktarım dosyası üreten LogoAktarim.exe |
| 0.6.2 | Otomatik testler (ekranlar, işlemler, veritabanı); demo modunda kayıt ve ürün detayı hataları düzeltildi |
| 0.6.1 | Yalnızca web sitesi (Android/APK kaldırıldı); veri erişim güvenliği, parça parça Logo aktarımı, KDV dahil fiyat düzeltmeleri |
