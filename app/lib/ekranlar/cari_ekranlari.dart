import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/belge_pdf.dart';
import '../core/widgets.dart';
import 'belge_paylas.dart';
import 'firma_ekrani.dart';
import 'kart_formlari.dart';
import 'islem_menusu.dart';
import 'yonlendir.dart';

String bakiyeEtiket(dynamic b) {
  final v = sayiOf(b);
  if (v > 0.004) return 'Borçlu';
  if (v < -0.004) return 'Alacaklı';
  return '';
}

class BakiyeYazi extends StatelessWidget {
  final dynamic bakiye;
  final double boyut;
  const BakiyeYazi(this.bakiye, {super.key, this.boyut = 14});
  @override
  Widget build(BuildContext context) {
    final v = sayiOf(bakiye);
    final renk = v > 0.004 ? Colors.red.shade700 : (v < -0.004 ? Colors.green.shade700 : null);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(para(v.abs()), style: TextStyle(fontWeight: FontWeight.bold, color: renk, fontSize: boyut)),
        if (bakiyeEtiket(v).isNotEmpty)
          Text(bakiyeEtiket(v), style: TextStyle(fontSize: boyut * 0.8, color: renk)),
      ],
    );
  }
}

class CariListeEkrani extends StatefulWidget {
  const CariListeEkrani({super.key});
  @override
  State<CariListeEkrani> createState() => _CariListeEkraniState();
}

class _CariListeEkraniState extends State<CariListeEkrani> {
  String _tur = '';
  String _sirala = 'kod';
  int _surum = 0;

  @override
  Widget build(BuildContext context) {
    Widget cip(String ad, String deger) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ChoiceChip(
            label: Text(ad),
            selected: _tur == deger,
            onSelected: (_) => setState(() => _tur = deger),
          ),
        );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cari Hesaplar'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort),
            tooltip: 'Sırala',
            initialValue: _sirala,
            onSelected: (v) => setState(() => _sirala = v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'kod', child: Text('Koda göre')),
              PopupMenuItem(value: 'ad', child: Text('Unvana göre')),
              PopupMenuItem(value: 'bakiye', child: Text('En çok borçlu önce')),
              PopupMenuItem(value: 'bakiye_az', child: Text('En çok alacaklı önce')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Yeni cari hesap',
        onPressed: () async {
          final r = await Navigator.push(context, MaterialPageRoute(builder: (_) => const CariFormu()));
          if (r != null) setState(() => _surum++);
        },
        child: const Icon(Icons.person_add),
      ),
      body: AramaliListe(
        key: ValueKey('$_tur|$_sirala|$_surum'),
        ipucu: 'Kod, unvan veya telefon ara',
        ustBilgi: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            cip('Tümü', ''),
            cip('Müşteriler', 'alici'),
            cip('Tedarikçiler', 'satici'),
          ]),
        ),
        yukle: (ara, sayfa) async => await Api.get('/api/cari', {
          'ara': ara,
          'sayfa': '$sayfa',
          'tur': _tur,
          'sirala': _sirala,
        }) as Map<String, dynamic>,
        satir: (c, s) => ListTile(
          title: Text(metin(s['ad']), maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text([metin(s['kod']), metin(s['sehir']), metin(s['tel'])]
              .where((e) => e.isNotEmpty)
              .join('  •  ')),
          trailing: BakiyeYazi(s['bakiye']),
          onTap: () => cariAc(c, s['ref'] as int, metin(s['ad'])),
        ),
      ),
    );
  }
}

class CariDetayEkrani extends StatefulWidget {
  final int ref;
  final String ad;
  const CariDetayEkrani({super.key, required this.ref, required this.ad});
  @override
  State<CariDetayEkrani> createState() => _CariDetayEkraniState();
}

class _CariDetayEkraniState extends State<CariDetayEkrani> {
  late DateTimeRange _aralik;
  int _surum = 0;
  Map<String, dynamic>? _son; // son yüklenen cari + vade (ekstre PDF'i için)

