import 'dart:convert';
import 'dart:math';

/// Bulut bağlantısı olmadan denemek için bellekte çalışan örnek veritabanı.
/// Okuma cevapları ve kayıt kuralları Supabase'deki SQL fonksiyonlarıyla aynıdır.
class DemoVeri {
  static bool _hazir = false;
  static final _r = Random(7);
  static int _sira = 0;
  static int _yeniId() => ++_sira;

  /// Yalnızca testler için: kasa kartlarını geçici olarak boşaltır; dönen işlev eskilerini geri koyar.
  static void Function() testKasalariBosalt() {
    _hazirla();
    final eski = [..._kasa];
    _kasa.clear();
    return () => _kasa
      ..clear()
      ..addAll(eski);
  }

  static final List<Map<String, dynamic>> _ambar = [
    {'no': 0, 'ad': 'Merkez Depo'},
    {'no': 1, 'ad': 'Mağaza'},
  ];
  static final List<Map<String, dynamic>> _urun = [];
  static final List<Map<String, dynamic>> _cari = [];
  static final List<Map<String, dynamic>> _kasa = [];
  static final List<Map<String, dynamic>> _fatura = [];
  static final List<Map<String, dynamic>> _stokH = [];
  static final List<Map<String, dynamic>> _cariH = [];
  static final List<Map<String, dynamic>> _kasaH = [];
  static final List<Map<String, dynamic>> _cek = [];
  static final List<Map<String, dynamic>> _cekH = [];
  static final Map<String, int> _numara = {};

  // ----------------------------------------------------------- yardımcılar
  static double _d(dynamic v) => v == null ? 0 : (v is num ? v.toDouble() : double.tryParse('$v') ?? 0);
  static double _y(double v) => (v * 100).roundToDouble() / 100;
  static String _gun(DateTime t) => t.toIso8601String().substring(0, 10);
  static DateTime _bugun() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  static String _no(String onek) {
    final n = (_numara[onek] ?? 0) + 1;
    _numara[onek] = n;
    return '$onek${n.toString().padLeft(8, '0')}';
  }

  static Map<String, dynamic> _bul(List<Map<String, dynamic>> l, dynamic id, String ad) =>
      l.firstWhere((e) => e['id'] == id, orElse: () => throw Exception('$ad bulunamadı'));

  static double _stok(int urun) => _stokH.where((h) => h['urun_id'] == urun).fold(0.0, (t, h) => t + _d(h['miktar']));
  static double _cariBakiye(int cari) =>
      _cariH.where((h) => h['cari_id'] == cari).fold(0.0, (t, h) => t + _d(h['borc']) - _d(h['alacak']));
  static double _kasaBakiye(int kasa) =>
      _kasaH.where((h) => h['kasa_id'] == kasa).fold(0.0, (t, h) => t + _d(h['giris']) - _d(h['cikis']));

  static double? _fiyat(Map u, String tur, String birim) {
    final f = (u['fiyatlar'] as List).where((f) => f['tur'] == tur).toList()
      ..sort((a, b) => (a['birim'] == birim ? 0 : 1).compareTo(b['birim'] == birim ? 0 : 1));
    return f.isEmpty ? null : _d(f.first['fiyat']);
  }

  static const _faturaAd = {
    1: 'Satınalma Faturası', 2: 'Perakende Satış İade', 3: 'Toptan Satış İade', 4: 'Alınan Hizmet',
    6: 'Satınalma İade', 7: 'Perakende Satış', 8: 'Toptan Satış', 9: 'Verilen Hizmet',
  };
  static String _hareketAd(String t) =>
      const {
        'tahsilat': 'Tahsilat', 'odeme': 'Ödeme', 'acilis': 'Açılış / Devir', 'masraf': 'Masraf', 'gelir': 'Gelir',
        'cek_giris': 'Çek Girişi', 'cek_cikis': 'Çek Çıkışı (kendi çekimiz)', 'cek_ciro': 'Çek Cirosu',
        'cek_tahsil': 'Çek Tahsili', 'cek_odendi': 'Çek Ödemesi', 'cek_karsiliksiz': 'Karşılıksız Çek',
        'cek_iade': 'Çek İadesi', 'cek_geri_geldi': 'Cirodan Dönen Çek',
      }[t] ?? t;

  // ----------------------------------------------------------- örnek veri
  static bool _hazirlandi = false; // örnek veriler yazılırken günlük tutulmaz

