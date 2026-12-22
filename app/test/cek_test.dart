import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ticari_mobil/core/api.dart';
import 'package:ticari_mobil/core/bicim.dart';
import 'package:ticari_mobil/core/yetki.dart';

import 'yardimci.dart';

/// Çek giriş ve çıkışı (demo veritabanı; kurallar 08_cek.sql ile aynı).
void main() {
  Future<int> cari(WidgetTester t, String kod, String ad, int tur) async =>
      (await calistir(t, 'cari_kaydet', {
        'p': {'kod': kod, 'ad': ad, 'tur': tur}
      })) as int;
  Future<double> bakiye(WidgetTester t, int id) async => sayi((await oku(t, '/api/cari/$id'))['bakiye']);
  Future<double> kasaBakiye(WidgetTester t, int id) async => sayi((await oku(t, '/api/kasa/$id'))['bakiye']);

  testWidgets('Müşteri çeki ekrandan girilir ve tedarikçiye ciro edilir', (t) async {
    await uygulamayiAc(t);
    final m = await cari(t, 'CK-M1', 'Çekçi Müşteri', 1);
    final s = await cari(t, 'CK-T1', 'Çekçi Tedarikçi', 2);
    await dokun(t, find.text('Çekler'));
    await dokun(t, find.text('Çek ekle'));
    await dokun(t, find.text('Müşteri çeki girişi'));
    await dokun(t, find.text('Çeki veren cari'));
    await ara(t, 'Kod, unvan veya telefon ara', 'Çekçi');
    await dokun(t, find.text('Çekçi Müşteri'));
    await yaz(t, 'Tutar (₺)', '2.500');
    await yaz(t, 'Çek no', 'A-77');
    await yaz(t, 'Banka / şube', 'Ziraat Midyat');
    await dokun(t, find.text('Kaydet'));
    expect(find.text('Çek kaydedildi.'), findsOneWidget);
    expect(await bakiye(t, m), -2500);
    await bul(t, find.text('Çekçi Müşteri'));
    expect(find.text(para(2500)), findsWidgets);

    await dokun(t, find.text('Çekçi Müşteri'));
    expect(find.text('Portföyde'), findsOneWidget);
    await dokun(t, find.text('Tedarikçiye ciro et'));
    await dokun(t, find.text('Ciro edilecek cari'));
    await ara(t, 'Kod, unvan veya telefon ara', 'Çekçi');
    await dokun(t, find.text('Çekçi Tedarikçi'));
    await dokun(t, find.text('Kaydet'));
    expect(find.text('Ciro edildi'), findsWidgets);
    expect(await bakiye(t, s), 2500);
    expect(find.text('Tedarikçiden geri geldi'), findsOneWidget);
    expect(find.text('Tahsil edildi'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Çek tahsil, karşılıksız, geri alma ve kendi çekimiz', (t) async {
    await uygulamayiAc(t);
    final m = await cari(t, 'CK-M2', 'Çek Müşteri 2', 1);
    final s = await cari(t, 'CK-T2', 'Çek Tedarikçi 2', 2);
    final k = (await calistir(t, 'kasa_ekle', {'p_kod': 'CK-KASA', 'p_ad': 'Çek kasası'})) as int;
    final vade = isoTarih(DateTime.now().add(const Duration(days: 20)));
    final c1 = (await calistir(t, 'cek_ekle', {
      'p': {'cari_id': m, 'vade': vade, 'tutar': 1000, 'cek_no': 'B-1'}
    })) as int;
    expect(await bakiye(t, m), -1000);
    await calistir(t, 'cek_islem', {
      'p': {'cek_id': c1, 'islem': 'karsiliksiz'}
    });
    expect(await bakiye(t, m), 0);
    await calistir(t, 'cek_geri_al', {'p_id': c1});
    expect(await bakiye(t, m), -1000);
    expect((await oku(t, '/api/cek/$c1'))['durum'], 'portfoy');
    await calistir(t, 'cek_islem', {
      'p': {'cek_id': c1, 'islem': 'tahsil', 'kasa_id': k}
    });
    expect(await kasaBakiye(t, k), 1000);
    final c2 = (await calistir(t, 'cek_ekle', {
      'p': {'tur': 2, 'cari_id': s, 'vade': vade, 'tutar': 400}
    })) as int;
    expect(await bakiye(t, s), 400);
    await calistir(t, 'cek_islem', {
      'p': {'cek_id': c2, 'islem': 'odendi', 'kasa_id': k}
    });
    expect(await kasaBakiye(t, k), 600);
    // ödenmiş çek bir daha ödenmez
    Object? hata;
    await t.runAsync(() async {
      try {
        await Api.rpc('cek_islem', {
          'p': {'cek_id': c2, 'islem': 'odendi', 'kasa_id': k}
        });
      } catch (e) {
        hata = e;
      }
    });
    expect('$hata', contains('yapılamaz'));
    final kasa = await oku(t, '/api/kasa/$k');
    final satir = (kasa['satirlar'] as List).firstWhere((x) => x['cek_ref'] == c1);
    expect(satir['tur_ad'], 'Çek Tahsili');
    final kapanan = await oku(t, '/api/cek', {'grup': 'kapanan', 'ara': 'Çek Müşteri 2'});
    expect(kapanan['toplam']['adet'], 1);

    // kasa ekranında çek satırına dokununca çek açılır
    await dokun(t, find.text('Kasa'));
    await dokun(t, find.text('Çek kasası'));
    await dokun(t, find.text('Çek Tahsili  ${metin(satir['fisno'])}').hitTestable().evaluate().isEmpty
        ? find.textContaining('Çek Tahsili')
        : find.text('Çek Tahsili  ${metin(satir['fisno'])}'));
    expect(find.text('Tahsil edildi'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('Son işlemi geri alma izne bağlı, yönetici ilk işlemi geri alınca çek silinir', (t) async {
    Yetki.demoRol = 'admin';
    addTearDown(() => Yetki.demoRol = 'kullanici');
    await uygulamayiAc(t);
    final m = await cari(t, 'CK-M3', 'Çek Müşteri 3', 1);
    await calistir(t, 'cek_ekle', {
      'p': {'cari_id': m, 'vade': isoTarih(DateTime.now()), 'tutar': 50}
    });
    await dokun(t, find.text('Çekler'));
    await dokun(t, find.text('Çek Müşteri 3'));
    await dokun(t, find.text('Çek kaydını sil'));
    await dokun(t, find.text('Sil'));
    expect(find.text('Çek silindi.'), findsOneWidget);
    expect(await bakiye(t, m), 0);
    expect(t.takeException(), isNull);
  });
}
