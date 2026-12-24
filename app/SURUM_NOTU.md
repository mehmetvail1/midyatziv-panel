## Midyatziv Panel 0.10.2 — Son yedeği kullanıcılar da görür

Veritabanında `06_yonetim.sql 02_islemler.sql 05_yedek.sql` yeniden çalıştırılır (veri silmez; yalnızca fonksiyonlar).

- **Ayarlar > Otomatik gece yedeği** artık kullanıcı hesaplarında da görünür.
- **Yeni izin "Son yedeğin zamanını görebilir"** (Yönetim > Kullanıcılar): başlangıçta açık; yönetici kullanıcı
  bazında kapatabilir. Yedek alma izninden ayrıdır, yedek almayı açmaz.
- Ekranda görünen sürüm artık doğru (0.10.1 yayınında 0.10.0 yazıyordu); bir test bunu denetliyor.

## Midyatziv Panel 0.10.1 — Son gece yedeğinin saati

Veritabanında `05_yedek.sql` yeniden çalıştırılır (yalnızca `yedek_durum` fonksiyonu; tablo ve veri değişmez).

- **Ayarlar > Otomatik gece yedeği:** son otomatik gece yedeğinin günü ve saati görünür (yedek izni olanlarda).
  Son yedek 30 saatten eskiyse uyarı çıkar. Aynı satır Bilgisayara yedek ekranında da var.
- Gece yedeği artık 03:00 yerine 02:17'de başlar.

## Midyatziv Panel 0.9.1 — Fatura listesinden indirme ve paylaşma

Veritabanı değişmedi.

- Fatura listesinde her satırın sağında menü düğmesi var: faturayı açmadan yazdır, PDF indir, PDF paylaş ve
  WhatsApp mesajı yaz.

## Midyatziv Panel 0.9.0 — Fatura ve ekstre PDF, yazdırma, paylaşma

Veritabanında `07_firma.sql 03_okuma.sql` çalıştırılır (yalnızca fonksiyon; tablo ve veri değişmez).

- **Fatura ve cari ekstresi:** yazdır, PDF indir, PDF paylaş (telefonda WhatsApp vb.), WhatsApp mesajı yaz (özet
  carinin telefonuna hazır yazılır, gönderen kullanıcıdır). Fatura ekranında ve cari ekranında yazıcı düğmesi.
- **Firma bilgileri** (Ayarlar > Firma bilgileri, yönetici): unvan, adres, telefon, e-posta, vergi dairesi / no
  ve alt not belgelerin başında ve altında görünür.
- Belgeler bilgi amaçlıdır, e-Fatura / e-Arşiv yerine geçmez.

## Midyatziv Panel 0.8.1 — Sade giriş sayfası

Veritabanı değişmedi.

- Giriş sayfasında yalnızca kullanıcı adı, şifre ve "Giriş yap" var; "Ayarlar / demo modu" bağlantısı kaldırıldı.
  Bağlantı bilgileri sitenin içinde olduğu için girişten önce ayar gerekmiyor. Demo modu, giriş yapan hesabın
  Ayarlar ekranında duruyor.

## Midyatziv Panel 0.8.0 — Kullanıcı ekleme, silme, yedek ve Logo izinleri

Veritabanında `06_yonetim.sql 02_islemler.sql 05_yedek.sql` yeniden çalıştırılır (veri silmez).

- **Kullanıcı ekle** (Yönetim > Kullanıcılar): kullanıcı adı (ör. ali -> ali@ticari.app), şifre ve izinler.
  Hesap onaylı açılır, kullanıcı hemen girebilir. Şifre yalnızca bcrypt özetiyle saklanır.
- **Kullanıcıyı sil:** hesap ve oturumları silinir; girdiği faturalar ve kayıtlar kalır, günlükte görünür.
  Yönetici hesabı silinmez.