  static void _hazirla() {
    if (_hazir) return;
    _hazir = true;
    const urunler = [
      ['Ayçiçek Yağı 5 L', 'GIDA', 1, 289.0, 4, 3], ['Toz Şeker 5 kg', 'GIDA', 1, 164.0, 4, 0],
      ['Pirinç Baldo 2,5 kg', 'GIDA', 1, 139.0, 6, 2], ['Makarna Burgu 500 g', 'GIDA', 1, 18.5, 20, 0],
      ['Çay Siyah 1 kg', 'GIDA', 1, 210.0, 12, 0], ['Un Tip 550 10 kg', 'GIDA', 1, 245.0, 0, 0],
      ['Domates Salçası 830 g', 'GIDA', 1, 72.0, 12, 0], ['Kırmızı Mercimek 1 kg', 'GIDA', 1, 58.0, 10, 0],
      ['Beyaz Peynir 1 kg', 'SÜT', 1, 240.0, 6, 0], ['Yoğurt 3 kg', 'SÜT', 1, 120.0, 4, 0],
      ['Bulaşık Deterjanı 4 L', 'TEMİZLİK', 20, 145.0, 4, 0], ['Çamaşır Deterjanı 9 kg', 'TEMİZLİK', 20, 455.0, 2, 0],
      ['Tuvalet Kağıdı 32\'li', 'TEMİZLİK', 20, 239.0, 3, 0], ['Kağıt Havlu 12\'li', 'TEMİZLİK', 20, 179.0, 4, 0],
      ['Su 0,5 L', 'İÇECEK', 20, 6.0, 24, 4], ['Kola 2,5 L', 'İÇECEK', 20, 62.0, 6, 0],
      ['Bisküvi', 'ATIŞTIRMALIK', 1, 12.0, 12, 6], ['Çikolata 80 g', 'ATIŞTIRMALIK', 1, 29.0, 6, 4],
      ['Ton Balığı', 'GIDA', 1, 48.0, 3, 8], ['Zeytinyağı 1 L', 'GIDA', 1, 349.0, 12, 0],
    ];
    for (var i = 0; i < urunler.length; i++) {
      final u = urunler[i];
      final paket = u[4] as int, koliPaket = u[5] as int, satis = u[3] as double;
      final birimler = <Map<String, dynamic>>[
        {'birim': 'ADET', 'carpan': 1, 'barkod': '8690${100000 + i * 37}'}
      ];
      final fiyatlar = <Map<String, dynamic>>[
        {'tur': 'satis', 'liste': 'GENEL', 'birim': 'ADET', 'fiyat': satis},
        {'tur': 'alis', 'liste': 'GENEL', 'birim': 'ADET', 'fiyat': (satis * 0.78).roundToDouble()},
      ];
      if (paket > 0 && koliPaket > 0) {
        birimler.add({'birim': 'PAKET', 'carpan': paket, 'ic_birim': 'ADET', 'ic_adet': paket, 'barkod': '8691${100000 + i}'});
        birimler.add({
          'birim': 'KOLI', 'carpan': paket * koliPaket, 'ic_birim': 'PAKET', 'ic_adet': koliPaket,
          'barkod': '8692${100000 + i}'
        });
        fiyatlar.add({'tur': 'satis', 'liste': 'TOPTAN', 'birim': 'KOLI', 'fiyat': (satis * paket * koliPaket * 0.9).roundToDouble()});
      } else if (paket > 0) {
        birimler.add({'birim': 'KOLI', 'carpan': paket, 'ic_birim': 'ADET', 'ic_adet': paket, 'barkod': '8692${100000 + i}'});
        fiyatlar.add({'tur': 'satis', 'liste': 'TOPTAN', 'birim': 'KOLI', 'fiyat': (satis * paket * 0.9).roundToDouble()});
      }
      yaz('urun_kaydet', {
        'kod': 'STK${(i + 1).toString().padLeft(4, '0')}', 'ad': u[0], 'grup': u[1], 'kdv': u[2],
        'ana_birim': 'ADET', 'min_stok': 20, 'birimler': birimler, 'fiyatlar': fiyatlar,
      });
    }
    const firmalar = [
      'Yıldız Market', 'Güneş Gıda Ltd. Şti.', 'Akın Toptan', 'Demir Bakkaliyesi', 'Öz Ege Pazarlama',
      'Kaya Süpermarket', 'Çınar Gıda', 'Mavi Market', 'Aslan Bakkal', 'Bereket Toptan',
      'Başak Un Sanayi', 'Saray Süt Ürünleri', 'Temiz Kimya Ltd.', 'Altın Yağ San.',
    ];
    const sehir = ['İstanbul', 'Ankara', 'İzmir', 'Bursa', 'Konya'];
    for (var i = 0; i < firmalar.length; i++) {
      final ted = i >= 10;
      yaz('cari_kaydet', {
        'kod': ted ? 'T${(i - 9).toString().padLeft(3, '0')}' : 'M${(i + 1).toString().padLeft(3, '0')}',
        'ad': firmalar[i], 'tur': ted ? 2 : 1, 'sehir': sehir[i % sehir.length],
        'tel1': '0 5${30 + i} ${200 + i * 7} ${10 + i} ${40 + i}', 'vergi_no': '${1000000000 + i * 3571}',
        'vergi_dairesi': '${sehir[i % sehir.length]} V.D.',
      });
    }
    _kasa.add({'id': _yeniId(), 'kod': '100.01', 'ad': 'MERKEZ KASA'});
    _kasa.add({'id': _yeniId(), 'kod': '100.02', 'ad': 'MAĞAZA KASA'});
    final bugun = _bugun();
    for (final u in _urun) {
      _stokH.add({
        'id': _yeniId(), 'tarih': _gun(bugun.subtract(const Duration(days: 91))), 'urun_id': u['id'],
        'ambar_no': 0, 'miktar': 200.0 + _r.nextInt(400), 'tur': 'acilis', 'aciklama': 'Devir'
      });
    }
    final musteri = _cari.where((c) => c['tur'] == 1).toList();
    final ted = _cari.where((c) => c['tur'] == 2).toList();
    for (var g = 90; g >= 0; g--) {
      final gun = _gun(bugun.subtract(Duration(days: g)));
      for (var k = 0; k < 1 + _r.nextInt(3); k++) {
        final alis = _r.nextInt(7) == 0;
        final perakende = !alis && _r.nextBool();
        final c = alis ? ted[_r.nextInt(ted.length)] : musteri[_r.nextInt(musteri.length)];
        final satirlar = <Map<String, dynamic>>[];
        for (var s = 0; s < 1 + _r.nextInt(4); s++) {
          final u = _urun[_r.nextInt(_urun.length)];
          final birimler = (u['birimler'] as List);
          final b = perakende ? birimler.first : birimler[_r.nextInt(birimler.length)];
          final carpan = _d(b['carpan']);
          satirlar.add({
            'urun_id': u['id'], 'birim': b['birim'], 'miktar': (1 + _r.nextInt(perakende ? 3 : 5)).toDouble(),
            'fiyat': (_fiyat(u, alis ? 'alis' : 'satis', 'ADET')! * carpan * (perakende ? 1 : 0.92)).roundToDouble(),
            'kdv_orani': u['kdv'], 'indirim_orani': perakende || _r.nextInt(3) > 0 ? 0 : 5,
          });
        }
        yaz('fatura_kaydet', {
          'tur': alis ? 1 : (perakende ? 7 : 8), 'tarih': gun, 'cari_id': c['id'], 'ambar_no': 0,
          'kdv_dahil': perakende, 'nakit_kasa_id': perakende ? _kasa[1]['id'] : null, 'satirlar': satirlar,
        });
      }
      if (g % 3 == 0) {
        final c = musteri[_r.nextInt(musteri.length)];
        final b = _cariBakiye(c['id'] as int);
        if (b > 100) {
          yaz('kasa_islem_kaydet', {
            'kasa_id': _kasa[0]['id'], 'tur': 'tahsilat', 'tarih': gun, 'cari_id': c['id'],
            'tutar': (b * 0.6).roundToDouble(), 'aciklama': 'Nakit tahsilat'
          });
        }
      }
      if (g % 7 == 0) {
        yaz('kasa_islem_kaydet', {
          'kasa_id': _kasa[1]['id'], 'tur': 'masraf', 'tarih': gun, 'tutar': 300.0 + _r.nextInt(900),
          'aciklama': 'Dükkan masrafı'
        });
      }
    }
    _hazirlandi = true;
  }

