import 'bicim.dart';

/// Ürün birimleri (KOLİ / PAKET / ADET) için ortak hesaplar.
///
/// Her birim satırı: {birim, carpan, ic_birim, ic_adet}. carpan, 1 birimin ana birim
/// (stokta sayılan en küçük birim) cinsinden karşılığıdır: KOLİ 120, PAKET 12, ADET 1.
/// ic_birim/ic_adet "1 KOLİ içinde 10 PAKET" bilgisini taşır; Logo'dan gelen kartlarda
/// boş olabilir, o zaman çarpanlardan tahmin edilir.

const _yakin = 1e-6;

double _carpanOf(Map b) => sayiOf(b['carpan']) <= 0 ? 1 : sayiOf(b['carpan']);

/// İç birimi boş olan birimler için çarpanlara bakarak içindeki birimi bulur:
/// KOLİ 120 ve PAKET 12 ise "1 KOLİ içinde 10 PAKET". Uymazsa ana birim kullanılır.
List<Map<String, dynamic>> birimleriTamamla(List<Map> birimler, String ana) {
  final sonuc = <Map<String, dynamic>>[for (final b in birimler) Map<String, dynamic>.from(b)];
  for (final b in sonuc) {
    final ad = metin(b['birim']);
    final c = _carpanOf(b);
    if (ad == ana || c <= 1 || metin(b['ic_birim']).isNotEmpty) continue;
    Map<String, dynamic>? enIyi;
    for (final x in sonuc) {
      final xc = _carpanOf(x);
      if (identical(x, b) || metin(x['birim']) == ana || xc <= 1 || xc >= c - _yakin) continue;
      final oran = c / xc;
      if ((oran - oran.roundToDouble()).abs() > _yakin) continue;
      if (enIyi == null || xc > _carpanOf(enIyi)) enIyi = x;
    }
    if (enIyi != null) {
      b['ic_birim'] = metin(enIyi['birim']);
      b['ic_adet'] = (c / _carpanOf(enIyi)).roundToDouble();
    } else {
      b['ic_birim'] = ana;
      b['ic_adet'] = c;
    }
  }
  return sonuc;
}

/// "1 KOLİ = 10 PAKET = 120 ADET" biçiminde açıklama. Ana birim için yalnızca adını verir.
String birimZinciri(String birim, List<Map> birimler, String ana) {
  if (birim.isEmpty || birim == ana) return birim;
  final tum = birimleriTamamla(birimler, ana);
  final bul = {for (final b in tum) metin(b['birim']): b};
  final bas = bul[birim];
  if (bas == null) return birim;
  final c0 = _carpanOf(bas);
  final parca = ['1 $birim'];
  final gorulen = <String>{birim};
  var simdiki = bas;
  while (true) {
    final ic = metin(simdiki['ic_birim']);
    if (ic.isEmpty || ic == ana || gorulen.contains(ic) || bul[ic] == null) break;
    gorulen.add(ic);
    simdiki = bul[ic]!;
    parca.add('${miktar(c0 / _carpanOf(simdiki))} $ic');
  }
  parca.add('${miktar(c0)} $ana');
  return parca.join(' = ');
}

/// Ana birim cinsinden miktarı büyük birimlere böler: 250 ADET -> "2 KOLİ 1 PAKET 10 ADET".
/// Ürünün ana birimden başka birimi yoksa ya da miktar en küçük birimden azsa boş döner.
String miktarDokumu(double m, List<Map> birimler, String ana) {
  final buyukler = [for (final b in birimler) if (_carpanOf(b) > 1 + _yakin) b]
    ..sort((a, b) => _carpanOf(b).compareTo(_carpanOf(a)));
  if (buyukler.isEmpty || m.abs() < _yakin) return '';
  var kalan = m.abs();
  final parca = <String>[];
  for (final b in buyukler) {
    final c = _carpanOf(b);
    final n = (kalan / c + _yakin).floorToDouble();
    if (n > 0) {
      parca.add('${miktar(n)} ${metin(b['birim'])}');
      kalan -= n * c;
    }
  }
  if (parca.isEmpty) return '';
  if (kalan > _yakin) parca.add('${miktar(kalan)} $ana');
  return '${m < 0 ? '-' : ''}${parca.join(' ')}';
}