  /// Cari, ekstre ve vade durumu birlikte okunur. Vade fonksiyonu yoksa (veritabanı güncellenmemişse) boş geçilir.
  Future<Map<String, dynamic>> _yukle() async {
    final c = await Api.get('/api/cari/${widget.ref}', {
      'bas': isoTarih(_aralik.start),
      'bit': isoTarih(_aralik.end),
    }) as Map<String, dynamic>;
    Map<String, dynamic>? v;
    try {
      v = Map<String, dynamic>.from(await Api.get('/api/vade/${widget.ref}') as Map);
    } catch (_) {}
    return {...c, '_vade': v};
  }

  Future<void> _ekstre() async {
    final s = _son;
    if (s == null) return;
    final firma = await firmaOku();
    if (!mounted) return;
    final v = (s['_vade'] as Map?) ?? const {};
    final unvan = metin(firma['unvan']);
    await belgeSecenekleri(
      context,
      baslik: 'Ekstre: ${metin(s['ad'])}',
      dosyaAdi: 'ekstre-${metin(s['kod']).replaceAll(RegExp(r'[^A-Za-z0-9-]'), '')}.pdf',
      olustur: () => ekstrePdf(s, v, firma),
      telefon: metin(s['tel1']),
      whatsappMesaj: [
        'Sayın ${metin(s['ad'])},',
        '${tarih(DateTime.now())} itibarıyla hesap bakiyeniz ${para(s['bakiye'])}.',
        if (sayiOf(v['gecikmis']) > 0) 'Vadesi geçen tutar ${para(v['gecikmis'])}.',
        if (unvan.isNotEmpty) unvan,
      ].join('\n'),
    );
  }

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    final bugun = DateTime(n.year, n.month, n.day);
    _aralik = DateTimeRange(start: bugun.subtract(const Duration(days: 90)), end: bugun);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.ad, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(tooltip: 'Ekstre yazdır / paylaş', icon: const Icon(Icons.print), onPressed: _ekstre),
          IconButton(
            tooltip: 'Faturaları',
            icon: const Icon(Icons.receipt_long),
            onPressed: () => cariFaturalariAc(context, widget.ref, widget.ad),
          ),
        ],
      ),
      body: VeriYukleyici<Map<String, dynamic>>(
        key: ValueKey('$_aralik$_surum'),
        yukle: _yukle,
        olustur: (c, s, yenile) {
          _son = s;
          final vade = (s['_vade'] as Map?)?.cast<String, dynamic>();
          final kalemler = (vade?['kalemler'] as List? ?? []).cast<Map<String, dynamic>>();
          final ekstre = (s['ekstre'] as Map?)?.cast<String, dynamic>() ?? {};
          final satirlar = (ekstre['satirlar'] as List? ?? []).cast<Map<String, dynamic>>();
          final borc = satirlar.fold<double>(0, (t, x) => t + sayiOf(x['borc']));
          final alacak = satirlar.fold<double>(0, (t, x) => t + sayiOf(x['alacak']));
          final adres = [metin(s['adres1']), metin(s['adres2']), metin(s['ilce']), metin(s['sehir'])]
              .where((e) => e.isNotEmpty)
              .join(' ');
          return RefreshIndicator(
            onRefresh: yenile,
            child: ListView(children: [
              Card(
                margin: const EdgeInsets.all(12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(metin(s['ad']), style: Theme.of(c).textTheme.titleLarge)),
                      BakiyeYazi(s['bakiye'], boyut: 20),
                    ]),
                    const Divider(),
                    BilgiSatiri('Kod', metin(s['kod'])),
                    BilgiSatiri('Telefon', [metin(s['tel1']), metin(s['tel2'])].where((e) => e.isNotEmpty).join(', ')),
                    BilgiSatiri('E-posta', metin(s['eposta'])),
                    BilgiSatiri('Adres', adres),
                    BilgiSatiri('Vergi dairesi', metin(s['vergi_dairesi'])),
                    BilgiSatiri('Vergi no', metin(s['vergi_no'])),
                    if (vade != null) BilgiSatiri('Vade', '${sayiOf(vade['vade_gun']).toInt()} gün'),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      FilledButton.icon(
                        onPressed: () async {
                          final r = await yeniIslemMenusu(c, cari: {'ref': s['ref'], 'kod': s['kod'], 'ad': s['ad']});
                          if (r == true) setState(() => _surum++);
                        },
                        icon: const Icon(Icons.add),
                        label: const Text('Fatura / tahsilat'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final r = await Navigator.push(
                              c, MaterialPageRoute(builder: (_) => CariFormu(cariId: (s['ref'] as num).toInt())));
                          if (r != null) setState(() => _surum++);
                        },
                        icon: const Icon(Icons.edit),
                        label: const Text('Kartı düzelt'),
                      ),
                    ]),
                  ]),
                ),
              ),
              if (vade != null && kalemler.isNotEmpty) ...[
                const Baslik('Vade durumu'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(children: [
                    _ozet(c, 'Vadesi geçen', vade['gecikmis'], renk: sayiOf(vade['gecikmis']) > 0 ? Colors.red.shade700 : null),
                    _ozet(c, '7 gün içinde', vade['yaklasan']),
                    _ozet(c, 'Ödenmemiş', vade['acik']),
                  ]),
                ),
                for (final k in kalemler)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      sayiOf(k['gecikme_gun']) > 0 ? Icons.warning_amber : Icons.schedule,
                      color: sayiOf(k['gecikme_gun']) > 0 ? Colors.red.shade700 : Colors.grey,
                    ),
                    title: Text(metin(k['no']).isEmpty
                        ? (k['tur'] == 'acilis' ? 'Devir bakiyesi' : metin(k['tur']))
                        : metin(k['no'])),
                    subtitle: Text('Vade ${tarih(k['vade'])}'
                        '${sayiOf(k['gecikme_gun']) > 0 ? ' • ${sayiOf(k['gecikme_gun']).toInt()} gün geçti' : ''}'),
                    trailing: Text(para(k['acik']), style: const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: sayiOf(k['fatura_id']) > 0 ? () => faturaAc(c, (k['fatura_id'] as num).toInt()) : null,
                  ),
              ],
              const Baslik('Hesap ekstresi'),
              TarihAraligi(aralik: _aralik, degisti: (r) => setState(() => _aralik = r)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(children: [
                  _ozet(c, 'Devir', ekstre['devir']),
                  _ozet(c, 'Borç', borc),
                  _ozet(c, 'Alacak', alacak),
                  _ozet(c, 'Bakiye', sayiOf(ekstre['devir']) + borc - alacak),
                ]),
              ),
              if (satirlar.isEmpty) const BosDurum('Bu tarih aralığında hareket yok'),
              for (final h in satirlar.reversed)
                ListTile(
                  dense: true,
                  leading: Icon(
                    sayiOf(h['borc']) > 0 ? Icons.arrow_upward : Icons.arrow_downward,
                    color: sayiOf(h['borc']) > 0 ? Colors.red : Colors.green,
                  ),
                  title: Text('${metin(h['tur_ad'])}  ${metin(h['fisno'])}'),
                  subtitle: Text([tarih(h['tarih']), metin(h['aciklama'])].where((e) => e.isNotEmpty).join('  •  ')),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        sayiOf(h['borc']) > 0 ? 'B ${para(h['borc'])}' : 'A ${para(h['alacak'])}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text('Bakiye ${para(h['bakiye'])}', style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                  onTap: h['fatura_mi'] == true && sayiOf(h['kaynak_ref']) > 0
                      ? () => faturaAc(c, (h['kaynak_ref'] as num).toInt())
                      : null,
                ),
              const SizedBox(height: 24),
            ]),
          );
        },
      ),
    );
  }

  Widget _ozet(BuildContext c, String ad, dynamic v, {Color? renk}) => Expanded(
        child: Column(children: [
          Text(ad, style: TextStyle(fontSize: 12, color: Theme.of(c).hintColor)),
          FittedBox(child: Text(para(v), style: TextStyle(fontWeight: FontWeight.bold, color: renk))),
        ]),
      );
}
