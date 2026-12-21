import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/widgets.dart';

/// Cari hesap seçtirir. Seçilenin {ref, kod, ad, ...} haritasını döndürür.
Future<Map<String, dynamic>?> cariSec(BuildContext context, {String tur = ''}) {
  return Navigator.push<Map<String, dynamic>>(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (c) => Scaffold(
        appBar: AppBar(title: const Text('Cari hesap seçin')),
        body: AramaliListe(
          ipucu: 'Kod, unvan veya telefon ara',
          yukle: (ara, sayfa) async =>
              await Api.get('/api/cari', {'ara': ara, 'sayfa': '$sayfa', 'tur': tur}) as Map<String, dynamic>,
          satir: (c2, s) => ListTile(
            title: Text(metin(s['ad'])),
            subtitle: Text([metin(s['kod']), metin(s['sehir'])].where((e) => e.isNotEmpty).join('  •  ')),
            trailing: Text(para(sayiOf(s['bakiye']).abs()), style: const TextStyle(fontSize: 12)),
            onTap: () => Navigator.pop(c2, s),
          ),
        ),
      ),
    ),
  );
}

/// Malzeme seçtirir.
Future<Map<String, dynamic>?> stokSec(BuildContext context) {
  return Navigator.push<Map<String, dynamic>>(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (c) => Scaffold(
        appBar: AppBar(title: const Text('Malzeme seçin')),
        body: AramaliListe(
          ipucu: 'Kod, ad veya barkod ara',
          yukle: (ara, sayfa) async =>
              await Api.get('/api/stok', {'ara': ara, 'sayfa': '$sayfa'}) as Map<String, dynamic>,
          satir: (c2, s) => ListTile(
            title: Text(metin(s['ad'])),
            subtitle: Text('${metin(s['kod'])}  •  Stok: ${miktar(s['miktar'])} ${metin(s['birim'])}'),
            trailing: Text(s['satis_fiyati'] == null ? '' : para(s['satis_fiyati'])),
            onTap: () => Navigator.pop(c2, s),
          ),
        ),
      ),
    ),
  );
}

/// Seçim alanı görünümü (dokununca seçici açılır).
class SecimAlani extends StatelessWidget {
  final String etiket;
  final String? deger;
  final IconData ikon;
  final VoidCallback? onTap;
  const SecimAlani({super.key, required this.etiket, this.deger, required this.ikon, this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: etiket,
          border: const OutlineInputBorder(),
          prefixIcon: Icon(ikon),
          suffixIcon: onTap == null ? null : const Icon(Icons.arrow_drop_down),
          enabled: onTap != null,
        ),
        isEmpty: deger == null || deger!.isEmpty,
        child: Text(deger ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

Future<DateTime?> tarihSec(BuildContext context, DateTime ilk) {
  final n = DateTime.now();
  // Eski tarihli bir kaydı düzenlerken seçici hata vermesin diye sınırlar ilk tarihi de kapsar.
  final enEski = DateTime(2000);
  final enYeni = DateTime(n.year + 1, 12, 31);
  return showDatePicker(
    context: context,
    initialDate: ilk.isBefore(enEski) ? enEski : (ilk.isAfter(enYeni) ? enYeni : ilk),
    firstDate: enEski,
    lastDate: enYeni,
  );
}

/// Türkçe sayı çözümleyici: virgül ondalık, nokta binlik ayırıcıdır.
/// "1.250" -> 1250, "1.250,50" -> 1250.5, "12,5" -> 12.5, "12.5" -> 12.5
double? sayiCoz(String s) {
  var t = s.trim().replaceAll(' ', '').replaceAll('₺', '');
  if (t.isEmpty) return null;
  if (t.contains(',')) {
    t = t.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^-?\d{1,3}(\.\d{3})+$').hasMatch(t)) {
    // yalnızca noktalı ve noktadan sonra 3'erli gruplar: binlik ayırıcı
    t = t.replaceAll('.', '');
  }
  return double.tryParse(t);
}

String sayiYaz(dynamic v) {
  final d = sayiOf(v);
  if (d == d.roundToDouble()) return d.toStringAsFixed(0);
  return d.toString().replaceAll('.', ',');
}
