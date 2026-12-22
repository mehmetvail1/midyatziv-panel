import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'demo_veri.dart';

// Derleme sırasında verilebilir: --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
const _varsayilanUrl = String.fromEnvironment('SUPABASE_URL');
const _varsayilanAnahtar = String.fromEnvironment('SUPABASE_ANON_KEY');

/// Uygulama ayarları: bulut (Supabase) bağlantısı veya demo modu.
class Ayarlar {
  static SharedPreferences? _p;
  static final Map<String, Object> _bellek = {};

  static Future<void> yukle() async {
    try {
      _p = await SharedPreferences.getInstance();
    } catch (_) {
      _p = null;
    }
  }

  static String _s(String k) => (_p?.getString(k) ?? _bellek[k] as String?) ?? '';

  /// Bağlantı bilgileri derleme sırasında siteye gömülü mü? (Öyleyse ekranda gösterilmez, değiştirilemez.)
  static bool get gomulu => _varsayilanUrl.isNotEmpty && _varsayilanAnahtar.isNotEmpty;
  static String get url => gomulu ? _varsayilanUrl : _s('sb_url');
  static String get anahtar => gomulu ? _varsayilanAnahtar : _s('sb_anahtar');
  static bool get bulutAyarli => url.isNotEmpty && anahtar.isNotEmpty;
  static bool get demo => (_p?.getBool('demo2') ?? _bellek['demo2'] as bool?) ?? !bulutAyarli;

  static Future<void> kaydet({required String url, required String anahtar, required bool demo}) async {
    _bellek['sb_url'] = url.trim();
    _bellek['sb_anahtar'] = anahtar.trim();
    _bellek['demo2'] = demo;
    try {
      await _p?.setString('sb_url', url.trim());
      await _p?.setString('sb_anahtar', anahtar.trim());
      await _p?.setBool('demo2', demo);
    } catch (_) {}
  }
}

class ApiHatasi implements Exception {
  final String mesaj;
  ApiHatasi(this.mesaj);
  @override
  String toString() => mesaj;
}

/// Bulut bağlantısı ve oturum.
class Bulut {
  static bool _hazir = false;
  static String? _hazirUrl;

  static Future<void> baslat() async {
    if (Ayarlar.demo || !Ayarlar.bulutAyarli) return;
    if (_hazir && _hazirUrl == Ayarlar.url) return;
    if (_hazir) {
      await Supabase.instance.dispose();
      _hazir = false;
    }
    await Supabase.initialize(url: Ayarlar.url, anonKey: Ayarlar.anahtar);
    _hazir = true;
    _hazirUrl = Ayarlar.url;
  }

  static SupabaseClient get istemci {
    if (!_hazir) throw ApiHatasi('Bulut bağlantısı ayarlanmamış. Ayarlar ekranından girin.');
    return Supabase.instance.client;
  }

  static bool get girisYapildi => Ayarlar.demo || (_hazir && Supabase.instance.client.auth.currentSession != null);
  static String? get kullanici => _hazir ? Supabase.instance.client.auth.currentUser?.email : null;

  /// Kullanıcı adı "@" içermiyorsa e-posta biçimine çevrilir (ör. mehmet -> mehmet@ticari.app).
  static String eposta(String kullanici) {
    final k = kullanici.trim().toLowerCase();
    return k.contains('@') ? k : '$k@ticari.app';
  }

  static Future<void> giris(String kullanici, String sifre) async {
    await baslat();
    try {
      await istemci.auth.signInWithPassword(email: eposta(kullanici), password: sifre);
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      if (m.contains('invalid')) throw ApiHatasi('Kullanıcı adı veya şifre hatalı.');
      throw ApiHatasi('Giriş yapılamadı: ${e.message}');
    } on ApiHatasi {
      rethrow;
    } catch (e) {
      throw ApiHatasi('Sunucuya ulaşılamadı. İnternet bağlantınızı kontrol edin.\n($e)');
    }
    // Hesap açabilen herkes giriş yapabilir; verilere yalnızca "yetkili" listesindeki kullanıcı erişir.
    bool? yetkili;
    try {
      final r = await istemci.rpc('yetkili_mi').timeout(const Duration(seconds: 15));
      if (r is bool) yetkili = r;
    } catch (_) {
      // Veritabanında henüz güvenlik güncellemesi (04_guvenlik.sql) yoksa denetim atlanır.
    }
    if (yetkili == false) {
      var kapali = false;
      try {
        final r = await istemci.rpc('benim_rolum').timeout(const Duration(seconds: 15));
        kapali = r is Map && r['aktif'] == false;
      } catch (_) {}
      await istemci.auth.signOut();
      throw ApiHatasi(kapali
          ? 'Bu hesabın girişi yönetici tarafından kapatılmış.'
          : 'Bu kullanıcıya verilere erişim yetkisi verilmemiş.');
    }
  }

  static Future<void> cikis() async {
    if (_hazir) await Supabase.instance.client.auth.signOut();
  }

  /// Önemli işlemlerden önce (yedek indirme, geri yükleme) şifreyi yeniden sorar.
  static Future<void> sifreDogrula(String sifre) async {
    if (Ayarlar.demo) {
      if (sifre.isEmpty) throw ApiHatasi('Şifrenizi girin.');
      return;
    }
    final e = istemci.auth.currentUser?.email;
    if (e == null) throw ApiHatasi('Oturum sona erdi, tekrar giriş yapın.');
    try {
      await istemci.auth.signInWithPassword(email: e, password: sifre);
    } on AuthException catch (h) {
      if (h.message.toLowerCase().contains('invalid')) throw ApiHatasi('Site şifresi yanlış.');
      throw ApiHatasi('Şifre denetlenemedi: ${h.message}');
    } catch (h) {
      throw ApiHatasi('Sunucuya ulaşılamadı: $h');
    }
  }