  // ------------------------------------------------------------- yazma
  static dynamic yaz(String fn, Map<String, dynamic> p) {
    _hazirla();
    // Ekranlar Supabase'deki gibi kayıt fonksiyonlarına {'p': {...}} gönderir.
    if (p['p'] is Map) p = Map<String, dynamic>.from(p['p'] as Map);
    if (_hazir && _hazirlandi) {
      const ad = {
        'urun_kaydet': ('urun', 'kod'), 'cari_kaydet': ('cari', 'kod'), 'fatura_kaydet': ('fatura', 'tarih'),
        'kasa_islem_kaydet': ('kasa_hareket', 'tur'),
      };
      final a = ad[fn];
      if (a != null) _gunlukYaz(a.$1, p['id'] == null ? 'ekle' : 'degistir', '${p[a.$2] ?? ''} ${p['ad'] ?? ''}'.trim());
      if (fn == 'fatura_iptal') _gunlukYaz('fatura', 'iptal', '#${p['p_id']}');
      if (fn == 'fatura_sil') _gunlukYaz('fatura', 'sil', '#${p['p_id']}');
      if (fn == 'kasa_islem_sil') _gunlukYaz('kasa_hareket', 'sil', '#${p['p_id']}');
    }
    switch (fn) {
      case 'urun_kaydet':
        return _urunKaydet(p);
      case 'cari_kaydet':
        return _cariKaydet(p);
      case 'fatura_kaydet':
        return _faturaKaydet(p);
      case 'fatura_iptal':
        final f = _bul(_fatura, p['p_id'], 'Fatura');
        f['iptal'] = true;
        _faturaHareketSil(f['id'] as int);
        return null;
      case 'fatura_sil':
        final f = _bul(_fatura, p['p_id'], 'Fatura');
        _faturaHareketSil(f['id'] as int);
        _fatura.remove(f);
        return null;
      case 'kasa_islem_kaydet':
        return _kasaKaydet(p);
      case 'kasa_islem_sil':
        final h = _kasaH.firstWhere((h) => h['id'] == p['p_id'] && h['fatura_id'] == null,
            orElse: () => throw Exception('Kasa işlemi bulunamadı (faturaya bağlı işlemler faturadan silinir)'));
        if (h['cek_hareket_id'] != null) throw Exception('Bu kasa işlemi bir çekten geliyor; Çekler ekranından değiştirilir');
        _kasaH.remove(h);
        _cariH.removeWhere((c) => c['kasa_hareket_id'] == h['id']);
        return null;
      case 'cek_ekle':
        return _cekEkle(p);
      case 'cek_islem':
        return _cekIslem(p);
      case 'cek_geri_al':
        return _cekGeriAl(p['p_id'] as int);
      case 'kasa_ekle':
        if (_kasa.any((k) => k['kod'] == p['p_kod'])) throw Exception('Bu kasa kodu zaten var');
        final kid = _yeniId();
        _kasa.add({'id': kid, 'kod': p['p_kod'], 'ad': p['p_ad']});
        return kid;
      case 'logo_aktar':
        throw Exception('Demo modunda Logo aktarımı yapılmaz. Önce bulut bağlantısını kurun.');
      case 'benim_rolum':
        return {'rol': 'admin', 'aktif': true, 'izinler': {}};
      case 'yonetim_kullanicilar':
        return jsonDecode(jsonEncode(_kullanicilar));
      case 'yonetim_kullanici_ayarla':
        final k = _kullanicilar.firstWhere((x) => x['user_id'] == p['p_user'] && x['rol'] == 'kullanici',
            orElse: () => throw Exception('Kullanıcı bulunamadı (yönetici hesabı buradan değiştirilmez)'));
        k['aktif'] = p['p_aktif'] ?? k['aktif'];
        k['izinler'] = Map<String, dynamic>.from((p['p_izinler'] as Map?) ?? const {});
        _gunlukYaz('kullanici', 'degistir', '${k['eposta']}: ${k['aktif'] == true ? 'giriş açık' : 'giriş kapalı'}');
        return null;
      case 'firma_oku':
        return Map<String, dynamic>.from(_firma);
      case 'firma_kaydet':
        const alanlar = {'unvan', 'adres', 'telefon', 'eposta', 'vergi_dairesi', 'vergi_no', 'not'};
        _firma
          ..clear()
          ..addAll({
            for (final e in ((p['p'] as Map?) ?? p).entries)
              if (alanlar.contains(e.key) && e.value is String) '${e.key}': '${e.value}'.trim()
          });
        return null;
      case 'yonetim_kullanici_ekle':
        final ad = '${p['p_kullanici'] ?? ''}'.trim().toLowerCase();
        final eposta = ad.contains('@') ? ad : '$ad@ticari.app';
        if (!RegExp(r'^[a-z0-9._-]+@[a-z0-9.-]+\.[a-z]{2,}$').hasMatch(eposta)) {
          throw Exception('Kullanıcı adı yalnızca harf (Türkçe harfsiz), rakam, nokta, - ve _ içerebilir');
        }
        if ('${p['p_sifre'] ?? ''}'.length < 8) throw Exception('Şifre en az 8 karakter olmalı');
        if (_kullanicilar.any((x) => x['eposta'] == eposta)) throw Exception('Bu kullanıcı adı zaten var: $eposta');
        final izin = <String, dynamic>{
          for (final e in ((p['p_izinler'] as Map?) ?? const {}).entries)
            if (e.value is bool) '${e.key}': e.value
        };
        final uid = 'demo-${_yeniId()}';
        _kullanicilar.add({'user_id': uid, 'eposta': eposta, 'rol': 'kullanici', 'aktif': true, 'izinler': izin});
        _gunlukYaz('kullanici', 'ekle', '$eposta: kullanıcı eklendi');
        return uid;
      case 'yonetim_kullanici_sil':
        final k = _kullanicilar.firstWhere((x) => x['user_id'] == p['p_user'] && x['rol'] == 'kullanici',
            orElse: () => throw Exception('Kullanıcı bulunamadı (yönetici hesabı silinmez)'));
        _kullanicilar.remove(k);
        _gunlukYaz('kullanici', 'sil', '${k['eposta']}: kullanıcı silindi');
        return null;
      case 'yonetim_sifre':
        if ('${p['p_sifre'] ?? ''}'.length < 8) throw Exception('Şifre en az 8 karakter olmalı');
        final k = _kullanicilar.firstWhere((x) => x['user_id'] == p['p_user'] && x['rol'] == 'kullanici',
            orElse: () => throw Exception('Kullanıcı bulunamadı'));
        _gunlukYaz('kullanici', 'sifre', '${k['eposta']}: şifre yönetici tarafından değiştirildi');
        return null;
      case 'yonetim_gunluk':
        final ara = '${p['p_ara'] ?? ''}'.toLowerCase();
        final l = _gunluk.reversed.where((g) => ara.isEmpty || '${g['ozet']} ${g['eposta']}'.toLowerCase().contains(ara)).toList();
        final s = (p['p_sayfa'] as num?)?.toInt() ?? 0;
        return {'kayitlar': l.skip(s * 50).take(50).toList(), 'devami': l.length > (s + 1) * 50};
      case 'yedek_al':
        return _yedekAl();
      case 'yedek_geri_yukle':
        return _yedekYukle(p);
      case 'yedek_indirildi':
        _sonYerelYedek = DateTime.now().toUtc().toIso8601String();
        return _sonYerelYedek;
      case 'yedek_durum':
        // Demoda gece yedeği bu gece 02:17'de alınmış gibi görünür.
        final g = DateTime.now();
        final gece = DateTime(g.year, g.month, g.day, 2, 17);
        return {
          'son_yerel_yedek': _sonYerelYedek,
          'son_gece_yedek': (gece.isAfter(g) ? gece.subtract(const Duration(days: 1)) : gece).toUtc().toIso8601String(),
        };
      case 'logo_kontrol':
        bool logo(Map m) => m['logo_ref'] != null;
        final logoUrun = _urun.where(logo).toList();
        return {
          'urun': logoUrun.length, 'cari': _cari.where(logo).length, 'kasa': _kasa.where(logo).length,
          'cari_bakiye': _y(_cariH.where((h) => h['tur'] == 'acilis').fold(0.0, (t, h) => t + _d(h['borc']) - _d(h['alacak']))),
          'kasa_bakiye': _y(_kasaH.where((h) => h['tur'] == 'acilis').fold(0.0, (t, h) => t + _d(h['giris']) - _d(h['cikis']))),
          'stok_miktar': _stokH.where((h) => h['tur'] == 'acilis').fold(0.0, (t, h) => t + _d(h['miktar'])),
          'barkod': {for (final u in logoUrun) for (final b in (u['birimler'] as List)) if ('${b['barkod'] ?? ''}' != '') b['barkod']}.length,
          'fiyat': logoUrun.fold(0, (t, u) => t + (u['fiyatlar'] as List).length),
        };
    }
    throw Exception('Demo: bilinmeyen işlem $fn');
  }

  // ------------------------------------------------------------- yönetim
  static final Map<String, dynamic> _firma = {'unvan': 'Örnek Ticaret', 'telefon': '0482 000 00 00'};

  static final List<Map<String, dynamic>> _kullanicilar = [
    {'user_id': 'demo-admin', 'eposta': 'admin@ticari.app', 'rol': 'admin', 'aktif': true, 'izinler': {}},
    {'user_id': 'demo-kullanici', 'eposta': 'kullanici@ticari.app', 'rol': 'kullanici', 'aktif': true, 'izinler': {}},
  ];
  static final List<Map<String, dynamic>> _gunluk = [];
  static void _gunlukYaz(String tablo, String islem, String ozet) => _gunluk.add({
        'id': _gunluk.length + 1, 'zaman': DateTime.now().toUtc().toIso8601String(), 'eposta': 'admin@ticari.app',
        'tablo': tablo, 'islem': islem, 'ozet': ozet,
      });

  // ------------------------------------------------------------- yedek
  static String? _sonYerelYedek;

  static Map<String, List<Map<String, dynamic>>> get _tablolar => {
        'ambar': _ambar, 'urun': _urun, 'cari': _cari, 'kasa': _kasa, 'fatura': _fatura,
        'stok_hareket': _stokH, 'cari_hareket': _cariH, 'kasa_hareket': _kasaH, 'cek': _cek, 'cek_hareket': _cekH,
      };

  /// Supabase'deki yedek_al() ile aynı biçim (tablolar demo veritabanının kendi yapısında).
  static Map<String, dynamic> _yedekAl() {
    final kopya = jsonDecode(jsonEncode({
      for (final e in _tablolar.entries) e.key: e.value,
      'numara': [for (final e in _numara.entries) {'anahtar': e.key, 'son': e.value}],
    })) as Map<String, dynamic>;
    return {
      'bicim': 'midyatziv-yedek', 'surum': 1, 'demo': true, 'sira': _sira,
      'tarih': DateTime.now().toUtc().toIso8601String(),
      'sayilar': {for (final e in kopya.entries) e.key: (e.value as List).length},
      'tablolar': kopya,
    };
  }