- **Yeni izinler:** "Bilgisayara yedek alabilir" ve "Logo'dan veri aktarabilir". Başta kapalıdır, yönetici açar.
  İzni olan kullanıcı ana sayfada Yedekleme'yi, Ayarlar'da Logo aktarımını görür. Yedekten geri yükleme yalnızca
  yöneticidedir.

## Midyatziv Panel 0.7.5 — Demo modunda yönetici ekranları gizli

Veritabanı değişmedi.

- Demo modu yönetici gibi açılıyor, Yedekleme ve Yönetim kutuları görünüyordu. Artık demo kullanıcı rolüyle açılır;
  bu iki kutu (ve Ayarlar'daki yönetici satırları) yalnızca admin hesabıyla girilince görünür.

## Midyatziv Panel 0.7.4 — Kasa işleminden yeni kasa

Veritabanı değişmedi.

- Kasa işlemi ekranında (tahsilat, ödeme, masraf / gelir) kasa listesinin yanında "+" düğmesi var; eklenen kasa
  seçilmiş gelir.
- Yeni kasa penceresinde önce kasa adı yazılır; kod boş bırakılırsa addan önerilir (ör. "Çarşı Şubesi" ->
  CARSI-SUBESI, aynı kod varsa -2, -3 eklenir). Fatura ve Kasa ekranındaki kasa ekleme de böyle.

## Midyatziv Panel 0.7.3 — Faturadan yeni kasa, veresiye fatura

Veritabanı değişmedi.

- Veritabanında hiç kasa yokken perakende fatura "peşin" açık başlıyor, kasa seçilemediği için kaydedilemiyordu.
  Artık kasa yoksa fatura veresiye başlar; tutar cari hesabın bakiyesine yazılır.
- Peşin açıkken kasa listesinin yanında "Yeni kasa" düğmesi var; eklenen kasa seçilmiş gelir. Kasa yoksa
  "Kasa ekle" ve "Veresiye kaydet" düğmeleri görünür.
- Peşin düğmesinin altında, kapalıyken tutarın cari hesaba yazıldığı yazar.

## Midyatziv Panel 0.7.2 — Faturadan yeni cari ve yeni ürün

Veritabanı değişmedi.

- **Cari hesap seçerken "Yeni cari":** listede olmayan cari, aranan unvanla açılır; kod addan önerilir
  (ör. "Yıldız Gıda" -> YILDIZ-GIDA, aynı kod varsa -2, -3 eklenir). Alış faturasında tedarikçi, satışta müşteri
  olarak başlar. Kaydedilince faturaya seçilmiş gelir.
- **Malzeme seçerken "Yeni ürün":** listede olmayan ürün, aranan adla ürün kartında açılır; "Koli ve paket ekle"
  ile içindeki adetler yazılır. Kaydedilince satır en büyük birimle (ör. KOLİ) açılır; adet, paket veya koli seçilir.
- **Yalnız adet olan ürün:** fatura satırındaki "Koli / paket tanımla" ile ürün kartı açılır, kaydedince satır
  yeni birimlerle yeniden açılır.

## Midyatziv Panel 0.7.1 — Yönetici paneli yeniden açıldı

0.7.0 kısa süre geri alınmıştı; aynı özellikler geri geldi. Veritabanında `06_yonetim.sql 02_islemler.sql 05_yedek.sql`
yeniden çalıştırılır (veri silmez).

- Giriş ekranında sürüm numarası, ana sayfanın altında hesabın rolü (Yönetici / Kullanıcı) görünür; hangi sürümün
  açıldığı ve hangi hesapla girildiği buradan anlaşılır.
- Yönetici girişi: kullanıcı adı `admin`, şifre Supabase'de bu hesaba verilen şifre.

## Midyatziv Panel 0.7.0 — Yönetici paneli

Veritabanına `supabase/06_yonetim.sql` eklendi; `02_islemler.sql` ve `05_yedek.sql` güncellendi. Önce Supabase'de
`admin@ticari.app` hesabı açılır, sonra üçü birlikte çalıştırılır (veri silmez).

- **İki rol:** `admin@ticari.app` yöneticidir; önceden kullanılan hesap kullanıcı olur.
- **Yönetim** (yalnızca yönetici görür): kullanıcının girişini kapatıp açma, şifresini belirleme, son giriş zamanı,
  izinler (fiyat değiştirme, fatura iptal, fatura silme, kasa işlemi silme; başlangıçta hepsi açık) ve işlem günlüğü
  (kim, ne zaman, hangi ürün, fiyat, cari, kasa kartı, fatura ya da kasa işlemini ekledi, değiştirdi, sildi).
- İzinler veritabanında denetlenir: düğme gizlenmekle kalmaz, başka yoldan yapılan yazma da reddedilir.
- Yedekleme, geri yükleme ve Logo aktarımı yalnızca yöneticidedir.
- Geri yüklemeden önce şimdiki veriler aynı şifreyle ayrı bir dosyaya indirilir.
- Ürün kaydında fiyatlar yalnızca değiştiyse yeniden yazılır.

## Midyatziv Panel 0.6.9 — Geri yükleme düzeltmesi, Yedekleme menüsü

`supabase/05_yedek.sql` güncellendi (yalnızca fonksiyon; veri değişmez), canlıda yeniden çalıştırılır.

- "Yedekten geri yükle" canlı sitede "DELETE requires a WHERE clause" hatasıyla duruyordu (Supabase'in WHERE'siz
  silmeyi engelleyen koruması). Düzeltildi; hata sırasında veriler değişmemişti.
- Ana sayfaya **Yedekleme** kutusu eklendi; yedek ekranına hatırlatmayı beklemeden her zaman girilir.
- Veritabanı testlerine WHERE'siz DELETE/UPDATE denetimi eklendi.

## Midyatziv Panel 0.6.8 — Bilgisayara şifreli yedek ve Logo kontrol raporu

Veritabanına `supabase/05_yedek.sql` eklendi (yeni fonksiyonlar ve küçük bir `ayar` tablosu; veri silmez).

- **Ayarlar > Bilgisayara yedek > Yedeği bilgisayara indir:** site şifresi yeniden sorulur, sonra dosya için
  seçilen şifreyle bütün veriler tek bir `.mzy` dosyası olarak indirilir. Dosya AES-256 ile şifrelidir; şifre
  olmadan açılmaz, içinde hiçbir ürün, cari ya da tutar açık yazılmaz.
- **Yedekten geri yükle:** dosya ve şifresi seçilir, yedeğin tarihi ve kayıt sayıları gösterilir; onay ve site
  şifresiyle bütün veriler yedekteki haline döner. İşlem tek parça çalışır: bir hata olursa hiçbir şey değişmez.
- Son yerel yedek 7 günü geçince (ya da hiç alınmadıysa) ana sayfada hatırlatma görünür. Gece 03:00'teki
  otomatik yedek ayrıca devam eder.
- **Logo kontrol raporu:** LogoAktarim artık Logo'daki toplamları (ürün, cari, kasa sayısı, cari ve kasa
  bakiyeleri, stok toplamı, barkod ve fiyat sayısı) dosyaya yazar. Site aktarımdan sonra bunları kendi
  toplamlarıyla yan yana gösterir; "Aktarmadan karşılaştır" ile istenildiği zaman da bakılabilir.

