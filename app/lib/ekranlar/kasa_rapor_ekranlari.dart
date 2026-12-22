import 'dart:math';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/yetki.dart';
import '../core/widgets.dart';
import 'cek_ekranlari.dart';
import 'kart_formlari.dart';
import 'kasa_formu.dart';
import 'yonlendir.dart';

// ------------------------------------------------------------------ KASA --
class KasaListeEkrani extends StatefulWidget {
  const KasaListeEkrani({super.key});
  @override
  State<KasaListeEkrani> createState() => _KasaListeEkraniState();
}

class _KasaListeEkraniState extends State<KasaListeEkrani> {
  int _surum = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kasa'),
        actions: [
          IconButton(
            tooltip: 'Yeni kasa tanımla',
            icon: const Icon(Icons.add_card),
            onPressed: () async {
              if (await yeniKasaEkle(context) != null) setState(() => _surum++);
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final r = await Navigator.push(context, MaterialPageRoute(builder: (_) => const KasaFormu()));
          if (r != null) setState(() => _surum++);
        },
        icon: const Icon(Icons.add),
        label: const Text('Kasa işlemi'),
      ),
      body: VeriYukleyici<Map<String, dynamic>>(
        key: ValueKey(_surum),
        yukle: () async => await Api.get('/api/kasa') as Map<String, dynamic>,
        olustur: (c, r, yenile) {
          final l = (r['kayitlar'] as List).cast<Map<String, dynamic>>();
          final toplam = l.fold<double>(0, (t, k) => t + sayiOf(k['bakiye']));
          return RefreshIndicator(
            onRefresh: yenile,
            child: ListView(children: [
              Card(
                margin: const EdgeInsets.all(12),
                color: Theme.of(c).colorScheme.primaryContainer,
                child: ListTile(
                  leading: const Icon(Icons.account_balance_wallet, size: 36),
                  title: const Text('Toplam kasa mevcudu'),
                  trailing: TutarYazi(toplam, stil: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                ),
              ),
              if (l.isEmpty) const BosDurum('Kasa kartı bulunamadı'),
              for (final k in l)
                ListTile(
                  leading: const Icon(Icons.point_of_sale),
                  title: Text(metin(k['ad'])),
                  subtitle: Text(metin(k['kod'])),
                  trailing: TutarYazi(k['bakiye']),
                  onTap: () async {
                    await Navigator.push(
                        c, MaterialPageRoute(builder: (_) => KasaDetayEkrani(ref: k['ref'] as int, ad: metin(k['ad']))));
                    setState(() => _surum++);
                  },
                ),
            ]),
          );
        },
      ),
    );
  }
}

class KasaDetayEkrani extends StatefulWidget {
  final int ref;
  final String ad;
  const KasaDetayEkrani({super.key, required this.ref, required this.ad});
  @override
  State<KasaDetayEkrani> createState() => _KasaDetayEkraniState();
}

class _KasaDetayEkraniState extends State<KasaDetayEkrani> {
  int _surum = 0;