  static Future<void> sifreDegistir(String yeni) async {
    await istemci.auth.updateUser(UserAttributes(password: yeni));
  }
}

/// Ekranların kullandığı tek erişim noktası. Okumalar "yol" ile, yazmalar rpc ile yapılır.
class Api {
  static Future<dynamic> get(String yol, [Map<String, String?> params = const {}]) async {
    final p = <String, String>{};
    params.forEach((k, v) {
      if (v != null && v.isNotEmpty) p[k] = v;
    });
    if (Ayarlar.demo) {
      await Future.delayed(const Duration(milliseconds: 200));
      return DemoVeri.cevap(yol, p);
    }
    final (fn, args) = _eslestir(yol, p);
    return rpc(fn, args);
  }

  /// Veritabanı fonksiyonu çağırır (fatura_kaydet, urun_kaydet ...).
  static Future<dynamic> rpc(String fn, [Map<String, dynamic>? args]) async {
    if (Ayarlar.demo) {
      await Future.delayed(const Duration(milliseconds: 200));
      return DemoVeri.yaz(fn, args ?? const {});
    }
    try {
      return await Bulut.istemci.rpc(fn, params: args).timeout(const Duration(seconds: 30));
    } on PostgrestException catch (e) {
      throw ApiHatasi(_temizle(e.message));
    } on AuthException catch (e) {
      throw ApiHatasi('Oturum sona erdi, tekrar giriş yapın. (${e.message})');
    } on TimeoutException {
      throw ApiHatasi('Sunucu yanıt vermedi. İnternet bağlantınızı kontrol edin.');
    } on ApiHatasi {
      rethrow;
    } catch (e) {
      throw ApiHatasi('Sunucuya ulaşılamadı: $e');
    }
  }

  static String _temizle(String m) {
    if (m.contains('JWT') || m.contains('permission denied')) {
      return 'Yetki yok: oturum sona ermiş olabilir, tekrar giriş yapın.';
    }
    if (m.contains('row-level security')) {
      return 'Bu kullanıcının kayıt yapma yetkisi yok.';
    }
    if (RegExp(r'(yedek_|logo_kontrol|yonetim_|benim_rolum|api_cek_|cek_ekle|cek_islem|cek_geri_al)').hasMatch(m) &&
        (m.contains('Could not find') || m.contains('does not exist') || m.contains('schema cache'))) {
      return 'Bu özellik için veritabanı güncellemesi henüz yapılmamış.';
    }
    if (m.contains('statement timeout')) {
      return 'İşlem çok uzun sürdü ve sunucu tarafından durduruldu. Tekrar deneyin.';
    }
    return m;
  }

  static int? _id(String yol, String on) => yol.startsWith(on) ? int.tryParse(yol.substring(on.length)) : null;

  static (String, Map<String, dynamic>) _eslestir(String yol, Map<String, String> p) {
    int sayfa() => int.tryParse(p['sayfa'] ?? '0') ?? 0;
    switch (yol) {
      case '/api/stok':
        return ('api_stok_liste', {'p_ara': p['ara'] ?? '', 'p_sayfa': sayfa(), 'p_sirala': p['sirala'] ?? 'kod'});
      case '/api/cari':
        return ('api_cari_liste', {
          'p_ara': p['ara'] ?? '',
          'p_sayfa': sayfa(),
          'p_tur': p['tur'] ?? '',
          'p_sirala': p['sirala'] ?? 'kod',
        });
      case '/api/fatura':
        return ('api_fatura_liste', {
          'p_ara': p['ara'] ?? '',
          'p_sayfa': sayfa(),
          'p_tur': p['tur'] ?? '',
          'p_cari': int.tryParse(p['cari'] ?? ''),
          'p_bas': p['bas'],
          'p_bit': p['bit'],
        });
      case '/api/kasa':
        return ('api_kasa_liste', {});
      case '/api/ambar':
        return ('api_ambar_liste', {});
      case '/api/cek':
        return ('api_cek_liste', {'p_grup': p['grup'] ?? '', 'p_ara': p['ara'] ?? ''});
      case '/api/rapor/ozet':
        return ('api_rapor_ozet', {'p_bas': p['bas'], 'p_bit': p['bit']});
    }
    final s = _id(yol, '/api/stok/');
    if (s != null) return ('api_stok_detay', {'p_id': s});
    final c = _id(yol, '/api/cari/');
    if (c != null) return ('api_cari_detay', {'p_id': c, 'p_bas': p['bas'], 'p_bit': p['bit']});
    final f = _id(yol, '/api/fatura/');
    if (f != null) return ('api_fatura_detay', {'p_id': f});
    final ck = _id(yol, '/api/cek/');
    if (ck != null) return ('api_cek_detay', {'p_id': ck});
    final k = _id(yol, '/api/kasa/');
    if (k != null) return ('api_kasa_detay', {'p_id': k, 'p_bas': p['bas'], 'p_bit': p['bit']});
    throw ApiHatasi('Bilinmeyen adres: $yol');
  }
}
