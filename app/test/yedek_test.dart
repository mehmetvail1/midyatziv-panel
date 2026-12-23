import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ticari_mobil/core/yedek_dosyasi.dart';
import 'package:ticari_mobil/core/yetki.dart';
import 'package:ticari_mobil/ekranlar/yedek_ekrani.dart';

import 'yardimci.dart';

/// Bilgisayara yedek: indir -> verileri değiştir -> aynı dosyadan geri yükle (demo veritabanıyla).
void main() {
  // Geri yükleme yalnızca yöneticide; demo bu dosyada yönetici gibi açılır.
  setUp(() => Yetki.demoRol = 'admin');
  tearDown(() => Yetki.demoRol = 'kullanici');

  Future<void> islemBitsin(WidgetTester t, String metin) async {
    for (var i = 0; i < 40 && find.textContaining(metin).evaluate().isEmpty; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 250));
    }
    expect(find.textContaining(metin), findsOneWidget);
  }

  Future<void> sifreYaz(WidgetTester t, String etiket, String deger) async {
    await t.enterText(find.widgetWithText(TextField, etiket), deger);
    await t.pump();
  }

  Future<void> yedekEkraniniAc(WidgetTester t) async {
    await uygulamayiAc(t);
    t.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute(builder: (_) => const YedekEkrani()));
    await bekle(t);
  }

  testWidgets('Yedek indirilir, sonradan yapılan değişiklikler geri yüklemeyle geri alınır', (t) async {
    Uint8List? dosya;
    String? ad;
    final kaydedilen = <String>[];
    YedekDosyaIslemleri.sifreTuru = 1000;
    YedekDosyaIslemleri.kaydet = (a, b) async {
      kaydedilen.add(a);
      if (a.startsWith('midyatziv-yedek-')) {
        ad = a;
        dosya = b;
      }
    };
    await yedekEkraniniAc(t);
    expect(find.text('Henüz bilgisayara yedek alınmadı'), findsOneWidget);
    expect(find.text('Otomatik gece yedeği'), findsOneWidget);
    expect(find.textContaining(RegExp(r'Son yedek: .* 02:17 \((bugün|dün)\)$')), findsOneWidget);
    Future<int> sonra() async => ((await oku(t, '/api/cari', {'ara': 'SONRA-1'}))['kayitlar'] as List).length;
    expect(await sonra(), 0);

    await dokun(t, find.text('Yedeği bilgisayara indir'));
    await sifreYaz(t, 'Site şifreniz', 'site-sifre');
    await sifreYaz(t, 'Dosya şifresi (en az 8 karakter)', 'kisa');
    await sifreYaz(t, 'Dosya şifresi (tekrar)', 'kisa');
    await t.tap(find.text('İndir'));
    await t.pump();
    expect(find.text('Dosya şifresi en az 8 karakter olmalı.'), findsOneWidget);
    await sifreYaz(t, 'Dosya şifresi (en az 8 karakter)', 'gizli-yedek-1');
    await sifreYaz(t, 'Dosya şifresi (tekrar)', 'gizli-yedek-2');
    await t.tap(find.text('İndir'));
    await t.pump();
    expect(find.text('Dosya şifreleri aynı değil.'), findsOneWidget);
    await sifreYaz(t, 'Dosya şifresi (tekrar)', 'gizli-yedek-1');
    await t.tap(find.text('İndir'));
    await islemBitsin(t, 'Yedek indirildi');
    expect(ad, endsWith('.mzy'));
    expect(find.textContaining('Son yerel yedek: bugün'), findsOneWidget);
    // Dosyada ürün ya da cari adı açık yazı olarak bulunmaz
    final ham = utf8.decode(dosya!);
    expect(ham.contains('Yıldız Market'), isFalse);
    expect(ham.contains('Ayçiçek'), isFalse);

    // Yedekten sonra yeni cari açılır
    await calistir(t, 'cari_kaydet', {'p': {'kod': 'SONRA-1', 'ad': 'Yedekten Sonra Açılan', 'tur': 1}});
    expect(await sonra(), 1);

    YedekDosyaIslemleri.sec = () async => (ad!, dosya!);
    // Yanlış dosya şifresi
    await dokun(t, find.text('Yedekten geri yükle'));
    await sifreYaz(t, 'Dosya şifresi', 'yanlis-sifre');
    await t.tap(find.text('Aç'));
    await islemBitsin(t, 'Şifre yanlış');
    expect(await sonra(), 1);

    // Doğru şifre
    await dokun(t, find.text('Yedekten geri yükle'));
    await sifreYaz(t, 'Dosya şifresi', 'gizli-yedek-1');
    await t.tap(find.text('Aç'));
    for (var i = 0; i < 40 && find.text('Yedek geri yüklensin mi?').evaluate().isEmpty; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 250));
    }
    expect(find.textContaining('İçinde: 20 ürün'), findsOneWidget);
    // Onay kutusu ve site şifresi olmadan düğme çalışmaz
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Geri yükle')).onPressed, isNull);
    await t.tap(find.text('Anladım, geri yüklensin'));
    await sifreYaz(t, 'Site şifreniz', 'site-sifre');
    await t.tap(find.widgetWithText(FilledButton, 'Geri yükle'));
    await islemBitsin(t, 'Geri yükleme tamamlandı');
    expect(await sonra(), 0);
    // Geri yüklemeden önce şimdiki veriler ayrı bir dosyaya indirildi
    expect(kaydedilen.where((a) => a.startsWith('geri-yukleme-oncesi-')).length, 1);
    expect(find.textContaining('Geri yüklemeden önceki veriler'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('Şifreli yedek dosyası', () async {
    final veri = {
      'bicim': 'midyatziv-yedek', 'surum': 1, 'tarih': '2026-12-21T10:00:00Z',
      'sayilar': {'urun': 1, 'cari': 2, 'fatura': 3, 'kasa': 1, 'stok_hareket': 4, 'kasa_hareket': 1, 'cari_hareket': 2},
      'tablolar': {'urun': [{'id': 1, 'kod': 'GIZLI-URUN', 'ad': 'Çok Gizli Ürün', 'fiyat': 12.5}]},
    };
    final bayt = await yedekSifrele(veri, 'dogru-sifre', tur: 1000);
    expect(utf8.decode(bayt).contains('GIZLI-URUN'), isFalse);
    expect(await yedekCoz(bayt, 'dogru-sifre'), veri);
    expect(yedekDosyaTarihi(bayt), isNotNull);
    expect(yedekOzeti(veri), '1 ürün, 2 cari, 3 fatura, 1 kasa, 7 hareket');
    await expectLater(yedekCoz(bayt, 'yanlis-sifre'), throwsA(isA<YedekHatasi>()));
    // Dosyanın bir harfi değişirse açılmaz
    final j = jsonDecode(utf8.decode(bayt)) as Map<String, dynamic>;
    final v = base64Decode(j['veri'] as String)..[0] ^= 1;
    j['veri'] = base64Encode(v);
    await expectLater(yedekCoz(utf8.encode(jsonEncode(j)), 'dogru-sifre'),
        throwsA(isA<YedekHatasi>().having((e) => e.mesaj, 'mesaj', contains('Şifre yanlış'))));
    expect(() => yedekDosyaTarihi(utf8.encode('{"urunler":[]}')), throwsA(isA<YedekHatasi>()));
    // İki kez şifrelenen aynı veri farklı dosya üretir (rastgele tuz ve IV)
    expect(base64Encode(await yedekSifrele(veri, 'dogru-sifre', tur: 1000)), isNot(base64Encode(bayt)));
  });
}
