import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Bilgisayara indirilen yedek dosyası (.mzy).
///
/// Veriler (yedek_al() çıktısı) kullanıcının seçtiği şifreyle AES-256-GCM ile şifrelenir; anahtar
/// şifreden PBKDF2-SHA256 ile türetilir. Dosyanın açık kısmında yalnızca biçim bilgisi ve alınma
/// zamanı vardır; ürün, cari, tutar gibi hiçbir bilgi şifresiz yazılmaz. GCM etiketi sayesinde
/// yanlış şifre ya da bozulmuş dosya kesin olarak anlaşılır.
const yedekUzantisi = 'mzy';
const _bicim = 'midyatziv-yedek-sifreli';
const varsayilanTur = 210000;

class YedekHatasi implements Exception {
  final String mesaj;
  YedekHatasi(this.mesaj);
  @override
  String toString() => mesaj;
}

String yedekDosyaAdi(DateTime t) {
  String iki(int n) => n.toString().padLeft(2, '0');
  return 'midyatziv-yedek-${t.year}-${iki(t.month)}-${iki(t.day)}-${iki(t.hour)}${iki(t.minute)}.$yedekUzantisi';
}

Future<SecretKey> _anahtar(String sifre, List<int> tuz, int tur) =>
    Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: tur, bits: 256)
        .deriveKeyFromPassword(password: sifre, nonce: tuz);

/// Veriyi şifreler ve dosya baytlarını döndürür.
Future<Uint8List> yedekSifrele(Map<String, dynamic> veri, String sifre, {int tur = varsayilanTur}) async {
  final aes = AesGcm.with256bits();
  final tuz = SecretKeyData.random(length: 16).bytes;
  final anahtar = await _anahtar(sifre, tuz, tur);
  final kutu = await aes.encrypt(utf8.encode(jsonEncode(veri)), secretKey: anahtar);
  final dosya = {
    'bicim': _bicim,
    'surum': 1,
    'olusturma': DateTime.now().toUtc().toIso8601String(),
    'anahtar': {'ad': 'pbkdf2-sha256', 'tur': tur, 'tuz': base64Encode(tuz)},
    'sifreleme': {'ad': 'aes-256-gcm', 'iv': base64Encode(kutu.nonce), 'etiket': base64Encode(kutu.mac.bytes)},
    'veri': base64Encode(kutu.cipherText),
  };
  return Uint8List.fromList(utf8.encode(jsonEncode(dosya)));
}

/// Dosyanın şifresiz kısmı: biçim doğru mu, ne zaman alınmış.
DateTime? yedekDosyaTarihi(List<int> bayt) {
  final d = _oku(bayt);
  return DateTime.tryParse('${d['olusturma'] ?? ''}')?.toLocal();
}

Map<String, dynamic> _oku(List<int> bayt) {
  try {
    final d = jsonDecode(utf8.decode(bayt));
    if (d is Map<String, dynamic> && d['bicim'] == _bicim) return d;
  } catch (_) {}
  throw YedekHatasi('Bu dosya bir Midyatziv Panel yedeği değil.');
}

/// Dosyayı şifresiyle açar. Şifre yanlışsa ya da dosya bozulmuşsa YedekHatasi verir.
Future<Map<String, dynamic>> yedekCoz(List<int> bayt, String sifre) async {
  final d = _oku(bayt);
  if ((d['surum'] as num? ?? 0) > 1) {
    throw YedekHatasi('Bu yedek sitenin daha yeni bir sürümüyle alınmış. Önce sayfayı yenileyin.');
  }
  try {
    final k = d['anahtar'] as Map, s = d['sifreleme'] as Map;
    final anahtar = await _anahtar(sifre, base64Decode(k['tuz'] as String), (k['tur'] as num).toInt());
    final kutu = SecretBox(base64Decode(d['veri'] as String),
        nonce: base64Decode(s['iv'] as String), mac: Mac(base64Decode(s['etiket'] as String)));
    final acik = await AesGcm.with256bits().decrypt(kutu, secretKey: anahtar);
    final veri = jsonDecode(utf8.decode(acik));
    if (veri is! Map<String, dynamic> || veri['bicim'] != 'midyatziv-yedek') throw YedekHatasi('Yedeğin içeriği okunamadı.');
    return veri;
  } on SecretBoxAuthenticationError {
    throw YedekHatasi('Şifre yanlış ya da dosya bozulmuş.');
  } on YedekHatasi {
    rethrow;
  } catch (_) {
    throw YedekHatasi('Yedek dosyası bozulmuş, açılamadı.');
  }
}

/// Yedekteki kayıt sayılarının okunur özeti.
String yedekOzeti(Map<String, dynamic> veri) {
  final s = (veri['sayilar'] as Map?) ?? const {};
  int n(String k) => (s[k] as num?)?.toInt() ?? 0;
  return '${n('urun')} ürün, ${n('cari')} cari, ${n('fatura')} fatura, ${n('kasa')} kasa, '
      '${n('stok_hareket') + n('kasa_hareket') + n('cari_hareket')} hareket';
}