## Midyatziv Panel 0.6.7 — Ayarlar hemen uygulanır

Veritabanında değişiklik yok.

- Ayarlar'da demo modunu açıp kapatıp Kaydet'e basınca ana sayfa hemen yeni ayarla açılır; sayfayı yenilemek
  gerekmez (demo açılınca örnek veriler, kapanınca giriş ekranı veya kendi verileriniz).

## Midyatziv Panel 0.6.6 — Bağlantı bilgileri gizlendi

Veritabanında değişiklik yok.

- Ayarlar ekranındaki "Bulut bağlantısı (Supabase)" bölümü (proje adresi ve anahtar) kaldırıldı. Bu bilgiler
  siteye gömülü gelir; artık ekranda görünmez ve değiştirilemez.
- Giriş ekranındaki düğmenin adı "Ayarlar / demo modu" oldu.

## Midyatziv Panel 0.6.5 — Koli / paket / adet

Veritabanında değişiklik yok.

- Ürün kartında **Koli ve paket ekle** düğmesi: PAKET ve KOLİ birimlerini sırasıyla ekler; her birimin
  içinde kaç tane olduğu yazılır ("1 PAKET içinde 12 ADET", "1 KOLİ içinde 10 PAKET") ve kart
  "1 KOLİ = 10 PAKET = 120 ADET" diye gösterir. Yalnızca koli ya da başka birim de eklenebilir.
