import 'dart:convert';

/// Logo Aktarım programının (LogoAktarim.exe) ürettiği dosyayı okur. Not Defteri'nin eklediği BOM atlanır.
Map<String, dynamic> aktarimDosyasiCoz(List<int> bayt) {
  var icerik = utf8.decode(bayt, allowMalformed: true);
  if (icerik.startsWith('\uFEFF')) icerik = icerik.substring(1);
  final j = jsonDecode(icerik);
  if (j is! Map<String, dynamic> || (j['urunler'] == null && j['cariler'] == null)) {
    throw const FormatException('Bu bir aktarım dosyası değil');
  }
  return j;
}

/// Aktarımı Supabase'in 8 saniyelik sorgu sınırına takılmayacak parçalara böler.
/// İlk parça eski açılış kayıtlarını temizler; stoklar ürünlerden sonra gelir (ürün koduyla eşleşir).
List<Map<String, dynamic>> aktarimParcalari(Map<String, dynamic> v, String tarih,
    {int cariBoy = 250, int urunBoy = 100, int stokBoy = 1000}) {
  final parcalar = <Map<String, dynamic>>[
    {'tarih': tarih, 'temizle': true, 'ambarlar': v['ambarlar'] ?? [], 'kasalar': v['kasalar'] ?? []},
  ];
  void bol(String anahtar, int boy) {
    final l = (v[anahtar] as List?) ?? const [];
    for (var i = 0; i < l.length; i += boy) {
      parcalar.add({'tarih': tarih, 'temizle': false, anahtar: l.sublist(i, i + boy > l.length ? l.length : i + boy)});
    }
  }

  bol('cariler', cariBoy);
  bol('urunler', urunBoy);
  bol('stoklar', stokBoy);
  return parcalar;
}
