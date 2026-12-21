import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/widgets.dart';
import 'kart_formlari.dart' show CariFormu, UrunFormu;

/// Cari hesap seçtirir. Seçilenin {ref, kod, ad, ...} haritasını döndürür.
/// Listede yoksa "Yeni cari" ile aranan unvanla yeni kart açılır ve kaydedilen kart seçilmiş olur
/// (yeniTur: 1 müşteri, 2 tedarikçi, 3 ikisi de).
Future<Map<String, dynamic>?> cariSec(BuildContext context, {String tur = '', int yeniTur = 3}) {
  var aranan = '';
  return Navigator.push<Map<String, dynamic>>(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (c) {
        Future<void> yeni(BuildContext c2) async {
          final id = await Navigator.push<dynamic>(
              c2, MaterialPageRoute(builder: (_) => CariFormu(ilkAd: aranan, ilkTur: yeniTur)));
          if (id == null || !c2.mounted) return;
          try {
            final k = await Api.get('/api/cari/$id', {'bas': isoTarih(DateTime.now()), 'bit': isoTarih(DateTime.now())})
                as Map<String, dynamic>;
            if (c2.mounted) Navigator.pop(c2, {...k, 'ref': id});
          } catch (e) {
            if (c2.mounted) ScaffoldMessenger.of(c2).showSnackBar(SnackBar(content: Text('$e')));
          }
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Cari hesap seçin')),
          floatingActionButton: Builder(
            builder: (c2) => FloatingActionButton.extended(
              heroTag: 'yeni_cari',
              onPressed: () => yeni(c2),
              icon: const Icon(Icons.person_add),
              label: const Text('Yeni cari'),
            ),
          ),
          body: AramaliListe(
            ipucu: 'Kod, unvan veya telefon ara',
            araDegisti: (s) => aranan = s,
            yukle: (ara, sayfa) async =>
                await Api.get('/api/cari', {'ara': ara, 'sayfa': '$sayfa', 'tur': tur}) as Map<String, dynamic>,
            satir: (c2, s) => ListTile(
              title: Text(metin(s['ad'])),
              subtitle: Text([metin(s['kod']), metin(s['sehir'])].where((e) => e.isNotEmpty).join('  •  ')),
              trailing: Text(para(sayiOf(s['bakiye']).abs()), style: const TextStyle(fontSize: 12)),
              onTap: () => Navigator.pop(c2, s),
            ),
          ),
        );
      },
    ),
  );
}

/// Malzeme seçtirir. Listede yoksa "Yeni ürün" ile aranan adla yeni kart açılır (koli / paket / adet
/// orada tanımlanır); kaydedilen ürün {ref, yeni: true} olarak döner.
Future<Map<String, dynamic>?> stokSec(BuildContext context) {
  var aranan = '';
  return Navigator.push<Map<String, dynamic>>(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (c) => Scaffold(
        appBar: AppBar(title: const Text('Malzeme seçin')),
        floatingActionButton: Builder(
          builder: (c2) => FloatingActionButton.extended(
            heroTag: 'yeni_urun',
            onPressed: () async {
              final id = await Navigator.push<dynamic>(
                  c2, MaterialPageRoute(builder: (_) => UrunFormu(ilkAd: aranan)));
              if (id != null && c2.mounted) Navigator.pop(c2, {'ref': id, 'yeni': true});
            },
            icon: const Icon(Icons.add_box_outlined),
            label: const Text('Yeni ürün'),
          ),
        ),
        body: AramaliListe(
          ipucu: 'Kod, ad veya barkod ara',
          araDegisti: (s) => aranan = s,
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