  Future<void> _sil(Map h) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Kasa işlemi silinsin mi?'),
        content: Text('${metin(h['tur_ad'])}  ${para(sayiOf(h['giris']) + sayiOf(h['cikis']))}\nCari hesaptaki karşılığı da silinir.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.rpc('kasa_islem_sil', {'p_id': h['id']});
      setState(() => _surum++);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Silinemedi: $e')));
    }
  }

  late DateTimeRange _aralik;

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    final bugun = DateTime(n.year, n.month, n.day);
    _aralik = DateTimeRange(start: DateTime(bugun.year, bugun.month, 1), end: bugun);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.ad, overflow: TextOverflow.ellipsis)),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Kasa işlemi',
        onPressed: () async {
          final r = await Navigator.push(context, MaterialPageRoute(builder: (_) => KasaFormu(kasaId: widget.ref)));
          if (r != null) setState(() => _surum++);
        },
        child: const Icon(Icons.add),
      ),
      body: Column(children: [
        TarihAraligi(aralik: _aralik, degisti: (r) => setState(() => _aralik = r)),
        Expanded(
          child: VeriYukleyici<Map<String, dynamic>>(
            key: ValueKey('$_aralik$_surum'),
            yukle: () async => await Api.get('/api/kasa/${widget.ref}', {
              'bas': isoTarih(_aralik.start),
              'bit': isoTarih(_aralik.end),
            }) as Map<String, dynamic>,
            olustur: (c, k, yenile) {
              final satirlar = (k['satirlar'] as List? ?? []).cast<Map<String, dynamic>>();
              return RefreshIndicator(
                onRefresh: yenile,
                child: ListView(children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(children: [
                      _kutu(c, 'Devir', k['devir'], null),
                      _kutu(c, 'Giriş', k['giris'], Colors.green.shade700),
                      _kutu(c, 'Çıkış', k['cikis'], Colors.red.shade700),
                      _kutu(c, 'Bakiye', k['bakiye'], null),
                    ]),
                  ),
                  const Divider(height: 1),
                  if (satirlar.isEmpty) const BosDurum('Bu tarih aralığında hareket yok'),
                  for (final h in satirlar.reversed)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        sayiOf(h['giris']) > 0 ? Icons.south_west : Icons.north_east,
                        color: sayiOf(h['giris']) > 0 ? Colors.green : Colors.red,
                      ),
                      title: Text([metin(h['tur_ad']), metin(h['unvan'])].where((e) => e.isNotEmpty).join(' - ')),
                      subtitle: Text([tarih(h['tarih']), metin(h['fisno']), metin(h['aciklama'])]
                          .where((e) => e.isNotEmpty)
                          .join('  •  ')),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            sayiOf(h['giris']) > 0 ? '+${para(h['giris'])}' : '-${para(h['cikis'])}',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: sayiOf(h['giris']) > 0 ? Colors.green.shade700 : Colors.red.shade700),
                          ),
                          Text(para(h['bakiye']), style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                      onTap: () async {
                        if (h['fatura_ref'] != null) {
                          faturaAc(c, (h['fatura_ref'] as num).toInt());
                          return;
                        }
                        if (h['cek_ref'] != null) {
                          await Navigator.push(c,
                              MaterialPageRoute(builder: (_) => CekDetayEkrani(ref: (h['cek_ref'] as num).toInt())));
                          if (mounted) setState(() => _surum++);
                          return;
                        }
                        if (h['tur'] == 'acilis' || h['id'] == null) return;
                        final r = await Navigator.push(
                            c, MaterialPageRoute(builder: (_) => KasaFormu(islem: h, kasaId: widget.ref)));
                        if (r != null) setState(() => _surum++);
                      },
                      onLongPress: h['fatura_ref'] != null || h['cek_ref'] != null || h['id'] == null || !Yetki.izin('kasa_sil') ? null : () => _sil(h),
                    ),
                  const SizedBox(height: 24),
                ]),
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _kutu(BuildContext c, String ad, dynamic v, Color? renk) => Expanded(
        child: Column(children: [
          Text(ad, style: TextStyle(fontSize: 12, color: Theme.of(c).hintColor)),
          FittedBox(child: Text(para(v), style: TextStyle(fontWeight: FontWeight.bold, color: renk))),
        ]),
      );
}

// ---------------------------------------------------------------- RAPOR --
class RaporEkrani extends StatefulWidget {
  const RaporEkrani({super.key});
  @override
  State<RaporEkrani> createState() => _RaporEkraniState();
}

