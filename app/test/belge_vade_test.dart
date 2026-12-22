import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ticari_mobil/core/belge_pdf.dart';
import 'package:ticari_mobil/core/bicim.dart';
import 'package:ticari_mobil/ekranlar/belge_paylas.dart';

import 'yardimci.dart';

/// Vade takibi ve fatura / ekstre PDF'i (demo veritabanıyla).
void main() {
  final islemler = <String>[];
  Uint8List? sonPdf;
  setUp(() {
    islemler.clear();
    sonPdf = null;
    BelgeIslemleri.testIcin = (islem, pdf, ad) async {
      islemler.add('$islem $ad');
      if (pdf.isNotEmpty) sonPdf = pdf;
    };
  });
  tearDown(() => BelgeIslemleri.testIcin = null);

  test('WhatsApp numarası Türkiye biçimine çevrilir', () {
    expect(BelgeIslemleri.whatsappNo('0532 123 45 67'), '905321234567');
    expect(BelgeIslemleri.whatsappNo('+90 (532) 123-45-67'), '905321234567');
    expect(BelgeIslemleri.whatsappNo('532 123 45 67'), '905321234567');
    expect(BelgeIslemleri.whatsappNo('0090 532 123 45 67'), '905321234567');
    expect(BelgeIslemleri.whatsappNo('123'), '');
    expect(BelgeIslemleri.whatsappAdresi('Merhaba ş', tel: '').toString(), startsWith('https://wa.me/?text=Merhaba'));
  });

  Future<int> cariAc(WidgetTester t, String kod, {String tel = '', int vade = 10}) async =>
      (await calistir(t, 'cari_kaydet', {
        'p': {'kod': kod, 'ad': 'Vade $kod', 'tur': 1, 'vade_gun': vade, 'tel1': tel}
      })) as int;

  Future<int> fatura(WidgetTester t, int cari, int gunOnce, double tutar, {String? vade}) async {
    final urun = ((await oku(t, '/api/stok'))['kayitlar'] as List).first['ref'];
    final tarih = isoTarih(DateTime.now().subtract(Duration(days: gunOnce)));
    return (await calistir(t, 'fatura_kaydet', {
      'p': {
        'tur': 8, 'tarih': tarih, 'cari_id': cari, if (vade != null) 'vade': vade,
        'satirlar': [
          {'urun_id': urun, 'birim': 'ADET', 'miktar': 1, 'fiyat': tutar, 'kdv_orani': 0}
        ]
      }
    })) as int;
  }

  testWidgets('Vade: tahsilat en eski vadeden düşer, vadesi geçen ana sayfada ve cari ekranında görünür', (t) async {
    await uygulamayiAc(t);
    final c = await cariAc(t, 'VD-1');
    final f1 = await fatura(t, c, 40, 100);
    await fatura(t, c, 2, 50);
    final d = await oku(t, '/api/fatura/$f1');
    expect(d['vade'], isoTarih(DateTime.now().subtract(const Duration(days: 30))));
    var v = await oku(t, '/api/vade/$c');
    expect(sayiOf(v['gecikmis']), 100);
    final kasa = ((await oku(t, '/api/kasa'))['kayitlar'] as List).first['ref'];
    await calistir(t, 'kasa_islem_kaydet', {
      'p': {'kasa_id': kasa, 'tur': 'tahsilat', 'tarih': isoTarih(DateTime.now()), 'tutar': 30, 'cari_id': c}
    });
    v = await oku(t, '/api/vade/$c');
    expect(sayiOf(v['gecikmis']), 70);
    expect(sayiOf(v['acik']), 120);
    final ozet = await oku(t, '/api/vade');
    expect((ozet['kayitlar'] as List).any((x) => x['ref'] == c && sayiOf(x['gecikmis']) == 70), isTrue);

    await geriVeYenile(t);
    await bul(t, find.textContaining('Vadesi geçen alacak'));
    await dokun(t, find.textContaining('Vadesi geçen alacak'));
    expect(find.text('Vadesi geçen alacaklar'), findsOneWidget);
    await bul(t, find.text('Vade VD-1'));
    await dokun(t, find.text('Vade VD-1'));
    await bul(t, find.text('Vade durumu'));
    expect(find.text('Vade durumu'), findsOneWidget);
    expect(find.textContaining('30 gün geçti'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Fatura PDF olarak indirilir, WhatsApp mesajı carinin telefonuna hazırlanır', (t) async {
    await uygulamayiAc(t);
    final c = await cariAc(t, 'PDF-1', tel: '0532 123 45 67');
    final f = await fatura(t, c, 0, 250);
    final no = (await oku(t, '/api/fatura/$f'))['fisno'];
    await dokun(t, find.text('Satış Faturaları'));
    await bul(t, find.text('Vade PDF-1'));
    await dokun(t, find.text('Vade PDF-1'));
    await dokun(t, find.byTooltip('Yazdır / paylaş'));
    await dokun(t, find.text('PDF indir'));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 500)));
    await bekle(t);
    expect(islemler.single, 'indir fatura-$no.pdf');
    expect(ascii.decode(sonPdf!.sublist(0, 4)), '%PDF');

    await dokun(t, find.byTooltip('Yazdır / paylaş'));
    await dokun(t, find.text('WhatsApp mesajı yaz'));
    expect(islemler.last, startsWith('whatsapp:https://wa.me/905321234567?text='));
    expect(Uri.decodeFull(islemler.last), contains('Sayın Vade PDF-1'));
    expect(t.takeException(), isNull);
  });

  testWidgets('Cari ekstresi PDF olarak paylaşılır', (t) async {
    await uygulamayiAc(t);
    final c = await cariAc(t, 'EKS-1');
    await fatura(t, c, 50, 80);
    await dokun(t, find.text('Cari Hesaplar'));
    await ara(t, 'Kod, unvan veya telefon ara', 'EKS-1');
    await dokun(t, find.text('Vade EKS-1'));
    await dokun(t, find.byTooltip('Ekstre yazdır / paylaş'));
    await dokun(t, find.text('PDF paylaş'));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 500)));
    await bekle(t);
    expect(islemler.single, 'paylas ekstre-EKS-1.pdf');
    expect(ascii.decode(sonPdf!.sublist(0, 4)), '%PDF');
  });

  testWidgets('Fatura PDF\'i Türkçe harflerle oluşur', (t) async {
    final pdf = await t.runAsync(() => faturaPdf({
          'tur_ad': 'Toptan Satış Faturası', 'fisno': 'SF-1', 'tarih': '2026-12-22', 'vade': '2027-01-21',
          'cari': 'Şükrü Öztürk Gıda', 'satirlar': [
            {'kod': 'Ç-1', 'ad': 'Çay İğdır', 'miktar': 2, 'birim': 'KOLİ', 'fiyat': 100, 'kdv_orani': 1, 'tutar': 200}
          ],
          'brut': 200, 'kdv': 2, 'net': 202,
        }, {'unvan': 'Midyatziv Ticaret', 'not': 'IBAN TR00'}));
    expect(ascii.decode(pdf!.sublist(0, 4)), '%PDF');
    expect(pdf.length, greaterThan(1000));
  });

  testWidgets('Fatura formunda vade seçilir, satış faturasında otomatik yazılır', (t) async {
    await uygulamayiAc(t);
    await dokun(t, find.text('Yeni işlem'));
    await dokun(t, find.text('Toptan satış faturası'));
    await bul(t, find.text('Otomatik: carinin vade günü kadar sonra'));
    expect(find.text('Otomatik: carinin vade günü kadar sonra'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

/// Ana sayfayı yeniden çizer.
Future<void> geriVeYenile(WidgetTester t) async {
  final s = t.state<State>(find.byWidgetPredicate((w) => w.runtimeType.toString() == 'AnaSayfa'));
  // ignore: invalid_use_of_protected_member
  s.setState(() {});
  await bekle(t);
}
