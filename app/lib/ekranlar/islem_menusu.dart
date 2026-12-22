import 'package:flutter/material.dart';

import 'cek_ekranlari.dart';
import 'fatura_formu.dart';
import 'kart_formlari.dart';
import 'kasa_formu.dart';

/// "Yeni işlem" alt menüsü. Kayıt yapılırsa true döner.
Future<bool?> yeniIslemMenusu(BuildContext context, {Map<String, dynamic>? cari}) {
  Widget oge(BuildContext c, IconData i, Color r, String ad, Widget Function() ekran) => ListTile(
        leading: CircleAvatar(backgroundColor: r.withValues(alpha: 0.15), child: Icon(i, color: r)),
        title: Text(ad),
        onTap: () async {
          final sonuc = await Navigator.push(c, MaterialPageRoute(builder: (_) => ekran()));
          if (c.mounted) Navigator.pop(c, sonuc != null);
        },
      );
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Yeni işlem', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          oge(c, Icons.point_of_sale, Colors.green, 'Toptan satış faturası', () => FaturaFormu(trcode: 8, cari: cari)),
          oge(c, Icons.storefront, Colors.green, 'Perakende satış faturası', () => FaturaFormu(trcode: 7, cari: cari)),
          oge(c, Icons.local_shipping, Colors.orange, 'Alış (satınalma) faturası', () => FaturaFormu(trcode: 1, cari: cari)),
          oge(c, Icons.undo, Colors.red, 'Satış iade faturası', () => FaturaFormu(trcode: 3, cari: cari)),
          oge(c, Icons.south_west, Colors.teal, 'Tahsilat', () => KasaFormu(tur: 'tahsilat', cari: cari)),
          oge(c, Icons.north_east, Colors.brown, 'Ödeme', () => KasaFormu(tur: 'odeme', cari: cari)),
          oge(c, Icons.call_received, Colors.cyan.shade700, 'Çek girişi (müşteriden)', () => CekFormu(tur: 1, cari: cari)),
          oge(c, Icons.call_made, Colors.deepOrange, 'Kendi çekimizi ver', () => CekFormu(tur: 2, cari: cari)),
          if (cari == null) ...[
            oge(c, Icons.receipt, Colors.blueGrey, 'Masraf / gelir', () => const KasaFormu(tur: 'masraf')),
            oge(c, Icons.add_box, Colors.indigo, 'Yeni ürün', () => const UrunFormu()),
            oge(c, Icons.person_add, Colors.indigo, 'Yeni cari hesap', () => const CariFormu()),
          ],
          const SizedBox(height: 8),
        ]),
      ),
    ),
  );
}