  static Map<String, dynamic> _yedekYukle(Map<String, dynamic> p) {
    if (p['bicim'] != 'midyatziv-yedek' || p['tablolar'] is! Map) throw Exception('Bu bir Midyatziv Panel yedeği değil');
    if (p['demo'] != true) throw Exception('Bu yedek bulut verisinden alınmış; demo modunda geri yüklenemez.');
    final t = Map<String, dynamic>.from(p['tablolar'] as Map);
    for (final ad in ['cek', 'cek_hareket']) {
      t[ad] ??= <dynamic>[]; // çeklerden önce alınmış yedek
    }
    for (final ad in [..._tablolar.keys, 'numara']) {
      if (t[ad] is! List) throw Exception('Yedekte $ad tablosu eksik');
    }
    final sayilar = <String, int>{};
    for (final e in _tablolar.entries) {
      e.value
        ..clear()
        ..addAll([for (final r in t[e.key] as List) Map<String, dynamic>.from(r as Map)]);
      sayilar[e.key] = e.value.length;
    }
    _numara
      ..clear()
      ..addAll({for (final r in t['numara'] as List) '${r['anahtar']}': (r['son'] as num).toInt()});
    _sira = max(_sira, (p['sira'] as num?)?.toInt() ?? 0);
    return {'sayilar': sayilar};
  }

  static int _urunKaydet(Map<String, dynamic> p) {
    final kod = '${p['kod'] ?? ''}'.trim(), ad = '${p['ad'] ?? ''}'.trim();
    if (kod.isEmpty || ad.isEmpty) throw Exception('Ürün kodu ve adı zorunlu');
    final id = p['id'];
    if (_urun.any((u) => u['kod'] == kod && u['id'] != id)) throw Exception('Bu ürün kodu zaten kullanılıyor');
    final ana = '${p['ana_birim'] ?? 'ADET'}'.trim().toUpperCase();
    final birimler = <Map<String, dynamic>>[];
    for (final b in (p['birimler'] as List? ?? [])) {
      final bb = Map<String, dynamic>.from(b as Map);
      bb['birim'] = '${bb['birim']}'.trim().toUpperCase();
      if (bb['birim'] == ana) bb['carpan'] = 1;
      final bk = '${bb['barkod'] ?? ''}'.trim();
      if (bk.isNotEmpty && _urun.any((u) => u['id'] != id && (u['birimler'] as List).any((x) => x['barkod'] == bk))) {
        throw Exception('Bu barkod başka bir üründe kayıtlı');
      }
      birimler.add(bb);
    }
    if (!birimler.any((b) => b['birim'] == ana)) birimler.insert(0, {'birim': ana, 'carpan': 1});
    final kayit = <String, dynamic>{
      'kod': kod, 'ad': ad, 'grup': p['grup'], 'ozel_kod': p['ozel_kod'], 'uretici_kodu': p['uretici_kodu'],
      'kdv': _d(p['kdv'] ?? 20), 'ana_birim': ana, 'min_stok': _d(p['min_stok']), 'aktif': p['aktif'] ?? true,
      'aciklama': p['aciklama'], 'birimler': birimler,
      'fiyatlar': [
        for (final f in (p['fiyatlar'] as List? ?? []))
          if (f['fiyat'] != null) Map<String, dynamic>.from(f as Map)
      ],
    };
    if (id == null) {
      kayit['id'] = _yeniId();
      _urun.add(kayit);
      return kayit['id'] as int;
    }
    _bul(_urun, id, 'Ürün').addAll(kayit);
    return id as int;
  }

  static int _cariKaydet(Map<String, dynamic> p) {
    final kod = '${p['kod'] ?? ''}'.trim(), ad = '${p['ad'] ?? ''}'.trim();
    if (kod.isEmpty || ad.isEmpty) throw Exception('Cari kodu ve unvanı zorunlu');
    final id = p['id'];
    if (_cari.any((c) => c['kod'] == kod && c['id'] != id)) throw Exception('Bu cari kodu zaten kullanılıyor');
    final kayit = Map<String, dynamic>.from(p)
      ..remove('id')
      ..['kod'] = kod
      ..['ad'] = ad
      ..['tur'] = (p['tur'] as num?)?.toInt() ?? 3
      ..['aktif'] = p['aktif'] ?? true;
    if (id == null) {
      kayit['id'] = _yeniId();
      _cari.add(kayit);
      return kayit['id'] as int;
    }
    _bul(_cari, id, 'Cari hesap').addAll(kayit);
    return id as int;
  }

  static void _faturaHareketSil(int id) {
    _stokH.removeWhere((h) => h['fatura_id'] == id);
    _cariH.removeWhere((h) => h['fatura_id'] == id);
    _kasaH.removeWhere((h) => h['fatura_id'] == id);
  }

  static int _faturaKaydet(Map<String, dynamic> p) {
    final tur = (p['tur'] as num?)?.toInt() ?? 0;
    if (!_faturaAd.containsKey(tur)) throw Exception('Fatura türü geçersiz');
    final tarih = '${p['tarih'] ?? ''}';
    if (tarih.isEmpty) throw Exception('Tarih zorunlu');
    final cari = _bul(_cari, p['cari_id'], 'Cari hesap');
    final satirlarIn = (p['satirlar'] as List? ?? []);
    if (satirlarIn.isEmpty) throw Exception('Faturada en az bir satır olmalı');
    final kdvDahil = p['kdv_dahil'] == true;
    final kasaId = p['nakit_kasa_id'];
    final yon = [1, 2, 3].contains(tur) ? 1 : ([6, 7, 8].contains(tur) ? -1 : 0);
    final cariBorc = [6, 7, 8, 9].contains(tur);

    Map<String, dynamic> f;
    if (p['id'] == null) {
      final onek = [7, 8, 9].contains(tur) ? 'SF' : ([2, 3].contains(tur) ? 'SI' : (tur == 6 ? 'AI' : 'AF'));
      f = {'id': _yeniId(), 'no': _no(onek), 'iptal': false};
      _fatura.add(f);
    } else {
      f = _bul(_fatura, p['id'], 'Fatura');
      if (f['iptal'] == true) throw Exception('Fatura iptal edilmiş');
      _faturaHareketSil(f['id'] as int);
    }
    final satirlar = <Map<String, dynamic>>[];
    var tBrut = 0.0, tInd = 0.0, tKdv = 0.0;
    var sira = 0;
    for (final s in satirlarIn) {
      sira++;
      final u = _bul(_urun, s['urun_id'], 'Satır $sira: ürün');
      final birim = '${s['birim'] ?? u['ana_birim']}';
      final b = (u['birimler'] as List).cast<Map>().where((x) => x['birim'] == birim).toList();
      if (b.isEmpty && birim != u['ana_birim']) {
        throw Exception('Satır $sira: ${u['kod']} ürününde $birim birimi tanımlı değil');
      }
      final carpan = b.isEmpty ? 1.0 : _d(b.first['carpan']);
      final miktar = _d(s['miktar']), fiyat = _d(s['fiyat']), ind = _d(s['indirim_orani']);
      final oran = s['kdv_orani'] == null ? _d(u['kdv']) : _d(s['kdv_orani']);
      if (miktar <= 0) throw Exception('Satır $sira: miktar sıfırdan büyük olmalı');
      var brut = miktar * fiyat;
      if (kdvDahil) brut = brut / (1 + oran / 100);
      brut = _y(brut);
      final indt = _y(brut * ind / 100);
      final tutar = brut - indt;
      final kdv = _y(tutar * oran / 100);
      satirlar.add({
        'tip': 0, 'stok_ref': u['id'], 'urun_id': u['id'], 'kod': u['kod'], 'ad': u['ad'], 'birim': birim,
        'carpan': carpan, 'miktar': miktar, 'fiyat': fiyat, 'indirim_orani': ind, 'tutar': tutar, 'kdv_orani': oran,
        'kdv': kdv, 'net': tutar + kdv, 'aciklama': s['aciklama']
      });
      tBrut += brut;
      tInd += indt;
      tKdv += kdv;
      if (yon != 0) {
        _stokH.add({
          'id': _yeniId(), 'tarih': tarih, 'urun_id': u['id'], 'ambar_no': p['ambar_no'] ?? 0,
          'miktar': yon * miktar * carpan, 'tutar': tutar, 'tur': 'fatura', 'fatura_id': f['id'], 'aciklama': f['no']
        });
      }
    }
    final net = _y(tBrut - tInd + tKdv);
    f.addAll({
      'tarih': tarih, 'tur': tur, 'cari_id': cari['id'], 'ambar_no': p['ambar_no'] ?? 0,
      'belge_no': p['belge_no'], 'aciklama': p['aciklama'], 'kdv_dahil': kdvDahil, 'nakit_kasa_id': kasaId,
      'brut': _y(tBrut), 'indirim': _y(tInd), 'kdv': _y(tKdv), 'net': net, 'satirlar': satirlar
    });
    _cariH.add({
      'id': _yeniId(), 'tarih': tarih, 'cari_id': cari['id'], 'tur': 'fatura', 'borc': cariBorc ? net : 0.0,
      'alacak': cariBorc ? 0.0 : net, 'no': f['no'], 'aciklama': p['aciklama'], 'fatura_id': f['id']
    });
    if (kasaId != null && net > 0) {
      final kh = {
        'id': _yeniId(), 'no': f['no'], 'tarih': tarih, 'kasa_id': kasaId, 'tur': cariBorc ? 'tahsilat' : 'odeme',
        'giris': cariBorc ? net : 0.0, 'cikis': cariBorc ? 0.0 : net, 'cari_id': cari['id'], 'fatura_id': f['id'],
        'aciklama': '${f['no']} peşin'
      };
      _kasaH.add(kh);
      _cariH.add({
        'id': _yeniId(), 'tarih': tarih, 'cari_id': cari['id'], 'tur': kh['tur'], 'borc': cariBorc ? 0.0 : net,
        'alacak': cariBorc ? net : 0.0, 'no': f['no'], 'aciklama': kh['aciklama'], 'fatura_id': f['id'],
        'kasa_hareket_id': kh['id']
      });
    }
    return f['id'] as int;
  }