- Bir birimin içindeki birim artık listedeki herhangi bir birim olabilir (önce koli, sonra paket
  eklenince de çalışır).
- Logo'dan "içinde" bilgisi olmadan gelen ürünlerde bu bilgi çarpanlardan bulunur.
- Faturada ürün eklerken "Hangi birimle giriyorsunuz?" sorulur (KOLİ / PAKET / ADET); girilen miktarın
  adet karşılığı ve koli-paket dökümü gösterilir.
- Stok kartında eldeki miktar koli / paket / adet olarak da gösterilir.

## Midyatziv Panel 0.6.4 — Yeni ad

- Sitenin adı "Ticari Mobil" yerine **Midyatziv Panel** oldu: tarayıcı sekmesi, giriş ekranı, üst başlık,
  ana ekrana eklenince görünen ad ve LogoAktarim programı. Site adresi ve veriler değişmedi.

## Ticari Mobil 0.6.3 — Logo Aktarım programı

Veritabanında değişiklik yok.

**Değişiklik**
- Telefon uygulaması için yazılmış köprü servis kaldırıldı. Yerine yalnızca Logo'dan siteye aktarım dosyası
  üreten **LogoAktarim.exe** geldi: çift tıklanır, ilk açılışta Logo'nun veritabanı bilgilerini sorar,
  aynı klasöre `siteye_aktarim_….json` dosyasını yazar. Port, anahtar, panel veya tarayıcı gerekmez.
  Logo'nun veritabanı yalnızca okunur.
- Sitede Ayarlar > Logo'dan veri aktar ekranındaki açıklama yeni programa göre güncellendi.

**Testler**
- Logo Aktarım programı sahte Logo verisiyle test edilir; ürettiği örnek dosya sitenin dosya okuma testinde
  ve veritabanı aktarım testinde de kullanılır.

## Ticari Mobil 0.6.2 — Testler ve demo modu düzeltmeleri

Veritabanında değişiklik yok; 0.6.1'in SQL dosyaları yeterli.

**Düzeltmeler**
- Demo modunda ürün, cari, fatura ve kasa kaydı yapılamıyordu ("Ürün kodu ve adı zorunlu" gibi hatalar); düzeltildi.
- Demo modunda ürün detayı açılırken ekran hata veriyordu; düzeltildi.
- Demo modunda iptal edilen faturalar da artık bulut sürümündeki gibi listede "İPTAL" olarak görünür.

**Testler**
- Ekran testleri: tüm ekranlar küçük telefon, telefon ve bilgisayar boyutunda açılıyor.
- İşlem testleri: koli/paket/adet birimli ürün açma ve düzeltme, cari açma, koli birimiyle satış
  (stok adede çevrilerek düşer), KDV dahil peşin perakende satış, fatura iptali, tahsilat düzeltme ve silme.
