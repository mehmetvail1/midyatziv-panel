import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/yetki.dart';
import '../core/widgets.dart';
import '../core/belge_pdf.dart';
import 'belge_paylas.dart';
import 'fatura_formu.dart';
import 'firma_ekrani.dart';
import 'yonlendir.dart';

/// [tur]: 'satis', 'alis' veya '' (tümü). [cariRef] verilirse o carinin faturaları.
class FaturaListeEkrani extends StatefulWidget {
  final String tur;
  final int? cariRef;
  final String? baslik;
  const FaturaListeEkrani({super.key, this.tur = '', this.cariRef, this.baslik});
  @override
  State<FaturaListeEkrani> createState() => _FaturaListeEkraniState();
}

class _FaturaListeEkraniState extends State<FaturaListeEkrani> {
  late DateTimeRange _aralik;
  int _surum = 0;

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    final bugun = DateTime(n.year, n.month, n.day);
    _aralik = widget.cariRef != null
        ? DateTimeRange(start: DateTime(bugun.year - 1, bugun.month, bugun.day), end: bugun)
        : DateTimeRange(start: DateTime(bugun.year, bugun.month, 1), end: bugun);
  }

  String get _baslik =>
      widget.baslik ??
      switch (widget.tur) {
        'satis' => 'Satış Faturaları',
        'alis' => 'Alış Faturaları',
        _ => 'Faturalar',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_baslik, overflow: TextOverflow.ellipsis)),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Yeni fatura',
        onPressed: () async {
          final r = await Navigator.push(context,
              MaterialPageRoute(builder: (_) => FaturaFormu(trcode: widget.tur == 'alis' ? 1 : 8)));
          if (r != null) setState(() => _surum++);
        },
        child: const Icon(Icons.add),
      ),
      body: AramaliListe(
        key: ValueKey('$_aralik$_surum'),
        ipucu: 'Fiş no, belge no veya cari ara',
        ustBilgi: TarihAraligi(aralik: _aralik, degisti: (r) => setState(() => _aralik = r)),
        ozet: (ilk) {
          final t = (ilk['toplam'] as Map?) ?? {};
          return Container(
            width: double.infinity,
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: [
              Text('${t['adet'] ?? 0} fatura'),
              const Spacer(),
              const Text('Net toplam: '),
              Text(para(t['net']), style: const TextStyle(fontWeight: FontWeight.bold)),
            ]),
          );
        },
        yukle: (ara, sayfa) async => await Api.get('/api/fatura', {
          'ara': ara,
          'sayfa': '$sayfa',
          'tur': widget.tur,
          'cari': widget.cariRef?.toString(),
          'bas': isoTarih(_aralik.start),
          'bit': isoTarih(_aralik.end),
        }) as Map<String, dynamic>,
        satir: (c, f) {
          final iade = f['iade'] == true;
          final satis = f['yon'] == 'satis';
          final iptal = f['iptal'] == true;
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: (iade ? Colors.red : (satis ? Colors.green : Colors.orange)).withValues(alpha: 0.15),
              child: Icon(
                iade ? Icons.undo : (satis ? Icons.call_made : Icons.call_received),
                color: iade ? Colors.red : (satis ? Colors.green : Colors.orange),
              ),
            ),
            title: Text(metin(f['cari']).isEmpty ? '(Carisiz)' : metin(f['cari']),
                maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${tarih(f['tarih'])}  •  ${metin(f['fisno'])}\n${metin(f['tur_ad'])}'
                '${iptal ? '  •  İPTAL' : ''}'),
            isThreeLine: true,
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(
                (iade ? '-' : '') + para(f['net']),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: iptal ? Colors.grey : (iade ? Colors.red.shade700 : null),
                  decoration: iptal ? TextDecoration.lineThrough : null,
                ),
              ),
              IconButton(
                tooltip: 'İndir / paylaş',
                icon: const Icon(Icons.more_vert),
                onPressed: () => faturaBelgesi(c, f['ref'] as int),
              ),
            ]),
            onTap: () async {
              await Navigator.push(c, MaterialPageRoute(builder: (_) => FaturaDetayEkrani(ref: f['ref'] as int)));
              setState(() => _surum++);
            },
          );
        },
      ),
    );
  }
}