class _RaporEkraniState extends State<RaporEkrani> {
  late DateTimeRange _aralik;

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    final bugun = DateTime(n.year, n.month, n.day);
    _aralik = DateTimeRange(start: DateTime(bugun.year, bugun.month, 1), end: bugun);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Raporlar')),
      body: Column(children: [
        TarihAraligi(aralik: _aralik, degisti: (r) => setState(() => _aralik = r)),
        Expanded(
          child: VeriYukleyici<Map<String, dynamic>>(
            key: ValueKey(_aralik),
            yukle: () async => await Api.get('/api/rapor/ozet', {
              'bas': isoTarih(_aralik.start),
              'bit': isoTarih(_aralik.end),
            }) as Map<String, dynamic>,
            olustur: (c, r, yenile) => RefreshIndicator(onRefresh: yenile, child: _govde(c, r)),
          ),
        ),
      ]),
    );
  }

  Map<String, dynamic> _m(dynamic v) => (v as Map?)?.cast<String, dynamic>() ?? {};

  Widget _govde(BuildContext c, Map<String, dynamic> r) {
    final per = _m(r['perakende_satis']), top = _m(r['toptan_satis']), hiz = _m(r['hizmet_satis']);
    final siade = _m(r['satis_iade']), alis = _m(r['alis']), aiade = _m(r['alis_iade']);
    final kasa = _m(r['kasa']), cari = _m(r['cari_toplam']);
    final gunluk = (r['gunluk'] as List? ?? []).cast<Map<String, dynamic>>();
    final urunler = (r['en_cok_satan'] as List? ?? []).cast<Map<String, dynamic>>();
    final musteriler = (r['en_iyi_musteri'] as List? ?? []).cast<Map<String, dynamic>>();
    final kritik = (r['kritik_stok'] as List? ?? []).cast<Map<String, dynamic>>();
    final brutKar = sayiOf(r['net_satis']) - sayiOf(r['net_alis']);

    return ListView(padding: const EdgeInsets.all(12), children: [
      Row(children: [
        _buyukKart(c, 'Net satış', r['net_satis'], Colors.green, Icons.trending_up),
        _buyukKart(c, 'Net alış', r['net_alis'], Colors.orange, Icons.shopping_cart),
      ]),
      Row(children: [
        _buyukKart(c, 'Kasa giriş', kasa['giris'], Colors.teal, Icons.south_west),
        _buyukKart(c, 'Kasa çıkış', kasa['cikis'], Colors.red, Icons.north_east),
      ]),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            _satir('Perakende satış', per),
            _satir('Toptan satış', top),
            _satir('Hizmet satışı', hiz),
            _satir('Satış iadeleri', siade, eksi: true),
            const Divider(),
            _satir('Satınalma', alis),
            _satir('Satınalma iadeleri', aiade, eksi: true),
            const Divider(),
            Row(children: [
              const Text('Satış − alış farkı', style: TextStyle(fontWeight: FontWeight.bold)),
              const Spacer(),
              TutarYazi(brutKar),
            ]),
          ]),
        ),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Cari hesap durumu (tüm dönem)', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Row(children: [
              const Expanded(child: Text('Müşterilerden alacak')),
              Text(para(cari['alacak']), style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red.shade700)),
            ]),
            Row(children: [
              const Expanded(child: Text('Tedarikçilere borç')),
              Text(para(cari['borc']), style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green.shade700)),
            ]),
          ]),
        ),
      ),
      if (gunluk.isNotEmpty) ...[
        const Baslik('Günlük net satış'),
        Card(child: Padding(padding: const EdgeInsets.all(12), child: _GunlukGrafik(gunluk))),
      ],
      if (urunler.isNotEmpty) ...[
        const Baslik('En çok satan ürünler'),
        Card(
          child: Column(children: [
            for (var i = 0; i < urunler.length; i++)
              ListTile(
                dense: true,
                leading: CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
                title: Text(metin(urunler[i]['ad']), maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${metin(urunler[i]['kod'])}  •  ${miktar(urunler[i]['miktar'])} adet/birim'),
                trailing: Text(para(urunler[i]['tutar']), style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () => stokAc(c, (urunler[i]['ref'] as num).toInt(), metin(urunler[i]['ad'])),
              ),
          ]),
        ),
      ],
      if (musteriler.isNotEmpty) ...[
        const Baslik('En çok satış yapılan cariler'),
        Card(
          child: Column(children: [
            for (var i = 0; i < musteriler.length; i++)
              ListTile(
                dense: true,
                leading: CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
                title: Text(metin(musteriler[i]['ad']), maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${metin(musteriler[i]['kod'])}  •  ${musteriler[i]['adet']} fatura'),
                trailing: Text(para(musteriler[i]['tutar']), style: const TextStyle(fontWeight: FontWeight.bold)),
                onTap: () => cariAc(c, (musteriler[i]['ref'] as num).toInt(), metin(musteriler[i]['ad'])),
              ),
          ]),
        ),
      ],
      if (kritik.isNotEmpty) ...[
        const Baslik('Asgari stok altındaki ürünler'),
        Card(
          child: Column(children: [
            for (final u in kritik)
              ListTile(
                dense: true,
                leading: Icon(Icons.warning_amber, color: Colors.orange.shade800),
                title: Text(metin(u['ad'])),
                subtitle: Text('${metin(u['kod'])}  •  asgari ${miktar(u['min_stok'])} ${metin(u['birim'])}'),
                trailing: Text('${miktar(u['miktar'])} ${metin(u['birim'])}',
                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red.shade700)),
                onTap: () => stokAc(c, (u['ref'] as num).toInt(), metin(u['ad'])),
              ),
          ]),
        ),
      ],
      const SizedBox(height: 24),
    ]);
  }

  Widget _buyukKart(BuildContext c, String ad, dynamic v, Color renk, IconData ikon) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(ikon, color: renk, size: 18),
                const SizedBox(width: 6),
                Text(ad, style: TextStyle(color: Theme.of(c).hintColor)),
              ]),
              const SizedBox(height: 6),
              FittedBox(
                child: Text(para(v), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ),
            ]),
          ),
        ),
      );

  Widget _satir(String ad, Map<String, dynamic> t, {bool eksi = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(ad)),
          Text('${t['adet'] ?? 0} adet   ', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          Text((eksi && sayiOf(t['net']) > 0 ? '-' : '') + para(t['net']),
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );
}

/// Paket kullanmadan basit çubuk grafik.
class _GunlukGrafik extends StatelessWidget {
  final List<Map<String, dynamic>> veri;
  const _GunlukGrafik(this.veri);

  @override
  Widget build(BuildContext context) {
    final enCok = veri.fold<double>(0, (m, g) => max(m, sayiOf(g['satis']).abs()));
    final renk = Theme.of(context).colorScheme.primary;
    return SizedBox(
      height: 170,
      child: LayoutBuilder(builder: (c, k) {
        final genislik = max(6.0, min(28.0, k.maxWidth / veri.length - 2));
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final g in veri)
                Tooltip(
                  message: '${tarih(g['gun'])}\n${para(g['satis'])}',
                  triggerMode: TooltipTriggerMode.tap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Container(
                        width: genislik,
                        height: enCok == 0 ? 0 : 140 * (sayiOf(g['satis']).abs() / enCok),
                        decoration: BoxDecoration(
                          color: sayiOf(g['satis']) < 0 ? Colors.red : renk,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        width: genislik,
                        child: Text(
                          (tarihOf(g['gun'])?.day ?? '').toString(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 9),
                        ),
                      ),
                    ]),
                  ),
                ),
            ],
          ),
        );
      }),
    );
  }
}
