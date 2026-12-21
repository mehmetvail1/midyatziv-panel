import 'bicim.dart';

/// Logo'dan aktarım kontrol raporunun bir satırı.
class KontrolSatiri {
  final String ad;
  final double logo;
  final double site;
  final bool tutar;
  final bool tamam;
  const KontrolSatiri(this.ad, this.logo, this.site, {this.tutar = false, required this.tamam});
  String get logoMetin => tutar ? para(logo) : miktar(logo);
  String get siteMetin => tutar ? para(site) : miktar(site);
}

const _kalemler = <(String, String, bool)>[
  ('urun', 'Ürün kartı', false),
  ('cari', 'Cari kart', false),
  ('kasa', 'Kasa kartı', false),
  ('cari_bakiye', 'Cari bakiyeleri toplamı (borç - alacak)', true),
  ('kasa_bakiye', 'Kasa bakiyeleri toplamı', true),
  ('stok_miktar', 'Eldeki stok toplamı (ana birim)', false),
  ('barkod', 'Barkod', false),
  ('fiyat', 'Fiyat kaydı', false),
];

/// LogoAktarim'in Logo'dan okuduğu toplamlarla sitedeki (logo_kontrol()) toplamları karşılaştırır.
/// Tutarlarda 1 kuruş, miktarlarda 0,0001 fark yuvarlama sayılır.
List<KontrolSatiri> logoKontrolKarsilastir(Map logo, Map site) => [
      for (final (k, ad, p) in _kalemler)
        if (logo.containsKey(k))
          KontrolSatiri(ad, sayiOf(logo[k]), sayiOf(site[k]),
              tutar: p, tamam: (sayiOf(logo[k]) - sayiOf(site[k])).abs() < (p ? 0.005 : 0.00005)),
    ];

/// Eski LogoAktarim sürümlerinin dosyalarında Logo toplamları yoktur; o zaman dosyadaki satırlardan
/// hesaplanır (bu durumda yalnızca dosyanın siteye eksiksiz geçtiği denetlenmiş olur).
Map<String, dynamic> logoToplamlari(Map<String, dynamic> dosya) {
  if (dosya['kontrol'] is Map) return Map<String, dynamic>.from(dosya['kontrol'] as Map);
  List l(String k) => (dosya[k] as List?) ?? const [];
  final urunler = l('urunler').cast<Map>();
  return {
    'urun': urunler.length,
    'cari': l('cariler').length,
    'kasa': l('kasalar').length,
    'cari_bakiye': l('cariler').fold<double>(0, (t, c) => t + sayiOf((c as Map)['bakiye'])),
    'kasa_bakiye': l('kasalar').fold<double>(0, (t, c) => t + sayiOf((c as Map)['bakiye'])),
    'stok_miktar': l('stoklar').fold<double>(0, (t, c) => t + sayiOf((c as Map)['miktar'])),
    'barkod': {
      for (final u in urunler)
        for (final b in (u['barkodlar'] as List? ?? const [])) if ('${b['barkod'] ?? ''}'.trim().isNotEmpty) '${b['barkod']}'.trim()
    }.length,
    'fiyat': urunler.fold<int>(0, (t, u) => t + ((u['fiyatlar'] as List?)?.length ?? 0)),
  };
}