  static int _kasaKaydet(Map<String, dynamic> p) {
    final tur = '${p['tur']}';
    if (!['tahsilat', 'odeme', 'masraf', 'gelir'].contains(tur)) throw Exception('İşlem türü geçersiz');
    _bul(_kasa, p['kasa_id'], 'Kasa');
    final tutar = _y(_d(p['tutar']));
    if (tutar <= 0) throw Exception('Tutar sıfırdan büyük olmalı');
    final cariVar = tur == 'tahsilat' || tur == 'odeme';
    if (cariVar) _bul(_cari, p['cari_id'], 'Cari hesap');
    String no;
    if (p['id'] != null) {
      final e = _kasaH.firstWhere((h) => h['id'] == p['id'] && h['fatura_id'] == null,
          orElse: () => throw Exception('Kasa işlemi bulunamadı'));
      if (e['cek_hareket_id'] != null) throw Exception('Bu kasa işlemi bir çekten geliyor; Çekler ekranından değiştirilir');
      no = e['no'] as String;
      _kasaH.remove(e);
      _cariH.removeWhere((c) => c['kasa_hareket_id'] == e['id']);
    } else {
      no = _no('KS');
    }
    final giris = tur == 'tahsilat' || tur == 'gelir';
    final kh = {
      'id': _yeniId(), 'no': no, 'tarih': p['tarih'], 'kasa_id': p['kasa_id'], 'tur': tur,
      'giris': giris ? tutar : 0.0, 'cikis': giris ? 0.0 : tutar, 'cari_id': cariVar ? p['cari_id'] : null,
      'fatura_id': null, 'aciklama': p['aciklama']
    };
    _kasaH.add(kh);
    if (cariVar) {
      _cariH.add({
        'id': _yeniId(), 'tarih': p['tarih'], 'cari_id': p['cari_id'], 'tur': tur,
        'borc': tur == 'odeme' ? tutar : 0.0, 'alacak': tur == 'tahsilat' ? tutar : 0.0, 'no': no,
        'aciklama': p['aciklama'], 'kasa_hareket_id': kh['id']
      });
    }
    return kh['id'] as int;
  }

  // ---------------------------------------------------------------- çek (08_cek.sql ile aynı kurallar)
  static const _cekDurumAd = {
    'portfoy': 'Portföyde', 'ciro': 'Ciro edildi', 'tahsil': 'Tahsil edildi', 'karsiliksiz': 'Karşılıksız',
    'iade': 'İade edildi', 'odenecek': 'Ödenecek', 'odendi': 'Ödendi',
  };
  static const _cekIslemAd = {
    'giris': 'Çek girişi', 'cikis': 'Kendi çekimiz verildi', 'ciro': 'Ciro edildi', 'tahsil': 'Tahsil edildi',
    'odendi': 'Ödendi', 'karsiliksiz': 'Karşılıksız', 'iade': 'İade', 'geri_geldi': 'Cirodan geri geldi',
  };

  static int? _cekRef(Map x) {
    final h = x['cek_hareket_id'];
    if (h == null) return null;
    return _cekH.firstWhere((c) => c['id'] == h, orElse: () => {'cek_id': null})['cek_id'] as int?;
  }

  static Map<String, dynamic> _cekJson(Map c) => {
        'ref': c['id'], 'no': c['no'], 'tur': c['tur'], 'tur_ad': c['tur'] == 1 ? 'Müşteri çeki' : 'Kendi çekimiz',
        'cek_no': c['cek_no'], 'banka': c['banka'], 'kesideci': c['kesideci'], 'vade': c['vade'], 'tutar': c['tutar'],
        'durum': c['durum'], 'durum_ad': _cekDurumAd[c['durum']], 'aciklama': c['aciklama'],
        'cari_ref': c['cari_id'], 'cari': _bul(_cari, c['cari_id'], 'Cari')['ad'],
        'ciro_cari_ref': c['ciro_cari_id'],
        'ciro_cari': c['ciro_cari_id'] == null ? null : _bul(_cari, c['ciro_cari_id'], 'Cari')['ad'],
      };

  static String? _bosIse(dynamic v) {
    final s = '${v ?? ''}'.trim();
    return s.isEmpty ? null : s;
  }

  static void _cekHareketYaz(Map c, String tarih, String islem, int? cari, int? kasa, String? onceki, int? oncekiCiro,
      String? acik, {double borc = 0, double alacak = 0, double giris = 0, double cikis = 0}) {
    final h = {
      'id': _yeniId(), 'cek_id': c['id'], 'tarih': tarih, 'islem': islem, 'cari_id': cari, 'kasa_id': kasa,
      'onceki_durum': onceki, 'onceki_ciro': oncekiCiro, 'aciklama': acik,
    };
    _cekH.add(h);
    if (cari != null && (borc > 0 || alacak > 0)) {
      _cariH.add({
        'id': _yeniId(), 'tarih': tarih, 'cari_id': cari, 'tur': 'cek_$islem', 'borc': borc, 'alacak': alacak,
        'no': c['no'], 'cek_hareket_id': h['id'],
        'aciklama': acik ?? ['Çek', c['cek_no'], c['banka'], 'vade ${c['vade']}'].where((e) => e != null).join(' '),
      });
    }
    if (kasa != null && (giris > 0 || cikis > 0)) {
      _kasaH.add({
        'id': _yeniId(), 'no': c['no'], 'tarih': tarih, 'kasa_id': kasa, 'tur': 'cek_$islem', 'giris': giris,
        'cikis': cikis, 'cari_id': c['cari_id'], 'fatura_id': null, 'cek_hareket_id': h['id'],
        'aciklama': acik ?? ['Çek', c['cek_no'], c['banka']].where((e) => e != null).join(' '),
      });
    }
  }

