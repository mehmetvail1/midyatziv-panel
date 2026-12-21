import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/birim.dart';
import '../core/widgets.dart';
import 'kart_formlari.dart';
import 'yonlendir.dart';

class StokListeEkrani extends StatefulWidget {
  const StokListeEkrani({super.key});
  @override
  State<StokListeEkrani> createState() => _StokListeEkraniState();
}

class _StokListeEkraniState extends State<StokListeEkrani> {
  String _sirala = 'kod';
  int _surum = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Stok / Malzeme'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort),
            tooltip: 'Sırala',
            initialValue: _sirala,
            onSelected: (v) => setState(() => _sirala = v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'kod', child: Text('Koda göre')),
              PopupMenuItem(value: 'ad', child: Text('Ada göre')),
              PopupMenuItem(value: 'miktar', child: Text('Miktara göre (çoktan aza)')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Yeni ürün',
        onPressed: () async {
          final r = await Navigator.push(context, MaterialPageRoute(builder: (_) => const UrunFormu()));
          if (r != null) setState(() => _surum++);
        },
        child: const Icon(Icons.add),
      ),
      body: AramaliListe(
        key: ValueKey('$_sirala$_surum'),
        ipucu: 'Kod, ad veya barkod ara',
        yukle: (ara, sayfa) async => await Api.get('/api/stok', {
          'ara': ara,
          'sayfa': '$sayfa',
          'sirala': _sirala,
        }) as Map<String, dynamic>,
        satir: (c, s) {
          final m = sayiOf(s['miktar']);
          return ListTile(
            title: Text(metin(s['ad']), maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text([metin(s['kod']), metin(s['grup'])].where((e) => e.isNotEmpty).join('  •  ')),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('${miktar(m)} ${metin(s['birim'])}',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: m <= 0 ? Colors.red.shade700 : null)),
                if (s['satis_fiyati'] != null) Text(para(s['satis_fiyati']), style: const TextStyle(fontSize: 12)),
              ],
            ),
            onTap: () => Navigator.push(
                c, MaterialPageRoute(builder: (_) => StokDetayEkrani(ref: s['ref'] as int, ad: metin(s['ad'])))),
          );
        },
      ),
    );
  }
}

class StokDetayEkrani extends StatefulWidget {
  final int ref;
  final String ad;
  const StokDetayEkrani({super.key, required this.ref, required this.ad});
  @override
  State<StokDetayEkrani> createState() => _StokDetayEkraniState();
}

class _StokDetayEkraniState extends State<StokDetayEkrani> {
  int _surum = 0;
  int get ref => widget.ref;

  Future<void> _duzenle() async {
    final r = await Navigator.push(context, MaterialPageRoute(builder: (_) => UrunFormu(urunId: ref)));
    if (r != null) setState(() => _surum++);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.ad, overflow: TextOverflow.ellipsis),
        actions: [IconButton(onPressed: _duzenle, icon: const Icon(Icons.edit), tooltip: 'Ürün kartını düzenle')],
      ),
      body: VeriYukleyici<Map<String, dynamic>>(
        key: ValueKey(_surum),
        yukle: () async => await Api.get('/api/stok/$ref') as Map<String, dynamic>,
        olustur: (c, s, yenile) {
          final depolar = (s['depolar'] as List? ?? []).cast<Map<String, dynamic>>();
          final fiyatlar = (s['fiyatlar'] as List? ?? []).cast<Map<String, dynamic>>();
          final har = (s['hareketler'] as List? ?? []).cast<Map<String, dynamic>>();
          final birimler = (s['birimler'] as List? ?? []).cast<Map<String, dynamic>>();
          final barkodlar = (s['barkodlar'] as List? ?? []).join(', ');
          final m = sayiOf(s['miktar']);
          return RefreshIndicator(
            onRefresh: yenile,
            child: ListView(children: [
              Card(
                margin: const EdgeInsets.all(12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(metin(s['ad']), style: Theme.of(c).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Row(children: [
                      Text('Eldeki miktar: ', style: TextStyle(color: Theme.of(c).hintColor)),
                      Text('${miktar(m)} ${metin(s['birim'])}',
                          style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: m <= 0 ? Colors.red.shade700 : Colors.green.shade800)),
                    ]),
                    if (miktarDokumu(m, birimler, metin(s['ana_birim'] ?? s['birim'])).isNotEmpty)
                      Text(miktarDokumu(m, birimler, metin(s['ana_birim'] ?? s['birim'])),
                          style: TextStyle(color: Theme.of(c).hintColor)),
                    const Divider(),
                    BilgiSatiri('Kod', metin(s['kod'])),
                    BilgiSatiri('Grup kodu', metin(s['grup'])),
                    BilgiSatiri('Özel kod', metin(s['ozel_kod'])),
                    BilgiSatiri('Üretici kodu', metin(s['uretici_kodu'])),
                    BilgiSatiri('KDV oranı', s['kdv_orani'] == null ? '' : '%${miktar(s['kdv_orani'])}'),
                    BilgiSatiri('Barkod', barkodlar),
                  ]),
                ),
              ),
              if (birimler.length > 1) ...[
                const Baslik('Birimler'),
                for (final b in birimler)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.inventory_outlined),
                    title: Text(sayiOf(b['carpan']) == 1
                        ? '${b['birim']} (ana birim)'
                        : birimZinciri(metin(b['birim']), birimler, metin(s['ana_birim'] ?? s['birim']))),
                    subtitle: metin(b['barkod']).isEmpty ? null : Text('Barkod: ${b['barkod']}'),
                    trailing: Text(sayiOf(b['carpan']) > 1
                        ? '${miktar(m / sayiOf(b['carpan']))} ${b['birim']}'
                        : ''),
                  ),
              ],
              if (fiyatlar.isNotEmpty) ...[
                const Baslik('Fiyatlar'),
                for (final f in fiyatlar)
                  ListTile(
                    dense: true,
                    leading: Icon(f['tip'] == 1 ? Icons.call_received : Icons.call_made,
                        color: f['tip'] == 1 ? Colors.orange : Colors.green),
                    title: Text('${f['tip'] == 1 ? 'Alış' : 'Satış'}  ${metin(f['kod'])}'),
                    subtitle: f['kdv_dahil'] == 1 ? const Text('KDV dahil') : null,
                    trailing: Text(para(f['fiyat']), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
              ],
              if (depolar.isNotEmpty) ...[
                const Baslik('Ambar durumu'),
                for (final d in depolar)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.warehouse_outlined),
                    title: Text(metin(d['ad']).isEmpty ? 'Ambar ${d['no']}' : '${d['no']} - ${d['ad']}'),
                    trailing: Text(miktar(d['miktar']), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
              ],
              const Baslik('Son hareketler'),
              if (har.isEmpty) const BosDurum('Bu dönemde hareket yok'),
              for (final h in har)
                ListTile(
                  dense: true,
                  leading: Icon(
                    (h['io'] as num? ?? 0) <= 2 ? Icons.add_circle_outline : Icons.remove_circle_outline,
                    color: (h['io'] as num? ?? 0) <= 2 ? Colors.green : Colors.red,
                  ),
                  title: Text('${metin(h['tur_ad'])}  ${metin(h['fisno'])}'),
                  subtitle: Text('${tarih(h['tarih'])}  ${metin(h['cari'])}'),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(miktar(h['miktar']), style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(para(h['tutar']), style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                  onTap: sayiOf(h['fatura_ref']) > 0 ? () => faturaAc(c, (h['fatura_ref'] as num).toInt()) : null,
                ),
              const SizedBox(height: 24),
            ]),
          );
        },
      ),
    );
  }
}
