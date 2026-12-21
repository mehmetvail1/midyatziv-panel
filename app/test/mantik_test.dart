import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ticari_mobil/core/bicim.dart' show sayiOf;
import 'package:ticari_mobil/core/birim.dart';
import 'package:ticari_mobil/core/demo_veri.dart';
import 'package:ticari_mobil/core/logo_aktarim.dart';
import 'package:ticari_mobil/core/logo_kontrol.dart';
import 'package:ticari_mobil/ekranlar/fatura_formu.dart' show satirHesap;
import 'package:ticari_mobil/ekranlar/kart_formlari.dart' show kodOner;
import 'package:ticari_mobil/ekranlar/secici.dart' show sayiCoz, sayiYaz;

/// Ekrandan bağımsız hesap kuralları. Aynı senaryo supabase/test/veritabani_testi.sql'de
/// gerçek veritabanı fonksiyonlarıyla da denenir; sonuçlar aynı olmalıdır.
void main() {
  test('Addan kart kodu önerilir', () {
    expect(kodOner("Çay Bardağı 6'lı"), 'CAY-BARDAGI-6-LI');
    expect(kodOner('  İpek Şeker Üretim A.Ş. '), 'IPEK-SEKER-URETIM-A');
    expect(kodOner('susamlı kraker'), 'SUSAMLI-KRAKER');
    expect(kodOner(''), '');
  });


  group('Sayı girişi', () {
    test('Türkçe ondalık ve binlik ayırıcı', () {
      expect(sayiCoz('12,5'), 12.5);
      expect(sayiCoz('12.5'), 12.5);
      expect(sayiCoz('1.250'), 1250);
      expect(sayiCoz('1.250,50'), 1250.5);
      expect(sayiCoz('1.250.000'), 1250000);
      expect(sayiCoz('₺ 99,90'), 99.9);
      expect(sayiCoz('-3'), -3);
      expect(sayiCoz(''), isNull);
      expect(sayiCoz('abc'), isNull);
    });
    test('Sayı yazımı', () {
      expect(sayiYaz(12), '12');
      expect(sayiYaz(12.5), '12,5');
      expect(sayiYaz(null), '0');
    });
  });

  group('Fatura satırı hesabı', () {
    test('KDV hariç, indirimli', () {
      final h = satirHesap({'miktar': 2, 'fiyat': 120, 'kdv_orani': 20, 'indirim_orani': 10}, false);
      expect(h, (240.0, 24.0, 43.2, 259.2));
    });
    test('KDV dahil fiyat KDV hariçe çevrilir', () {
      final h = satirHesap({'miktar': 5, 'fiyat': 12, 'kdv_orani': 20, 'indirim_orani': 0}, true);
      expect(h, (50.0, 0.0, 10.0, 60.0));
    });
    test('Kuruş yuvarlaması', () {
      final h = satirHesap({'miktar': 3, 'fiyat': 33.333, 'kdv_orani': 10, 'indirim_orani': 0}, false);
      expect(h.$1, 100.0);
      expect(h.$3, 10.0);
    });
  });

  group('Logo aktarım dosyası', () {
    test('BOM ile kaydedilmiş dosya okunur', () {
      final b = [0xEF, 0xBB, 0xBF, ...utf8.encode('{"urunler":[{"kod":"A","ad":"Çay"}]}')];
      expect((aktarimDosyasiCoz(b)['urunler'] as List).single['ad'], 'Çay');
    });
    test('Aktarım dosyası olmayan dosya reddedilir', () {
      expect(() => aktarimDosyasiCoz(utf8.encode('{"x":1}')), throwsFormatException);
      expect(() => aktarimDosyasiCoz(utf8.encode('[1,2]')), throwsFormatException);
      expect(() => aktarimDosyasiCoz(utf8.encode('bozuk')), throwsFormatException);
    });
    test('Büyük dosya parçalara bölünür; ilk parça temizler, stoklar en sonda', () {
      final v = {
        'ambarlar': [{'no': 0}],
        'kasalar': [{'kod': 'K'}],
        'cariler': List.generate(2001, (i) => {'kod': 'C$i'}),
        'urunler': List.generate(5000, (i) => {'kod': 'U$i'}),
        'stoklar': List.generate(2500, (i) => {'kod': 'U$i'}),
      };
      final p = aktarimParcalari(v, '2026-12-21');
      expect(p.first['temizle'], true);
      expect(p.skip(1).every((x) => x['temizle'] == false), true);
      expect(p.where((x) => x.containsKey('cariler')).length, 9);
      expect(p.where((x) => x.containsKey('urunler')).length, 50);
      expect(p.where((x) => x.containsKey('stoklar')).length, 3);
      int say(String k) => p.fold(0, (a, x) => a + ((x[k] as List?)?.length ?? 0));
      expect([say('cariler'), say('urunler'), say('stoklar')], [2001, 5000, 2500]);
      final sonUrun = p.lastIndexWhere((x) => x.containsKey('urunler'));
      final ilkStok = p.indexWhere((x) => x.containsKey('stoklar'));
      expect(ilkStok, greaterThan(sonUrun));
      expect(p.every((x) => x['tarih'] == '2026-12-21'), true);
    });
    test('Logo Aktarım programının ürettiği örnek dosya okunur ve parçalanır', () {
      final v = aktarimDosyasiCoz(File('../logo_aktarim/test/ornek_cikti.json').readAsBytesSync());
      expect((v['urunler'] as List).length, 2);
      expect((v['cariler'] as List).length, 2);
      final p = aktarimParcalari(v, '${v['tarih']}');
      expect(p.first['kasalar'], isNotEmpty);
      expect(p.map((x) => x.keys.where((k) => k != 'tarih' && k != 'temizle').join()).toList(),
          ['ambarlarkasalar', 'cariler', 'urunler', 'stoklar']);
    });
    test('Boş dosya tek parça olur', () {
      expect(aktarimParcalari({'urunler': []}, '2026-01-01').length, 1);
    });
  });

  group('Demo veritabanı kuralları (Supabase ile aynı)', () {
    final bugun = DateTime.now().toIso8601String().substring(0, 10);
    late int urun, musteri, tedarikci, kasa;
    double stok() => (DemoVeri.cevap('/api/stok/$urun', {})['miktar'] as num).toDouble();
    double bakiye(int c) => (DemoVeri.cevap('/api/cari/$c', {})['bakiye'] as num).toDouble();
    double kasaBakiye() => (DemoVeri.cevap('/api/kasa/$kasa', {})['bakiye'] as num).toDouble();

    setUpAll(() {
      urun = DemoVeri.yaz('urun_kaydet', {
        'p': {
          'kod': 'U1', 'ad': 'Ürün 1', 'kdv': 20, 'ana_birim': 'adet',
          'birimler': [
            {'birim': 'ADET', 'barkod': '111'},
            {'birim': 'PAKET', 'carpan': 12, 'barkod': '222'},
            {'birim': 'KOLI', 'carpan': 120, 'barkod': '333'},
          ],
          'fiyatlar': [{'tur': 'satis', 'liste': 'GENEL', 'birim': 'ADET', 'fiyat': 10}],
        }
      }) as int;
      musteri = DemoVeri.yaz('cari_kaydet', {'p': {'kod': 'C1', 'ad': 'Müşteri 1', 'tur': 1}}) as int;
      tedarikci = DemoVeri.yaz('cari_kaydet', {'p': {'kod': 'T1', 'ad': 'Tedarikçi 1', 'tur': 2}}) as int;
      DemoVeri.yaz('kasa_ekle', {'p_kod': 'K1', 'p_ad': 'Merkez kasa'});
      kasa = (DemoVeri.cevap('/api/kasa', {})['kayitlar'] as List).firstWhere((k) => k['kod'] == 'K1')['ref'] as int;
    });

    test('Alış 5 KOLI: stok 600 ADET artar, tedarikçiye 3.600 borçlanılır', () {
      DemoVeri.yaz('fatura_kaydet', {
        'p': {'tur': 1, 'tarih': bugun, 'cari_id': tedarikci, 'satirlar': [
          {'urun_id': urun, 'birim': 'KOLI', 'miktar': 5, 'fiyat': 600}
        ]}
      });
      expect(stok(), 600);
      expect(bakiye(tedarikci), -3600);
    });

    late int satis;
    test('Peşin satış 2 PAKET %10 indirim + 3 ADET: net 295,20, stok 573, kasa artar', () {
      final once = kasaBakiye();
      satis = DemoVeri.yaz('fatura_kaydet', {
        'p': {'tur': 8, 'tarih': bugun, 'cari_id': musteri, 'nakit_kasa_id': kasa, 'satirlar': [
          {'urun_id': urun, 'birim': 'PAKET', 'miktar': 2, 'fiyat': 120, 'indirim_orani': 10},
          {'urun_id': urun, 'birim': 'ADET', 'miktar': 3, 'fiyat': 10},
        ]}
      }) as int;
      final f = DemoVeri.cevap('/api/fatura/$satis', {});
      expect(f['net'], 295.2);
      expect(stok(), 573);
      expect(bakiye(musteri), 0);
      expect(kasaBakiye(), closeTo(once + 295.2, 1e-9));
    });

    test('Fatura düzenlenince eski hareketler geri alınır (1 KOLI)', () {
      DemoVeri.yaz('fatura_kaydet', {
        'p': {'id': satis, 'tur': 8, 'tarih': bugun, 'cari_id': musteri, 'nakit_kasa_id': kasa, 'satirlar': [
          {'urun_id': urun, 'birim': 'KOLI', 'miktar': 1, 'fiyat': 1200}
        ]}
      });
      expect(stok(), 480);
    });

    test('İptal edilen fatura listede kalır, toplama ve stoğa girmez', () {
      final once = DemoVeri.cevap('/api/fatura', {'tur': 'satis'})['toplam'];
      DemoVeri.yaz('fatura_iptal', {'p_id': satis});
      expect(stok(), 600);
      final l = DemoVeri.cevap('/api/fatura', {'tur': 'satis'});
      expect((l['kayitlar'] as List).firstWhere((f) => f['ref'] == satis)['iptal'], true);
      expect(l['toplam']['adet'], once['adet'] - 1);
      expect(() => DemoVeri.yaz('fatura_kaydet', {
            'p': {'id': satis, 'tur': 8, 'tarih': bugun, 'cari_id': musteri, 'satirlar': [
              {'urun_id': urun, 'miktar': 1}
            ]}
          }), throwsException);
    });

    test('Tahsilat düzeltilince cari tek hareketle güncellenir, silinince geri alınır', () {
      final once = bakiye(musteri);
      final id = DemoVeri.yaz('kasa_islem_kaydet', {
        'p': {'tur': 'tahsilat', 'kasa_id': kasa, 'cari_id': musteri, 'tarih': bugun, 'tutar': 100}
      });
      DemoVeri.yaz('kasa_islem_kaydet', {
        'p': {'id': id, 'tur': 'tahsilat', 'kasa_id': kasa, 'cari_id': musteri, 'tarih': bugun, 'tutar': 150}
      });
      expect(bakiye(musteri), once - 150);
      final kasaId = (DemoVeri.cevap('/api/kasa/$kasa', {})['satirlar'] as List).last['id'];
      DemoVeri.yaz('kasa_islem_sil', {'p_id': kasaId});
      expect(bakiye(musteri), once);
    });

    test('Hatalı girişler reddedilir', () {
      expect(() => DemoVeri.yaz('urun_kaydet', {'p': {'kod': 'U1', 'ad': 'tekrar'}}), throwsException);
      expect(() => DemoVeri.yaz('urun_kaydet', {'p': {'kod': 'U3', 'ad': 'x', 'birimler': [{'birim': 'PAKET', 'barkod': '111', 'carpan': 3}]}}),
          throwsException);
      expect(() => DemoVeri.yaz('kasa_islem_kaydet', {'p': {'tur': 'tahsilat', 'kasa_id': kasa, 'tarih': bugun, 'tutar': 5}}),
          throwsException);
      expect(() => DemoVeri.yaz('fatura_kaydet', {'p': {'tur': 8, 'tarih': bugun, 'cari_id': musteri, 'satirlar': []}}),
          throwsException);
      expect(() => DemoVeri.yaz('logo_aktar', {'p': {}}), throwsException);
    });
  });

  group('Koli / paket / adet', () {
    final birimler = [
      {'birim': 'ADET', 'carpan': 1},
      {'birim': 'PAKET', 'carpan': 12, 'ic_birim': 'ADET', 'ic_adet': 12},
      {'birim': 'KOLİ', 'carpan': 120, 'ic_birim': 'PAKET', 'ic_adet': 10},
    ];
    test('zincir açıklaması', () {
      expect(birimZinciri('KOLİ', birimler, 'ADET'), '1 KOLİ = 10 PAKET = 120 ADET');
      expect(birimZinciri('PAKET', birimler, 'ADET'), '1 PAKET = 12 ADET');
      expect(birimZinciri('ADET', birimler, 'ADET'), 'ADET');
    });
    test('iç birim bilgisi yoksa çarpanlardan bulunur', () {
      final t = birimleriTamamla([
        {'birim': 'ADET', 'carpan': 1},
        {'birim': 'KOLİ', 'carpan': 120},
        {'birim': 'PAKET', 'carpan': 12},
        {'birim': 'DESTE', 'carpan': 10},
      ], 'ADET');
      final koli = t.firstWhere((b) => b['birim'] == 'KOLİ');
      expect([koli['ic_birim'], koli['ic_adet']], ['PAKET', 10.0]);
      final deste = t.firstWhere((b) => b['birim'] == 'DESTE');
      expect([deste['ic_birim'], deste['ic_adet']], ['ADET', 10.0]);
      expect(birimZinciri('KOLİ', t, 'ADET'), '1 KOLİ = 10 PAKET = 120 ADET');
    });
    test('stok dökümü', () {
      expect(miktarDokumu(262, birimler, 'ADET'), '2 KOLİ 1 PAKET 10 ADET');
      expect(miktarDokumu(250, birimler, 'ADET'), '2 KOLİ 10 ADET');
      expect(miktarDokumu(240, birimler, 'ADET'), '2 KOLİ');
      expect(miktarDokumu(5, birimler, 'ADET'), '');
      expect(miktarDokumu(-130, birimler, 'ADET'), '-1 KOLİ 10 ADET');
      expect(miktarDokumu(250, [{'birim': 'ADET', 'carpan': 1}], 'ADET'), '');
    });
  });

  group('Logo kontrol raporu', () {
    final ornek = aktarimDosyasiCoz(File('../logo_aktarim/test/ornek_cikti.json').readAsBytesSync());
    test('örnek dosyada Logo toplamları var ve satırlarla tutarlı', () {
      final logo = logoToplamlari(ornek);
      final satirlardan = logoToplamlari(Map.of(ornek)..remove('kontrol'));
      expect(logo.keys.toSet(), satirlardan.keys.toSet());
      for (final k in logo.keys) {
        expect(sayiOf(satirlardan[k]), sayiOf(logo[k]), reason: k);
      }
    });
    test('aynıysa hepsi tamam, farkı yakalar', () {
      final logo = logoToplamlari(ornek);
      expect(logoKontrolKarsilastir(logo, logo).every((x) => x.tamam), isTrue);
      expect(logoKontrolKarsilastir(logo, logo).length, 8);
      final site = Map.of(logo)
        ..['cari_bakiye'] = sayiOf(logo['cari_bakiye']) + 0.004
        ..['stok_miktar'] = sayiOf(logo['stok_miktar']) - 1;
      final r = logoKontrolKarsilastir(logo, site);
      expect(r.firstWhere((x) => x.ad.startsWith('Cari bakiye')).tamam, isTrue, reason: 'kuruş altı yuvarlama');
      expect(r.where((x) => !x.tamam).map((x) => x.ad), ['Eldeki stok toplamı (ana birim)']);
    });
  });
}