  static int _cekEkle(Map<String, dynamic> p) {
    final tur = (p['tur'] as num?)?.toInt() ?? 1;
    if (tur != 1 && tur != 2) throw Exception('Çek türü geçersiz');
    if (p['cari_id'] == null || !_cari.any((c) => c['id'] == p['cari_id'])) throw Exception('Cari hesap seçilmedi');
    if (_bosIse(p['vade']) == null) throw Exception('Vade tarihi zorunlu');
    final tutar = _y(_d(p['tutar']));
    if (tutar <= 0) throw Exception('Tutar sıfırdan büyük olmalı');
    final tarih = _bosIse(p['tarih']) ?? _gun(_bugun());
    final acik = _bosIse(p['aciklama']);
    final c = <String, dynamic>{
      'id': _yeniId(), 'no': _no('CK'), 'tur': tur, 'cek_no': _bosIse(p['cek_no']), 'banka': _bosIse(p['banka']),
      'kesideci': _bosIse(p['kesideci']), 'vade': p['vade'], 'tutar': tutar, 'cari_id': p['cari_id'],
      'ciro_cari_id': null, 'durum': tur == 1 ? 'portfoy' : 'odenecek', 'aciklama': acik,
    };
    _cek.add(c);
    if (tur == 1) {
      _cekHareketYaz(c, tarih, 'giris', c['cari_id'] as int, null, null, null, acik, alacak: tutar);
    } else {
      _cekHareketYaz(c, tarih, 'cikis', c['cari_id'] as int, null, null, null, acik, borc: tutar);
    }
    return c['id'] as int;
  }

  static int _cekIslem(Map<String, dynamic> p) {
    final c = _bul(_cek, p['cek_id'], 'Çek');
    final islem = '${p['islem']}';
    final tarih = _bosIse(p['tarih']) ?? _gun(_bugun());
    final acik = _bosIse(p['aciklama']);
    final kasa = p['kasa_id'] as int?;
    final cari = p['cari_id'] as int?;
    final tutar = _d(c['tutar']);
    final tur = c['tur'], durum = c['durum'] as String, ciro = c['ciro_cari_id'] as int?;
    if ((islem == 'tahsil' || islem == 'odendi') && (kasa == null || !_kasa.any((k) => k['id'] == kasa))) {
      throw Exception('Kasa seçilmedi');
    }
    if (islem == 'ciro' && tur == 1 && durum == 'portfoy') {
      if (cari == null || !_cari.any((x) => x['id'] == cari)) throw Exception('Cari hesap seçilmedi');
      if (cari == c['cari_id']) throw Exception('Çek, alındığı cariye ciro edilemez; iade seçin');
      _cekHareketYaz(c, tarih, 'ciro', cari, null, durum, ciro, acik, borc: tutar);
      c['durum'] = 'ciro';
      c['ciro_cari_id'] = cari;
    } else if (islem == 'tahsil' && tur == 1 && durum == 'portfoy') {
      _cekHareketYaz(c, tarih, 'tahsil', null, kasa, durum, ciro, acik, giris: tutar);
      c['durum'] = 'tahsil';
    } else if ((islem == 'karsiliksiz' || islem == 'iade') && tur == 1 && durum == 'portfoy') {
      _cekHareketYaz(c, tarih, islem, c['cari_id'] as int, null, durum, ciro, acik, borc: tutar);
      c['durum'] = islem;
    } else if (islem == 'geri_geldi' && tur == 1 && durum == 'ciro') {
      _cekHareketYaz(c, tarih, 'geri_geldi', ciro, null, durum, ciro, acik, alacak: tutar);
      c['durum'] = 'portfoy';
      c['ciro_cari_id'] = null;
    } else if (islem == 'odendi' && tur == 2 && durum == 'odenecek') {
      _cekHareketYaz(c, tarih, 'odendi', null, kasa, durum, ciro, acik, cikis: tutar);
      c['durum'] = 'odendi';
    } else if (islem == 'iade' && tur == 2 && durum == 'odenecek') {
      _cekHareketYaz(c, tarih, 'iade', c['cari_id'] as int, null, durum, ciro, acik, alacak: tutar);
      c['durum'] = 'iade';
    } else {
      throw Exception('Bu çek için bu işlem yapılamaz (çekin durumu: ${_cekDurumAd[durum]})');
    }
    return c['id'] as int;
  }

  static void _cekHareketSil(int h) {
    _cekH.removeWhere((x) => x['id'] == h);
    _cariH.removeWhere((x) => x['cek_hareket_id'] == h);
    _kasaH.removeWhere((x) => x['cek_hareket_id'] == h);
  }

  static void _cekGeriAl(int id) {
    final c = _bul(_cek, id, 'Çek');
    final hl = _cekH.where((h) => h['cek_id'] == id).toList();
    if (hl.isEmpty) throw Exception('Çek bulunamadı');
    final h = hl.last;
    if (h['onceki_durum'] == null) {
      for (final x in hl) {
        _cekHareketSil(x['id'] as int);
      }
      _cek.remove(c);
    } else {
      _cekHareketSil(h['id'] as int);
      c['durum'] = h['onceki_durum'];
      c['ciro_cari_id'] = h['onceki_ciro'];
    }
  }

  static Map<String, dynamic> _cekListe(String grup, String ara) {
    final a = ara.toLowerCase();
    final l = _cek.where((c) {
      final d = c['durum'];
      final grupta = switch (grup) {
        'portfoy' => d == 'portfoy',
        'verilen' => d == 'ciro' || d == 'odenecek',
        'kapanan' => ['tahsil', 'odendi', 'karsiliksiz', 'iade'].contains(d),
        _ => true,
      };
      if (!grupta) return false;
      if (a.isEmpty) return true;
      final j = _cekJson(c);
      return ['no', 'cek_no', 'banka', 'kesideci', 'cari', 'ciro_cari'].any((k) => '${j[k] ?? ''}'.toLowerCase().contains(a));
    }).toList()
      ..sort((x, y) => grup == 'kapanan'
          ? '${y['vade']}'.compareTo('${x['vade']}')
          : '${x['vade']}'.compareTo('${y['vade']}'));
    double top(String d) => _cek.where((c) => c['durum'] == d).fold(0.0, (t, c) => t + _d(c['tutar']));
    return {
      'kayitlar': [for (final c in l.take(300)) _cekJson(c)],
      'toplam': {'adet': l.length, 'tutar': l.fold(0.0, (t, c) => t + _d(c['tutar']))},
      'ozet': {'portfoy': top('portfoy'), 'ciro': top('ciro'), 'odenecek': top('odenecek')},
    };
  }

  // -------------------------------------------------------------- okuma
  static bool _icerir(Map m, List<String> alanlar, String ara) {
    if (ara.isEmpty) return true;
    final a = ara.toLowerCase();
    return alanlar.any((k) => '${m[k] ?? ''}'.toLowerCase().contains(a));
  }

  static Map<String, dynamic> _sayfala(List<Map<String, dynamic>> l, Map<String, String> p) {
    final s = int.tryParse(p['sayfa'] ?? '0') ?? 0;
    return {'kayitlar': l.skip(s * 50).take(50).toList(), 'devami': l.length > s * 50 + 50};
  }

  static (String, String) _aralik(Map<String, String> p, int gun) {
    final b = _bugun();
    return (p['bas'] ?? _gun(b.subtract(Duration(days: gun))), p['bit'] ?? _gun(b));
  }

  static bool _arada(String t, (String, String) a) => t.compareTo(a.$1) >= 0 && t.compareTo(a.$2) <= 0;

  static int? _id(String yol, String on) => yol.startsWith(on) ? int.tryParse(yol.substring(on.length)) : null;

  static String _sirala(Map h) => '${h['tarih']}${(h['id'] as int).toString().padLeft(9, '0')}';

