import 'api.dart';

/// Giriş yapan hesabın rolü (yönetici / kullanıcı) ve kullanıcı izinleri.
/// Asıl denetim veritabanındadır (06_yonetim.sql); burada yalnızca ekranda neyin gösterileceği belirlenir.
class Yetki {
  static String rol = 'admin';
  static bool aktif = true;
  static Map<String, dynamic> izinler = const {};

  static bool get yonetici => rol == 'admin';

  /// Demo modunda rol: kullanıcı. Yedekleme ve Yönetim yalnızca yönetici hesabıyla girilince görünür.
  /// (Testler yönetici ekranlarını denemek için 'admin' yapar.)
  static String demoRol = 'kullanici';

  /// Kullanıcıda izin yazılmamışsa: günlük işler açık, yedek alma ve Logo aktarımı kapalı (veritabanıyla aynı kural).
  static const kapaliBaslayan = {'yedek_al', 'logo_aktar'};
  static bool varsayilan(String ad) => !kapaliBaslayan.contains(ad);

  static bool izin(String ad) => yonetici || (izinler[ad] is bool ? izinler[ad] as bool : varsayilan(ad));

  static const izinAdlari = {
    'fiyat_degistir': 'Ürün fiyatlarını değiştirebilir',
    'fatura_iptal': 'Fatura iptal edebilir',
    'fatura_sil': 'Fatura silebilir',
    'kasa_sil': 'Kasa ve çek işlemi silebilir / geri alabilir',
    'yedek_al': 'Bilgisayara yedek alabilir',
    'yedek_gor': 'Son yedeğin zamanını görebilir',
    'logo_aktar': 'Logo\'dan veri aktarabilir',
  };

  /// Rolü veritabanından okur. Veritabanı henüz 06_yonetim.sql ile güncellenmemişse herkes yönetici sayılır
  /// (eski davranış).
  static Future<void> yukle() async {
    if (Ayarlar.demo) {
      rol = demoRol;
      aktif = true;
      izinler = const {};
      return;
    }
    try {
      final r = await Api.rpc('benim_rolum');
      if (r is Map) {
        rol = '${r['rol'] ?? 'kullanici'}';
        aktif = r['aktif'] != false;
        izinler = Map<String, dynamic>.from((r['izinler'] as Map?) ?? const {});
      } else {
        rol = 'kullanici';
        izinler = const {};
      }
    } catch (e) {
      if ('$e'.contains('benim_rolum') || '$e'.contains('güncellemesi')) {
        rol = 'admin';
        izinler = const {};
      } else {
        rol = 'kullanici';
      }
    }
  }
}