/// Fatura için yazdır / PDF indir / PDF paylaş / WhatsApp seçenekleri. [fatura] verilmezse okunur.
Future<void> faturaBelgesi(BuildContext context, int ref, {Map<String, dynamic>? fatura}) async {
  Map<String, dynamic> f;
  try {
    f = fatura ?? await Api.get('/api/fatura/$ref') as Map<String, dynamic>;
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Fatura okunamadı: $e')));
    return;
  }
  final firma = await firmaOku();
  if (!context.mounted) return;
  final unvan = metin(firma['unvan']);
  await belgeSecenekleri(
    context,
    baslik: '${metin(f['tur_ad'])} ${metin(f['fisno'])}',
    dosyaAdi: 'fatura-${metin(f['fisno']).replaceAll(RegExp(r'[^A-Za-z0-9-]'), '')}.pdf',
    olustur: () => faturaPdf(f, firma),
    telefon: metin(f['cari_tel']),
    whatsappMesaj: [
      'Sayın ${metin(f['cari'])},',
      '${tarih(f['tarih'])} tarihli ${metin(f['fisno'])} numaralı ${metin(f['tur_ad']).toLowerCase()} tutarı ${para(f['net'])}.',
      if (unvan.isNotEmpty) unvan,
    ].join('\n'),
  );
}

class FaturaDetayEkrani extends StatefulWidget {
  final int ref;
  const FaturaDetayEkrani({super.key, required this.ref});
  @override
  State<FaturaDetayEkrani> createState() => _FaturaDetayEkraniState();
}

class _FaturaDetayEkraniState extends State<FaturaDetayEkrani> {
  int _surum = 0;
  int get ref => widget.ref;
  Map<String, dynamic>? _f; // son yüklenen fatura (yazdırma / paylaşma için)

  Future<void> _belge() async {
    if (_f != null) await faturaBelgesi(context, ref, fatura: _f);
  }

