import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ticari_mobil/core/yetki.dart';

import 'yardimci.dart';

/// Her ekranın farklı ekran boyutlarında hatasız (taşma, tür hatası vb.) açıldığını dener.
void main() {
  const boyutlar = {
    'küçük telefon': Size(360, 740),
    'telefon': Size(412, 915),
    'bilgisayar': Size(1280, 800),
  };

  testWidgets('Demo modunda Yedekleme ve Yönetim görünmez', (t) async {
    await uygulamayiAc(t);
    expect(find.text('Demo modu'), findsOneWidget);
    expect(find.text('Stok / Ürünler'), findsOneWidget);
    expect(find.text('Yedekleme'), findsNothing);
    expect(find.text('Yönetim'), findsNothing);
  });

  for (final b in boyutlar.entries) {
    testWidgets('Tüm ekranlar açılıyor (${b.key})', (t) async {
      // Yönetici ekranları da denensin diye demo bu testte yönetici gibi açılır.
      Yetki.demoRol = 'admin';
      addTearDown(() => Yetki.demoRol = 'kullanici');
      await uygulamayiAc(t, boyut: b.value);
      expect(find.text('Demo modu'), findsOneWidget);
      expect(find.text('Midyatziv Panel'), findsOneWidget);
      await bul(t, find.textContaining('Sürüm 0.'));
      expect(find.textContaining('Sürüm 0.'), findsOneWidget);

      Future<void> modul(String ad, Future<void> Function() ic) async {
        await dokun(t, find.text(ad));
        expect(t.takeException(), isNull, reason: ad);
        await ic();
        expect(t.takeException(), isNull, reason: '$ad detay');
        await geri(t);
      }

      Future<void> ilkKaydiAc() async {
        await dokun(t, find.byType(ListTile).first);
        expect(t.takeException(), isNull);
        await geri(t);
      }

      await modul('Stok / Ürünler', ilkKaydiAc);
      await modul('Cari Hesaplar', ilkKaydiAc);
      await modul('Satış Faturaları', ilkKaydiAc);
      await modul('Alış Faturaları', ilkKaydiAc);
      await modul('Kasa', () async {
        await dokun(t, find.byType(ListTile).at(1));
        await dokun(t, find.byType(ListTile).at(1));
        expect(t.takeException(), isNull);
        await geri(t);
        await geri(t);
      });
      await modul('Raporlar', () async {
        expect(find.text('Cari hesap durumu (tüm dönem)'), findsOneWidget);
      });
      await modul('Yedekleme', () async {
        expect(find.text('Yedeği bilgisayara indir'), findsOneWidget);
        expect(find.text('Yedekten geri yükle'), findsOneWidget);
      });
      await modul('Yönetim', () async {
        expect(find.text('kullanici@ticari.app'), findsOneWidget);
        await dokun(t, find.text('İşlem günlüğü'));
        expect(t.takeException(), isNull);
      });

      await dokun(t, find.byTooltip('Ayarlar'));
      expect(find.text('Demo modu'), findsWidgets);
      await geri(t);

      await dokun(t, find.text('Yeni işlem'));
      for (final f in ['Toptan satış faturası', 'Alış (satınalma) faturası', 'Tahsilat', 'Masraf / gelir', 'Yeni ürün']) {
        await dokun(t, find.text(f));
        expect(t.takeException(), isNull, reason: f);
        await geri(t);
        await dokun(t, find.text('Yeni işlem'));
      }
      await geri(t);
      expect(t.takeException(), isNull);
    });
  }
}