- Hesap testleri: sayı girişi, satır toplamları, Logo aktarım dosyasının okunması ve parçalara bölünmesi.
- Veritabanı testleri (supabase/test): fatura, stok, cari, kasa, iptal, Logo aktarımı ve güvenlik kuralları
  boş bir test veritabanında denenir. Her derlemede otomatik çalışır; bir test başarısız olursa sürüm yayınlanmaz.

## Ticari Mobil 0.6.1 — Web sitesi hata düzeltmeleri

**Önce veritabanını güncelleyin** (Supabase → SQL Editor, sırayla): `supabase/02_islemler.sql`,
`supabase/03_okuma.sql`, sonra kullanıcı adınızı yazarak `supabase/04_guvenlik.sql`.
Ardından Authentication ayarlarında yeni kayıtları ("Allow new users to sign up") kapatın.

**Değişiklik**
- Ticari Mobil artık yalnızca web sitesidir: Android uygulaması (APK) derlemesi ve imza dosyası kaldırıldı.

**Düzeltmeler**
- Güvenlik: verilere yalnızca yetkili kullanıcı erişir. Önceden sitedeki genel anahtarla hesap açabilen
  herkes tüm verileri görebilir ve değiştirebilirdi.
- Logo'dan aktarım parça parça yapılır; büyük dosyalar Supabase'in 8 saniyelik sorgu sınırına takılmaz.
  Aynı barkodun bir ürünün iki biriminde olması aktarımı durdurmaz. Başında BOM olan dosyalar da okunur.
- Faturada kart fiyatı KDV dahil kayıtlıysa KDV hariç faturaya KDV'siz yazılır (önceden KDV iki kez
  ekleniyordu); tersi de geçerli.
- Ürün kartını kaydetmek, Logo'dan gelen KDV dahil fiyatları artık KDV hariçe çevirmiyor.
- Ürün kartında yeni birim eklerken veya birim adını değiştirirken "içindeki birim" ekranda göründüğü gibi
  kaydedilir ("Miktarı girin" hatası gibi görünüp kaydedilememe sorunu giderildi).
- "1.250" gibi noktalı yazılan tutar ve miktarlar 1250 olarak okunur (önceden 1,25 oluyordu).
- Aynı birimi iki kez yazınca "Bu ürün kodu zaten kullanılıyor" yerine doğru uyarı çıkar.
- İptal edilen faturalar listede "İPTAL" olarak görünür, toplama girmez (önceden listeden kayboluyordu).
- Bilgisayarda kullanım: fatura satırı düzenleme penceresinde "Satırı sil", kasa işleminde "Sil" düğmesi.
- Tarih seçici, eski tarihli bir kaydı açarken hata vermez.

## Ticari Mobil 0.6.0 — Kendi bulut veritabanı (Logo'dan bağımsız)

**Yeni**
- Supabase bulut veritabanı: telefondan ve bilgisayardan kullanıcı adı + şifre ile giriş
- Ürün kartı: koli / paket / adet gibi birimler ("1 KOLİ içinde 10 PAKET", "1 PAKET içinde 12 ADET"), her birime ayrı barkod ve fiyat (satış, toptan, alış), asgari stok
- Fatura: toptan/perakende satış, alış, hizmet, iadeler; satırda birim seçimi (koli, paket, adet), indirim, KDV dahil/hariç, peşin (kasa) seçeneği; düzenleme, iptal, silme
- Stok, cari bakiye ve kasa her faturada otomatik güncellenir (tek işlemde)
- Kasa: tahsilat, ödeme, masraf, gelir; yeni kasa tanımlama; işlemi düzenleme/silme
- Cari kart açma ve düzenleme; ürün kartı açma ve düzenleme
- Ana sayfada bugünün satış/kasa özeti ve asgari stok uyarısı
- Logo'dan aktarım: köprü servisin panelinden "Siteye aktarım dosyası" indirip Ayarlar → Logo'dan veri aktar ile yükleme

**Köprü servis**
- Aktarım Paneli'nde "Siteye aktarım dosyası indir" düğmesi