  Future<void> _islem(String secim) async {
    if (secim == 'duzenle') {
      final r = await Navigator.push(context, MaterialPageRoute(builder: (_) => FaturaFormu(faturaId: ref)));
      if (r != null) setState(() => _surum++);
      return;
    }
    final sil = secim == 'sil';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(sil ? 'Fatura silinsin mi?' : 'Fatura iptal edilsin mi?'),
        content: Text(sil
            ? 'Fatura ve stok/cari/kasa hareketleri tamamen silinir. Bu işlem geri alınamaz.'
            : 'Fatura belgesi kalır ama stok, cari ve kasa etkisi kaldırılır.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(c, true),
            child: Text(sil ? 'Sil' : 'İptal et'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.rpc(sil ? 'fatura_sil' : 'fatura_iptal', {'p_id': ref});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(sil ? 'Fatura silindi' : 'Fatura iptal edildi')));
      if (sil) {
        Navigator.pop(context, true);
      } else {
        setState(() => _surum++);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('İşlem yapılamadı: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fatura'),
        actions: [
          IconButton(tooltip: 'Yazdır / paylaş', icon: const Icon(Icons.print), onPressed: _belge),
          PopupMenuButton<String>(
            onSelected: _islem,
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'duzenle', child: ListTile(leading: Icon(Icons.edit), title: Text('Düzenle'))),
              if (Yetki.izin('fatura_iptal'))
                const PopupMenuItem(value: 'iptal', child: ListTile(leading: Icon(Icons.block), title: Text('İptal et'))),
              if (Yetki.izin('fatura_sil'))
                const PopupMenuItem(
                    value: 'sil', child: ListTile(leading: Icon(Icons.delete, color: Colors.red), title: Text('Sil'))),
            ],
          ),
        ],
      ),
      body: VeriYukleyici<Map<String, dynamic>>(
        key: ValueKey(_surum),
        yukle: () async => await Api.get('/api/fatura/$ref') as Map<String, dynamic>,
        olustur: (c, f, yenile) {
          _f = f;
          final satirlar = (f['satirlar'] as List? ?? []).cast<Map<String, dynamic>>();
          return RefreshIndicator(
            onRefresh: yenile,
            child: ListView(children: [
              Card(
                margin: const EdgeInsets.all(12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(metin(f['tur_ad']), style: Theme.of(c).textTheme.titleLarge),
                    if (f['iptal'] == true)
                      Text('İPTAL EDİLDİ', style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.bold)),
                    if (f['nakit_kasa_id'] != null)
                      Text('Peşin (kasa)', style: TextStyle(color: Colors.teal.shade700)),
                    const SizedBox(height: 4),
                    Text('${metin(f['fisno'])}  •  ${tarih(f['tarih'])}'),
                    const Divider(),
                    InkWell(
                      onTap: sayiOf(f['cari_ref']) > 0
                          ? () => cariAc(c, (f['cari_ref'] as num).toInt(), metin(f['cari']))
                          : null,
                      child: BilgiSatiri('Cari', '${metin(f['cari_kod'])}  ${metin(f['cari'])}'.trim()),
                    ),
                    BilgiSatiri('Belge no', metin(f['belgeno'])),
                    BilgiSatiri('Vergi d. / no', [metin(f['vergi_dairesi']), metin(f['vergi_no'])]
                        .where((e) => e.isNotEmpty)
                        .join(' / ')),
                    BilgiSatiri('Açıklama', [metin(f['aciklama1']), metin(f['aciklama2'])]
                        .where((e) => e.isNotEmpty)
                        .join(' ')),
                  ]),
                ),
              ),
              const Baslik('Satırlar'),
              if (satirlar.isEmpty) const BosDurum('Satır yok'),
              for (final s in satirlar) _satir(c, s),
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(children: [
                  _toplam('Brüt toplam', f['brut']),
                  _toplam('İndirimler', f['indirim']),
                  _toplam('KDV', f['kdv']),
                  const Divider(),
                  _toplam('Genel toplam', f['net'], kalin: true),
                ]),
              ),
              const SizedBox(height: 24),
            ]),
          );
        },
      ),
    );
  }

  Widget _satir(BuildContext c, Map<String, dynamic> s) {
    final tip = (s['tip'] as num?)?.toInt() ?? 0;
    if (tip == 2) {
      return ListTile(
        dense: true,
        leading: const Icon(Icons.discount_outlined, color: Colors.red),
        title: Text(metin(s['aciklama']).isEmpty ? 'İndirim' : metin(s['aciklama'])),
        trailing: Text('-${para(s['tutar'])}', style: TextStyle(color: Colors.red.shade700)),
      );
    }
    final ad = metin(s['ad']).isEmpty ? metin(s['aciklama']) : metin(s['ad']);
    return ListTile(
      dense: true,
      title: Text(ad.isEmpty ? '(Satır)' : ad, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
          '${metin(s['kod'])}   ${miktar(s['miktar'])} ${metin(s['birim'])} x ${para(s['fiyat'])}'
          '${sayiOf(s['kdv_orani']) > 0 ? '   KDV %${miktar(s['kdv_orani'])}' : ''}'),
      trailing: Text(para(s['tutar']), style: const TextStyle(fontWeight: FontWeight.w600)),
      onTap: tip == 0 && sayiOf(s['stok_ref']) > 0 ? () => stokAc(c, (s['stok_ref'] as num).toInt(), ad) : null,
    );
  }

  Widget _toplam(String ad, dynamic v, {bool kalin = false}) {
    final stil = TextStyle(fontWeight: kalin ? FontWeight.bold : FontWeight.normal, fontSize: kalin ? 18 : 14);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [Text(ad, style: stil), const Spacer(), Text(para(v), style: stil)]),
    );
  }
}
