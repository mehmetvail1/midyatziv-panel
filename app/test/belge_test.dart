import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ticari_mobil/core/belge_pdf.dart';
import 'package:ticari_mobil/core/bicim.dart';
import 'package:ticari_mobil/ekranlar/belge_paylas.dart';

import 'yardimci.dart';

/// Fatura ve cari ekstresi PDF'i, yazdırma / paylaşma (demo veritabanıyla).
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

  Future<int> cariAc(WidgetTester t, String kod, {String tel = ''}) async =>
      (await calistir(t, 'cari_kaydet', {
        'p': {'kod': kod, 'ad': 'Belge $kod', 'tur': 1, 'tel1': tel}
      })) as int;

  Future<int> fatura(WidgetTester t, int cari, int gunOnce, double tutar) async {
    final urun = ((await oku(t, '/api/stok'))['kayitlar'] as List).first['ref'];
    final tarih = isoTarih(DateTime.now().subtract(Duration(days: gunOnce)));
    return (await calistir(t, 'fatura_kaydet', {
      'p': {
        'tur': 8, 'tarih': tarih, 'cari_id': cari,
        'satirlar': [
          {'urun_id': urun, 'birim': 'ADET', 'miktar': 1, 'fiyat': tutar, 'kdv_orani': 0}
        ]
      }
    })) as int;
  }

  testWidgets('Fatura PDF olarak indirilir, WhatsApp ile PDF gönderilir', (t) async {
    await uygulamayiAc(t);
    final c = await cariAc(t, 'PDF-1', tel: '0532 123 45 67');
    final f = await fatura(t, c, 0, 250);
    final no = (await oku(t, '/api/fatura/$f'))['fisno'];
    await dokun(t, find.text('Satış Faturaları'));
    await bul(t, find.text('Belge PDF-1'));
    await dokun(t, find.text('Belge PDF-1'));
    await dokun(t, find.byTooltip('Yazdır / paylaş'));
    await dokun(t, find.text('PDF indir'));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 500)));
    await bekle(t);
    expect(islemler.single, 'indir fatura-$no.pdf');
    expect(ascii.decode(sonPdf!.sublist(0, 4)), '%PDF');

    await dokun(t, find.byTooltip('Yazdır / paylaş'));
    await dokun(t, find.text('WhatsApp ile PDF gönder'));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 500)));
    await bekle(t);
    expect(islemler.last, startsWith('whatsapp:https://wa.me/905321234567?text='));
    expect(ascii.decode(sonPdf!.sublist(0, 4)), '%PDF'); // WhatsApp'a da PDF gider
    expect(Uri.decodeFull(islemler.last), contains('Sayın Belge PDF-1'));
    expect(t.takeException(), isNull);
  });

  testWidgets('Fatura listesinden açmadan PDF indirilir ve paylaşılır', (t) async {
    await uygulamayiAc(t);
    final c = await cariAc(t, 'LST-1');
    final f = await fatura(t, c, 0, 75);
    final no = (await oku(t, '/api/fatura/$f'))['fisno'];
    await dokun(t, find.text('Satış Faturaları'));
    final satir = find.ancestor(of: find.text('Belge LST-1'), matching: find.byType(ListTile));
    await bul(t, satir);
    await dokun(t, find.descendant(of: satir, matching: find.byTooltip('İndir / paylaş')));
    expect(find.text('Fatura'), findsNothing); // detay ekranı açılmadı
    await dokun(t, find.text('PDF indir'));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 500)));
    await bekle(t);
    expect(islemler.single, 'indir fatura-$no.pdf');
    expect(ascii.decode(sonPdf!.sublist(0, 4)), '%PDF');
    await dokun(t, find.descendant(of: satir, matching: find.byTooltip('İndir / paylaş')));
    await dokun(t, find.text('PDF paylaş'));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 500)));
    await bekle(t);
    expect(islemler.last, 'paylas fatura-$no.pdf');
    expect(t.takeException(), isNull);
  });

  testWidgets('Cari ekstresi PDF olarak paylaşılır', (t) async {
    await uygulamayiAc(t);
    final c = await cariAc(t, 'EKS-1');
    await fatura(t, c, 50, 80);
    await dokun(t, find.text('Cari Hesaplar'));
    await ara(t, 'Kod, unvan veya telefon ara', 'EKS-1');
    await dokun(t, find.text('Belge EKS-1'));
    await dokun(t, find.byTooltip('Ekstre yazdır / paylaş'));
    await dokun(t, find.text('PDF paylaş'));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 500)));
    await bekle(t);
    expect(islemler.single, 'paylas ekstre-EKS-1.pdf');
    expect(ascii.decode(sonPdf!.sublist(0, 4)), '%PDF');
  });

  testWidgets('Fatura PDF\'i Türkçe harflerle oluşur', (t) async {
    final pdf = await t.runAsync(() => faturaPdf({
          'tur_ad': 'Toptan Satış Faturası', 'fisno': 'SF-1', 'tarih': '2026-12-22',
          'cari': 'Şükrü Öztürk Gıda', 'satirlar': [
            {'kod': 'Ç-1', 'ad': 'Çay İğdır', 'miktar': 2, 'birim': 'KOLİ', 'fiyat': 100, 'kdv_orani': 1, 'tutar': 200}
          ],
          'brut': 200, 'kdv': 2, 'net': 202,
        }, {'unvan': 'Midyatziv Ticaret', 'not': 'IBAN TR00'}));
    expect(ascii.decode(pdf!.sublist(0, 4)), '%PDF');
    expect(pdf.length, greaterThan(1000));
  });

}

