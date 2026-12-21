import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ticari_mobil/core/demo_veri.dart';

import 'yardimci.dart';

/// Kullanıcının yaptığı işlemleri ekranlar üzerinden baştan sona dener (demo veritabanıyla).
void main() {
  Future<void> butonaBas(WidgetTester t, String yazi) async {
    final b = find.ancestor(of: find.text(yazi), matching: find.bySubtype<ButtonStyleButton>());
    await bul(t, b);
    t.widget<ButtonStyleButton>(b).onPressed!();
    await t.pump();
  }

  Future<int> urunKaydet(WidgetTester t, String kod) async => (await calistir(t, 'urun_kaydet', {
        'p': {
          'kod': kod, 'ad': 'Test $kod', 'kdv': 20, 'ana_birim': 'ADET',
          'birimler': [
            {'birim': 'ADET', 'barkod': '${kod}1'},
            {'birim': 'PAKET', 'carpan': 12, 'ic_birim': 'ADET', 'ic_adet': 12},
            {'birim': 'KOLI', 'carpan': 120, 'ic_birim': 'PAKET', 'ic_adet': 10},
          ],
          'fiyatlar': [
            {'tur': 'satis', 'liste': 'GENEL', 'birim': 'ADET', 'fiyat': 10},
            {'tur': 'alis', 'liste': 'GENEL', 'birim': 'ADET', 'fiyat': 6},
          ],
        }
      })) as int;

  Future<double> stok(WidgetTester t, int id) async => sayi((await oku(t, '/api/stok/$id'))['miktar']);

  testWidgets('Yeni ürün: koli / paket / adet birimleriyle kaydedilir', (t) async {
    await uygulamayiAc(t);
    await dokun(t, find.text('Yeni işlem'));
    await dokun(t, find.text('Yeni ürün'));
    await yaz(t, 'Ürün kodu *', 'tst-1');
    await yaz(t, 'Ürün adı *', 'Deneme Bisküvi');
    await butonaBas(t, 'Koli ve paket ekle');
    expect(find.text('Koli ve paket ekle'), findsNothing);
    await bul(t, find.widgetWithText(TextField, 'Kaç tane').at(0));
    await t.enterText(find.widgetWithText(TextField, 'Kaç tane').at(0), '12');
    await t.pump();
    expect(find.text('1 PAKET = 12 ADET'), findsOneWidget);
    await bul(t, find.widgetWithText(TextField, 'Kaç tane').at(1));
    await t.enterText(find.widgetWithText(TextField, 'Kaç tane').at(1), '10');
    await t.pump();
    expect(find.text('1 KOLİ = 10 PAKET = 120 ADET'), findsOneWidget);
    await bul(t, find.widgetWithText(TextField, 'Satış'));
    await t.enterText(find.widgetWithText(TextField, 'Satış').first, '12,50');
    await t.enterText(find.widgetWithText(TextField, 'Alış').first, '8');
    await t.pump();
    await dokun(t, find.text('Kaydet'));
    expect(find.text('Ürün kaydedildi.'), findsOneWidget);
    expect(t.takeException(), isNull);

    final l = await oku(t, '/api/stok', {'ara': 'TST-1'});
    final u = (l['kayitlar'] as List).single;
    final d = await oku(t, '/api/stok/${u['ref']}');
    final birimler = {for (final b in d['birimler']) b['birim']: sayi(b['carpan'])};
    expect(birimler, {'ADET': 1.0, 'PAKET': 12.0, 'KOLİ': 120.0});
    final koli = (d['birimler'] as List).firstWhere((b) => b['birim'] == 'KOLİ');
    expect([koli['ic_birim'], sayi(koli['ic_adet'])], ['PAKET', 10.0]);
    final satis = (d['fiyatlar'] as List).firstWhere((f) => f['tur'] == 'satis');
    expect(sayi(satis['fiyat']), 12.5);
  });

  testWidgets('Ürün kartı tekrar açılıp kaydedilince birimler ve fiyatlar bozulmaz', (t) async {
    await uygulamayiAc(t);
    final id = await urunKaydet(t, 'TST-2');
    await dokun(t, find.text('Stok / Ürünler'));
    await ara(t, 'Kod, ad veya barkod ara', 'TST-2');
    await dokun(t, find.text('Test TST-2'));
    await dokun(t, find.byTooltip('Ürün kartını düzenle'));
    await bul(t, find.text('1 KOLI = 10 PAKET = 120 ADET'));
    expect(find.text('1 KOLI = 10 PAKET = 120 ADET'), findsOneWidget);
    await dokun(t, find.text('Kaydet'));
    expect(t.takeException(), isNull);
    final d = await oku(t, '/api/stok/$id');
    expect({for (final b in d['birimler']) b['birim']: sayi(b['carpan'])}, {'ADET': 1.0, 'PAKET': 12.0, 'KOLI': 120.0});
    expect((d['fiyatlar'] as List).length, 2);
  });

  testWidgets('Logo\'dan içindeki birim bilgisi olmadan gelen ürün koli / paket olarak açılır', (t) async {
    await uygulamayiAc(t);
    final id = (await calistir(t, 'urun_kaydet', {
      'p': {
        'kod': 'TST-L', 'ad': 'Logo Ürünü', 'kdv': 20, 'ana_birim': 'ADET',
        'birimler': [
          {'birim': 'ADET'},
          {'birim': 'KOLI', 'carpan': 48},
          {'birim': 'PAKET', 'carpan': 6},
        ],
      }
    })) as int;
    await dokun(t, find.text('Stok / Ürünler'));
    await ara(t, 'Kod, ad veya barkod ara', 'TST-L');
    await dokun(t, find.text('Logo Ürünü'));
    await bul(t, find.text('1 KOLI = 8 PAKET = 48 ADET'));
    expect(find.text('1 KOLI = 8 PAKET = 48 ADET'), findsOneWidget);
    await dokun(t, find.byTooltip('Ürün kartını düzenle'));
    await bul(t, find.text('1 KOLI = 8 PAKET = 48 ADET'));
    expect(find.text('1 KOLI = 8 PAKET = 48 ADET'), findsOneWidget);
    await dokun(t, find.text('Kaydet'));
    expect(t.takeException(), isNull);
    final d = await oku(t, '/api/stok/$id');
    expect({for (final b in d['birimler']) b['birim']: sayi(b['carpan'])}, {'ADET': 1.0, 'PAKET': 6.0, 'KOLI': 48.0});
  });

  testWidgets('Yeni cari hesap kaydedilir ve listede görünür', (t) async {
    await uygulamayiAc(t);
    await dokun(t, find.text('Yeni işlem'));
    await dokun(t, find.text('Yeni cari hesap'));
    await yaz(t, 'Cari kodu *', 'M-900');
    await yaz(t, 'Unvan *', 'Deneme Market');
    await yaz(t, 'Şehir', 'Mardin');
    await dokun(t, find.text('Kaydet'));
    expect(find.text('Cari kart kaydedildi.'), findsOneWidget);
    await dokun(t, find.text('Cari Hesaplar'));
    await ara(t, 'Kod, unvan veya telefon ara', 'M-900');
    expect(find.text('Deneme Market'), findsOneWidget);
  });

  testWidgets('Satış faturası koli birimiyle kesilir, stok adede çevrilerek düşer', (t) async {
    await uygulamayiAc(t);
    final id = await urunKaydet(t, 'TST-3');
    final once = await stok(t, id);
    await dokun(t, find.text('Yeni işlem'));
    await dokun(t, find.text('Toptan satış faturası'));
    await dokun(t, find.text('Cari hesap'));
    await dokun(t, find.byType(ListTile).first);
    await dokun(t, find.text('Ürün ekle'));
    await ara(t, 'Kod, ad veya barkod ara', 'TST-3');
    await dokun(t, find.text('Test TST-3'));
    expect(find.text('Hangi birimle giriyorsunuz?'), findsOneWidget);
    await dokun(t, find.widgetWithText(ChoiceChip, 'KOLI'));
    expect(find.text('1 KOLI = 10 PAKET = 120 ADET'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Miktar (KOLI)'), '2');
    await t.pump();
    expect(find.text('2 KOLI = 240 ADET'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Miktar (KOLI)'), '1,5');
    await t.pump();
    expect(find.text('1,5 KOLI = 180 ADET (1 KOLI 5 PAKET)'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Miktar (KOLI)'), '2');
    await t.pump();
    // Kartta ADET satış fiyatı 10 TL; koli fiyatı 120 × 10 olarak önerilmeli
    expect(find.widgetWithText(TextField, '1200'), findsOneWidget);
    await dokun(t, find.text('Tamam'));
    expect(find.textContaining('Genel toplam'), findsOneWidget);
    await dokun(t, find.text('Kaydet'));
    expect(find.text('Fatura kaydedildi.'), findsOneWidget);
    expect(t.takeException(), isNull);
    expect(await stok(t, id), once - 240);
  });

  testWidgets('Alış faturası: listede olmayan tedarikçi ve ürün faturadan açılır, koli ile girilir', (t) async {
    await uygulamayiAc(t);
    await dokun(t, find.text('Yeni işlem'));
    await dokun(t, find.text('Alış (satınalma) faturası'));
    // Tedarikçi listede yok: aranan unvanla yeni cari açılır, kod addan önerilir.
    await dokun(t, find.text('Cari hesap'));
    await ara(t, 'Kod, unvan veya telefon ara', 'Yıldız Gıda Toptan');
    await dokun(t, find.text('Yeni cari'));
    expect(find.widgetWithText(TextField, 'YILDIZ-GIDA-TOPTAN'), findsOneWidget);
    await dokun(t, find.text('Kaydet'));
    expect(find.text('YILDIZ-GIDA-TOPTAN  Yıldız Gıda Toptan'), findsOneWidget);
    final cl = await oku(t, '/api/cari', {'ara': 'YILDIZ-GIDA-TOPTAN'});
    expect(((cl['kayitlar'] as List).single as Map)['tur'], anyOf(2, '2', null));

    // Ürün listede yok: aranan adla yeni ürün açılır, koli ve paket tanımlanır.
    await dokun(t, find.text('Ürün ekle'));
    await ara(t, 'Kod, ad veya barkod ara', 'Susamlı Kraker');
    await dokun(t, find.text('Yeni ürün'));
    expect(find.widgetWithText(TextField, 'SUSAMLI-KRAKER'), findsOneWidget);
    final b = find.ancestor(of: find.text('Koli ve paket ekle'), matching: find.bySubtype<ButtonStyleButton>());
    await bul(t, b);
    t.widget<ButtonStyleButton>(b).onPressed!();
    await t.pump();
    await bul(t, find.widgetWithText(TextField, 'Kaç tane').at(0));
    await t.enterText(find.widgetWithText(TextField, 'Kaç tane').at(0), '12');
    await t.pump();
    await bul(t, find.widgetWithText(TextField, 'Kaç tane').at(1));
    await t.enterText(find.widgetWithText(TextField, 'Kaç tane').at(1), '10');
    await t.pump();
    await dokun(t, find.text('Kaydet'));
    // Satır en büyük birimle (KOLİ) açılır.
    expect(find.text('Hangi birimle giriyorsunuz?'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Miktar (KOLİ)'), '3');
    await t.pump();
    expect(find.text('3 KOLİ = 360 ADET'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Birim fiyat'), '480');
    await t.pump();
    await dokun(t, find.text('Tamam'));
    await dokun(t, find.text('Kaydet'));
    expect(find.text('Fatura kaydedildi.'), findsOneWidget);
    expect(t.takeException(), isNull);
    final ul = await oku(t, '/api/stok', {'ara': 'SUSAMLI-KRAKER'});
    final u = (ul['kayitlar'] as List).single as Map;
    expect(sayi(u['miktar']), 360);
  });

  testWidgets('Yalnız adet olan ürüne fatura satırından koli tanımlanır', (t) async {
    await uygulamayiAc(t);
    final id = (await calistir(t, 'urun_kaydet', {
      'p': {'kod': 'TST-ADET', 'ad': 'Tek Adet Ürün', 'kdv': 20, 'ana_birim': 'ADET', 'birimler': [{'birim': 'ADET'}]}
    })) as int;
    await dokun(t, find.text('Yeni işlem'));
    await dokun(t, find.text('Alış (satınalma) faturası'));
    await dokun(t, find.text('Ürün ekle'));
    await ara(t, 'Kod, ad veya barkod ara', 'TST-ADET');
    await dokun(t, find.text('Tek Adet Ürün'));
    await dokun(t, find.text('Koli / paket tanımla'));
    final b = find.ancestor(of: find.text('Yalnızca koli ekle'), matching: find.bySubtype<ButtonStyleButton>());
    await bul(t, b);
    t.widget<ButtonStyleButton>(b).onPressed!();
    await t.pump();
    await bul(t, find.widgetWithText(TextField, 'Kaç tane'));
    await t.enterText(find.widgetWithText(TextField, 'Kaç tane'), '24');
    await t.pump();
    await dokun(t, find.text('Kaydet'));
    expect(find.text('Hangi birimle giriyorsunuz?'), findsOneWidget);
    await dokun(t, find.widgetWithText(ChoiceChip, 'KOLİ'));
    await t.enterText(find.widgetWithText(TextField, 'Miktar (KOLİ)'), '2');
    await t.pump();
    expect(find.text('2 KOLİ = 48 ADET'), findsOneWidget);
    await dokun(t, find.text('Tamam'));
    expect(find.textContaining('2 KOLİ'), findsWidgets);
    expect(t.takeException(), isNull);
    final d = await oku(t, '/api/stok/$id');
    expect({for (final x in d['birimler']) x['birim']: sayi(x['carpan'])}, {'ADET': 1.0, 'KOLİ': 24.0});
  });

  testWidgets('Perakende satış KDV dahil ve peşin: toplam ve kasa doğru', (t) async {
    await uygulamayiAc(t);
    final id = await urunKaydet(t, 'TST-4');
    final stokOnce = await stok(t, id);
    final kasalar = (await oku(t, '/api/kasa'))['kayitlar'] as List;
    final kasaOnce = kasalar.fold<double>(0, (a, k) => a + sayi(k['bakiye']));
    await dokun(t, find.text('Yeni işlem'));
    await dokun(t, find.text('Perakende satış faturası'));
    await dokun(t, find.text('Cari hesap'));
    await dokun(t, find.byType(ListTile).first);
    await dokun(t, find.text('Ürün ekle'));
    await ara(t, 'Kod, ad veya barkod ara', 'TST-4');
    await dokun(t, find.text('Test TST-4'));
    // Kartta 10 TL KDV hariç; KDV dahil faturada 12 TL önerilmeli
    expect(find.widgetWithText(TextField, '12'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Miktar (ADET)'), '5');
    await t.pump();
    await dokun(t, find.text('Tamam'));
    expect(find.textContaining('60,00'), findsWidgets);
    await dokun(t, find.text('Kaydet'));
    expect(find.text('Fatura kaydedildi.'), findsOneWidget);
    final kasalar2 = (await oku(t, '/api/kasa'))['kayitlar'] as List;
    expect(kasalar2.fold<double>(0, (a, k) => a + sayi(k['bakiye'])), closeTo(kasaOnce + 60, 0.001));
    expect(await stok(t, id), stokOnce - 5);
  });

  testWidgets('Kasa yokken perakende fatura veresiye kaydedilir, faturadan kasa eklenir', (t) async {
    await uygulamayiAc(t);
    final geriKoy = DemoVeri.testKasalariBosalt();
    addTearDown(geriKoy);
    final id = await urunKaydet(t, 'TST-K');
    await dokun(t, find.text('Yeni işlem'));
    await dokun(t, find.text('Perakende satış faturası'));
    // Kasa olmadığı için peşin kapalı başlar; tutar cari hesaba yazılır.
    expect(find.text('Veresiye: tutar cari hesabın bakiyesine yazılır, ödeme sonra alınır'), findsOneWidget);
    await dokun(t, find.text('Cari hesap'));
    await dokun(t, find.byType(ListTile).first);
    await dokun(t, find.text('Ürün ekle'));
    await ara(t, 'Kod, ad veya barkod ara', 'TST-K');
    await dokun(t, find.text('Test TST-K'));
    await dokun(t, find.text('Tamam'));
    // Peşin açılınca kasa olmadığı söylenir ve faturadan kasa eklenir.
    await dokun(t, find.text('Peşin tahsil edildi (kasaya)'));
    expect(find.text('Henüz kasa tanımlı değil, bu yüzden kasa seçilemiyor.'), findsOneWidget);
    await dokun(t, find.text('Kasa ekle'));
    await t.enterText(find.widgetWithText(TextField, 'Kasa adı *'), 'Dükkan kasası');
    await dokun(t, find.text('Ekle'));
    // Kod boş bırakıldı: addan önerilir.
    expect(find.text('DUKKAN-KASASI  Dükkan kasası'), findsOneWidget);
    // Veresiye de kaydedilebilir.
    await dokun(t, find.text('Peşin tahsil edildi (kasaya)'));
    await dokun(t, find.text('Kaydet'));
    expect(find.text('Fatura kaydedildi.'), findsOneWidget);
    expect(t.takeException(), isNull);
    expect(id, isPositive);
  });

  testWidgets('Kasa varken faturadan yeni kasa eklenip seçilir', (t) async {
    await uygulamayiAc(t);
    await dokun(t, find.text('Yeni işlem'));
    await dokun(t, find.text('Perakende satış faturası'));
    await dokun(t, find.byTooltip('Yeni kasa'));
    await t.enterText(find.widgetWithText(TextField, 'Kasa adı *'), 'Şube kasası');
    await t.enterText(find.widgetWithText(TextField, 'Kasa kodu (boş bırakılabilir)'), '100.09');
    await dokun(t, find.text('Ekle'));
    expect(find.text('100.09  Şube kasası'), findsOneWidget); // yeni kasa seçilir
    expect((await oku(t, '/api/kasa'))['kayitlar'].any((k) => k['kod'] == '100.09'), isTrue);
  });

  testWidgets('Kasa işleminden adı verilerek yeni kasa eklenir ve seçilir', (t) async {
    await uygulamayiAc(t);
    await dokun(t, find.text('Yeni işlem'));
    await dokun(t, find.text('Masraf / gelir'));
    await dokun(t, find.byTooltip('Yeni kasa'));
    await t.enterText(find.widgetWithText(TextField, 'Kasa adı *'), 'Çarşı Şubesi');
    await dokun(t, find.text('Ekle'));
    expect(find.text('CARSI-SUBESI  Çarşı Şubesi'), findsOneWidget);
    // Aynı adla ikinci kasa: kod kendiliğinden -2 alır.
    await dokun(t, find.byTooltip('Yeni kasa'));
    await t.enterText(find.widgetWithText(TextField, 'Kasa adı *'), 'Çarşı Şubesi');
    await dokun(t, find.text('Ekle'));
    expect(find.text('CARSI-SUBESI-2  Çarşı Şubesi'), findsOneWidget);
    // Ad boşsa eklenmez.
    await dokun(t, find.byTooltip('Yeni kasa'));
    await dokun(t, find.text('Ekle'));
    expect(find.text('Kasa adını yazın'), findsOneWidget);
    await dokun(t, find.text('Vazgeç'));
    expect(t.takeException(), isNull);
  });

  testWidgets('Fatura iptal edilince listede İPTAL görünür ve stok geri gelir', (t) async {
    await uygulamayiAc(t);
    final id = await urunKaydet(t, 'TST-5');
    final cari = ((await oku(t, '/api/cari'))['kayitlar'] as List).first;
    final once = await stok(t, id);
    final fid = await calistir(t, 'fatura_kaydet', {
      'p': {
        'tur': 8, 'tarih': DateTime.now().toIso8601String().substring(0, 10), 'cari_id': cari['ref'],
        'satirlar': [
          {'urun_id': id, 'birim': 'PAKET', 'miktar': 3, 'fiyat': 100}
        ],
      }
    });
    expect(await stok(t, id), once - 36);
    await dokun(t, find.text('Satış Faturaları'));
    final kayit = find.textContaining(((await oku(t, '/api/fatura/$fid'))['fisno']) as String);
    await dokun(t, kayit);
    await dokun(t, find.byType(PopupMenuButton<String>));
    await dokun(t, find.text('İptal et'));
    await dokun(t, find.widgetWithText(FilledButton, 'İptal et'));
    expect(find.text('İPTAL EDİLDİ'), findsOneWidget);
    expect(await stok(t, id), once);
    await geri(t);
    expect(find.textContaining('İPTAL'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('Tahsilat kaydedilir, düzeltilir ve silinir; cari bakiye izler', (t) async {
    await uygulamayiAc(t);
    final cari = ((await oku(t, '/api/cari'))['kayitlar'] as List).first;
    final cariId = cari['ref'];
    Future<double> bakiye() async => sayi((await oku(t, '/api/cari/$cariId'))['bakiye']);
    final once = await bakiye();
    await dokun(t, find.text('Yeni işlem'));
    await dokun(t, find.text('Tahsilat'));
    await dokun(t, find.text('Cari hesap'));
    await ara(t, 'Kod, unvan veya telefon ara', '${cari['kod']}');
    await dokun(t, find.byType(ListTile).first);
    await yaz(t, 'Tutar (₺)', '1.250,50');
    await yaz(t, 'Açıklama', 'test tahsilat');
    await dokun(t, find.text('Kaydet'));
    expect(find.text('Kaydedildi.'), findsOneWidget);
    expect(await bakiye(), closeTo(once - 1250.50, 0.001));

    // Kasa ekranından aynı işlemi aç, tutarı değiştir, sonra sil
    await dokun(t, find.text('Kasa'));
    await dokun(t, find.byType(ListTile).at(1));
    await dokun(t, find.textContaining('test tahsilat'));
    await yaz(t, 'Tutar (₺)', '1000');
    await dokun(t, find.text('Kaydet'));
    expect(await bakiye(), closeTo(once - 1000, 0.001));
    await dokun(t, find.textContaining('test tahsilat'));
    await dokun(t, find.widgetWithText(OutlinedButton, 'Sil'));
    await dokun(t, find.widgetWithText(FilledButton, 'Sil'));
    expect(await bakiye(), closeTo(once, 0.001));
    expect(find.textContaining('test tahsilat'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