  static Map<String, dynamic> _faturaOzet(Map f) {
    final c = _bul(_cari, f['cari_id'], 'Cari');
    final tr = f['tur'] as int;
    return {
      'ref': f['id'], 'fisno': f['no'], 'belgeno': f['belge_no'], 'tarih': f['tarih'], 'trcode': tr,
      'tur_ad': _faturaAd[tr], 'cari_kod': c['kod'], 'cari': c['ad'], 'brut': f['brut'], 'indirim': f['indirim'],
      'kdv': f['kdv'], 'net': f['net'], 'iade': [2, 3, 6].contains(tr), 'iptal': f['iptal'] == true,
      'yon': [2, 3, 7, 8, 9].contains(tr) ? 'satis' : 'alis', 'pesin': f['nakit_kasa_id'] != null
    };
  }

  static dynamic cevap(String yol, Map<String, String> p) {
    _hazirla();
    final ara = p['ara'] ?? '';
    if (yol == '/api/ambar') return {'kayitlar': _ambar, 'devami': false};
    if (yol == '/api/stok') {
      final l = _urun
          .where((u) =>
              u['aktif'] != false &&
              (_icerir(u, ['kod', 'ad'], ara) || (u['birimler'] as List).any((b) => b['barkod'] == ara)))
          .map((u) => <String, dynamic>{
                'ref': u['id'], 'kod': u['kod'], 'ad': u['ad'], 'grup': u['grup'], 'kdv_orani': u['kdv'],
                'birim': u['ana_birim'], 'miktar': _stok(u['id'] as int),
                'satis_fiyati': _fiyat(u, 'satis', u['ana_birim'] as String),
                'alis_fiyati': _fiyat(u, 'alis', u['ana_birim'] as String)
              })
          .toList();
      if (p['sirala'] == 'ad') l.sort((a, b) => '${a['ad']}'.compareTo('${b['ad']}'));
      if (p['sirala'] == 'miktar') l.sort((a, b) => _d(b['miktar']).compareTo(_d(a['miktar'])));
      return _sayfala(l, p);
    }
    final sid = _id(yol, '/api/stok/');
    if (sid != null) {
      final u = _bul(_urun, sid, 'Ürün');
      final depolar = <int, double>{};
      for (final h in _stokH.where((h) => h['urun_id'] == sid)) {
        depolar[h['ambar_no'] as int] = (depolar[h['ambar_no'] as int] ?? 0) + _d(h['miktar']);
      }
      final har = _stokH.where((h) => h['urun_id'] == sid).toList().reversed.take(40).map((h) {
        final f = h['fatura_id'] == null ? null : _fatura.firstWhere((x) => x['id'] == h['fatura_id']);
        final c = f == null ? null : _bul(_cari, f['cari_id'], 'Cari');
        return {
          'tarih': h['tarih'], 'trcode': f?['tur'],
          'tur_ad': f != null ? _faturaAd[f['tur']] : _hareketAd(h['tur'] as String),
          'io': _d(h['miktar']) >= 0 ? 1 : 4, 'miktar': _d(h['miktar']).abs(), 'tutar': h['tutar'],
          'fisno': f?['no'] ?? h['aciklama'], 'cari': c?['ad'], 'fatura_ref': f?['id']
        };
      }).toList();
      final birimler = (u['birimler'] as List).map((b) => Map<String, dynamic>.from(b as Map)).toList()
        ..sort((a, b) => _d(a['carpan']).compareTo(_d(b['carpan'])));
      return {
        ...u,
        'ref': u['id'], 'kdv_orani': u['kdv'], 'birim': u['ana_birim'], 'miktar': _stok(sid),
        'birimler': birimler,
        'barkodlar': [
          for (final b in birimler)
            if ('${b['barkod'] ?? ''}'.isNotEmpty) '${b['barkod']} (${b['birim']})'
        ],
        'fiyatlar': [
          for (final f in (u['fiyatlar'] as List))
            <String, dynamic>{
              ...(f as Map), 'tip': f['tur'] == 'alis' ? 1 : 2, 'kod': '${f['liste'] ?? 'GENEL'} / ${f['birim']}',
              'kdv_dahil': f['kdv_dahil'] == true ? 1 : 0
            }
        ],
        'depolar': [
          for (final e in depolar.entries)
            {'no': e.key, 'ad': _ambar.firstWhere((a) => a['no'] == e.key, orElse: () => {'ad': ''})['ad'], 'miktar': e.value}
        ],
        'hareketler': har,
      };
    }
    if (yol == '/api/cari') {
      var l = _cari.where((c) => c['aktif'] != false && _icerir(c, ['kod', 'ad', 'tel1'], ara)).toList();
      if (p['tur'] == 'alici') l = l.where((c) => c['tur'] == 1 || c['tur'] == 3).toList();
      if (p['tur'] == 'satici') l = l.where((c) => c['tur'] == 2 || c['tur'] == 3).toList();
      final r = l
          .map((c) => <String, dynamic>{
                'ref': c['id'], 'kod': c['kod'], 'ad': c['ad'], 'tur': c['tur'], 'sehir': c['sehir'], 'tel': c['tel1'],
                'bakiye': _cariBakiye(c['id'] as int)
              })
          .toList();
      if (p['sirala'] == 'ad') r.sort((a, b) => '${a['ad']}'.compareTo('${b['ad']}'));
      if (p['sirala'] == 'bakiye') r.sort((a, b) => _d(b['bakiye']).compareTo(_d(a['bakiye'])));
      if (p['sirala'] == 'bakiye_az') r.sort((a, b) => _d(a['bakiye']).compareTo(_d(b['bakiye'])));
      return _sayfala(r, p);
    }
    final cid = _id(yol, '/api/cari/');
    if (cid != null) {
      final c = _bul(_cari, cid, 'Cari hesap');
      final a = _aralik(p, 90);
      final h = _cariH.where((h) => h['cari_id'] == cid).toList()..sort((x, y) => _sirala(x).compareTo(_sirala(y)));
      final devir = h
          .where((x) => '${x['tarih']}'.compareTo(a.$1) < 0)
          .fold(0.0, (t, x) => t + _d(x['borc']) - _d(x['alacak']));
      var b = devir;
      final satirlar = <Map<String, dynamic>>[];
      for (final x in h.where((x) => _arada('${x['tarih']}', a))) {
        b += _d(x['borc']) - _d(x['alacak']);
        final f = x['fatura_id'] == null ? null : _fatura.firstWhere((y) => y['id'] == x['fatura_id']);
        satirlar.add({
          ...x, 'trcode': x['tur'],
          'tur_ad': x['tur'] == 'fatura' ? _faturaAd[f!['tur']] : _hareketAd(x['tur'] as String),
          'isaret': _d(x['borc']) > 0 ? 0 : 1, 'tutar': _d(x['borc']) + _d(x['alacak']), 'fisno': x['no'],
          'kaynak_ref': x['fatura_id'], 'fatura_mi': x['tur'] == 'fatura', 'kasa_ref': x['kasa_hareket_id'],
          'cek_ref': _cekRef(x), 'bakiye': b
        });
      }
      return {
        ...c, 'ref': c['id'], 'bakiye': _cariBakiye(cid),
        'ekstre': {'devir': devir, 'bas': a.$1, 'bit': a.$2, 'satirlar': satirlar}
      };
    }
    if (yol == '/api/fatura') {
      final a = _aralik(p, 30);
      final tur = p['tur'];
      final cari = int.tryParse(p['cari'] ?? '');
      final l = _fatura
          .where((f) {
            final tr = f['tur'] as int;
            if (tur == 'satis' && ![2, 3, 7, 8, 9].contains(tr)) return false;
            if (tur == 'alis' && ![1, 4, 6].contains(tr)) return false;
            if (cari != null && f['cari_id'] != cari) return false;
            return _arada('${f['tarih']}', a);
          })
          .map(_faturaOzet)
          .where((f) => _icerir(f, ['fisno', 'belgeno', 'cari', 'cari_kod'], ara))
          .toList()
        ..sort((x, y) => _sirala({'tarih': y['tarih'], 'id': y['ref']}).compareTo(_sirala({'tarih': x['tarih'], 'id': x['ref']})));
      final r = _sayfala(l, p);
      // İptal faturalar listede görünür ama toplama girmez (Supabase'deki api_fatura_liste ile aynı)
      final gecerli = l.where((f) => f['iptal'] != true);
      r['toplam'] = {
        'adet': gecerli.length,
        'net': gecerli.fold(0.0, (t, f) => t + (f['iade'] == true ? -1 : 1) * _d(f['net']))
      };
      return r;
    }
    final fid = _id(yol, '/api/fatura/');
    if (fid != null) {
      final f = _bul(_fatura, fid, 'Fatura');
      final c = _bul(_cari, f['cari_id'], 'Cari');
      return {
        ..._faturaOzet(f), 'cari_ref': c['id'], 'vergi_no': c['vergi_no'], 'vergi_dairesi': c['vergi_dairesi'],
        'aciklama1': f['aciklama'], 'aciklama': f['aciklama'], 'ambar': f['ambar_no'], 'kdv_dahil': f['kdv_dahil'],
        'nakit_kasa_id': f['nakit_kasa_id'], 'iptal': f['iptal'], 'satirlar': f['satirlar'],
        'cari_adres': [c['adres1'], c['adres2'], c['ilce'], c['sehir']].where((e) => '${e ?? ''}'.isNotEmpty).join(', '),
        'cari_tel': c['tel1'],
      };
    }
    if (yol == '/api/cek') return _cekListe(p['grup'] ?? '', ara);
    final ckid = _id(yol, '/api/cek/');
    if (ckid != null) {
      final c = _bul(_cek, ckid, 'Çek');
      return {
        ..._cekJson(c),
        'hareketler': [
          for (final h in _cekH.where((h) => h['cek_id'] == ckid))
            {
              'id': h['id'], 'tarih': h['tarih'], 'islem': h['islem'], 'islem_ad': _cekIslemAd[h['islem']],
              'cari': h['cari_id'] == null ? null : _bul(_cari, h['cari_id'], 'Cari')['ad'],
              'kasa': h['kasa_id'] == null ? null : _bul(_kasa, h['kasa_id'], 'Kasa')['ad'], 'aciklama': h['aciklama'],
            }
        ],
      };
    }
    if (yol == '/api/kasa') {
      return {
        'devami': false,
        'kayitlar': [for (final k in _kasa) {...k, 'ref': k['id'], 'bakiye': _kasaBakiye(k['id'] as int)}]
      };
    }
    final kid = _id(yol, '/api/kasa/');
    if (kid != null) {
      final k = _bul(_kasa, kid, 'Kasa');
      final a = _aralik(p, 30);
      final h = _kasaH.where((h) => h['kasa_id'] == kid).toList()..sort((x, y) => _sirala(x).compareTo(_sirala(y)));
      final devir = h
          .where((x) => '${x['tarih']}'.compareTo(a.$1) < 0)
          .fold(0.0, (t, x) => t + _d(x['giris']) - _d(x['cikis']));
      var b = devir, g = 0.0, c = 0.0;
      final satirlar = <Map<String, dynamic>>[];
      for (final x in h.where((x) => _arada('${x['tarih']}', a))) {
        b += _d(x['giris']) - _d(x['cikis']);
        g += _d(x['giris']);
        c += _d(x['cikis']);
        final cari = x['cari_id'] == null ? null : _bul(_cari, x['cari_id'], 'Cari');
        satirlar.add({
          ...x, 'trcode': x['tur'], 'tur_ad': _hareketAd(x['tur'] as String), 'fisno': x['no'], 'unvan': cari?['ad'],
          'fatura_ref': x['fatura_id'], 'cek_ref': _cekRef(x), 'bakiye': b
        });
      }
      return {
        'ref': k['id'], 'kod': k['kod'], 'ad': k['ad'], 'devir': devir, 'giris': g, 'cikis': c, 'bakiye': b,
        'satirlar': satirlar
      };
    }
    if (yol == '/api/rapor/ozet') {
      final a = _aralik(p, 0);
      final fl = _fatura.where((f) => f['iptal'] != true && _arada('${f['tarih']}', a)).toList();
      Map<String, dynamic> top(List<int> t) {
        final x = fl.where((f) => t.contains(f['tur'])).toList();
        return {
          'adet': x.length,
          'net': x.fold(0.0, (s, f) => s + _d(f['net'])),
          'kdv': x.fold(0.0, (s, f) => s + _d(f['kdv']))
        };
      }

      final per = top([7]), tp = top([8]), hz = top([9]), si = top([2, 3]), al = top([1, 4]), ai = top([6]);
      final gunluk = <String, double>{};
      final urun = <int, Map<String, dynamic>>{};
      final mus = <int, Map<String, dynamic>>{};
      for (final f in fl) {
        final tr = f['tur'] as int;
        if ([2, 3, 7, 8, 9].contains(tr)) {
          gunluk['${f['tarih']}'] = (gunluk['${f['tarih']}'] ?? 0) + ([2, 3].contains(tr) ? -1 : 1) * _d(f['net']);
        }
        if (![7, 8].contains(tr)) continue;
        final c = _bul(_cari, f['cari_id'], 'Cari');
        final m = mus.putIfAbsent(c['id'] as int, () => {'ref': c['id'], 'kod': c['kod'], 'ad': c['ad'], 'adet': 0, 'tutar': 0.0});
        m['adet'] = (m['adet'] as int) + 1;
        m['tutar'] = _d(m['tutar']) + _d(f['net']);
        for (final s in f['satirlar'] as List) {
          final u = urun.putIfAbsent(
              s['urun_id'] as int, () => {'ref': s['urun_id'], 'kod': s['kod'], 'ad': s['ad'], 'miktar': 0.0, 'tutar': 0.0});
          u['miktar'] = _d(u['miktar']) + _d(s['miktar']) * _d(s['carpan']);
          u['tutar'] = _d(u['tutar']) + _d(s['tutar']);
        }
      }
      List<Map<String, dynamic>> ilk10(Iterable<Map<String, dynamic>> x) =>
          (x.toList()..sort((a, b) => _d(b['tutar']).compareTo(_d(a['tutar'])))).take(10).toList();
      final kh = _kasaH.where((h) => _arada('${h['tarih']}', a));
      var alacak = 0.0, borc = 0.0;
      for (final c in _cari) {
        final b = _cariBakiye(c['id'] as int);
        if (b > 0) {
          alacak += b;
        } else {
          borc -= b;
        }
      }
      return {
        'bas': a.$1, 'bit': a.$2, 'perakende_satis': per, 'toptan_satis': tp, 'hizmet_satis': hz, 'satis_iade': si,
        'alis': al, 'alis_iade': ai,
        'net_satis': _d(per['net']) + _d(tp['net']) + _d(hz['net']) - _d(si['net']),
        'net_alis': _d(al['net']) - _d(ai['net']),
        'kasa': {
          'giris': kh.fold(0.0, (t, h) => t + _d(h['giris'])),
          'cikis': kh.fold(0.0, (t, h) => t + _d(h['cikis']))
        },
        'gunluk': (gunluk.entries.toList()..sort((x, y) => x.key.compareTo(y.key)))
            .map((e) => {'gun': e.key, 'satis': e.value})
            .toList(),
        'en_cok_satan': ilk10(urun.values),
        'en_iyi_musteri': ilk10(mus.values),
        'cari_toplam': {'alacak': alacak, 'borc': borc},
        'kritik_stok': [
          for (final u in _urun)
            if (_d(u['min_stok']) > 0 && _stok(u['id'] as int) < _d(u['min_stok']))
              {
                'ref': u['id'], 'kod': u['kod'], 'ad': u['ad'], 'miktar': _stok(u['id'] as int),
                'min_stok': u['min_stok'], 'birim': u['ana_birim']
              }
        ],
      };
    }
    throw Exception('Demo: bilinmeyen adres $yol');
  }
}
