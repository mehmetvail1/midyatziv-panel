import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/widgets.dart';
import 'yonlendir.dart';

/// Vadesi geçen alacaklar: en çok geciken cari en üstte.
class VadeEkrani extends StatelessWidget {
  const VadeEkrani({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Vadesi geçen alacaklar')),
      body: VeriYukleyici<Map<String, dynamic>>(
        yukle: () async => await Api.get('/api/vade') as Map<String, dynamic>,
        olustur: (c, v, yenile) {
          final l = (v['kayitlar'] as List? ?? []).cast<Map<String, dynamic>>();
          return RefreshIndicator(
            onRefresh: yenile,
            child: ListView(children: [
              Card(
                margin: const EdgeInsets.all(12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    Expanded(
                      child: Column(children: [
                        Text('Vadesi geçen', style: TextStyle(color: Theme.of(c).hintColor, fontSize: 12)),
                        FittedBox(
                            child: Text(para(v['toplam_gecikmis']),
                                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.red.shade700))),
                      ]),
                    ),
                    Expanded(
                      child: Column(children: [
                        Text('7 gün içinde dolacak', style: TextStyle(color: Theme.of(c).hintColor, fontSize: 12)),
                        FittedBox(
                            child: Text(para(v['toplam_yaklasan']),
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
                      ]),
                    ),
                  ]),
                ),
              ),
              if (l.isEmpty) const BosDurum('Vadesi geçen alacak yok'),
              for (final k in l)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.red.shade50,
                    child: Text('${sayiOf(k['gecikme_gun']).toInt()}',
                        style: TextStyle(color: Colors.red.shade800, fontSize: 13, fontWeight: FontWeight.bold)),
                  ),
                  title: Text(metin(k['ad'])),
                  subtitle: Text('En eski vade ${tarih(k['en_eski_vade'])} • ${sayiOf(k['gecikme_gun']).toInt()} gün geçti'),
                  trailing: Text(para(k['gecikmis']),
                      style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red.shade700)),
                  onTap: () => cariAc(c, (k['ref'] as num).toInt(), metin(k['ad'])),
                ),
              const SizedBox(height: 24),
            ]),
          );
        },
      ),
    );
  }
}
