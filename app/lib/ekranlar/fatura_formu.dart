import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/birim.dart';
import 'kart_formlari.dart' show UrunFormu, yeniKasaEkle;
import 'secici.dart';

const faturaTurleri = <int, String>{
  8: 'Toptan Satış',
  7: 'Perakende Satış',
  9: 'Verilen Hizmet',
  3: 'Toptan Satış İade',
  2: 'Perakende Satış İade',
  1: 'Satınalma Faturası',
  4: 'Alınan Hizmet',
  6: 'Satınalma İade',
};

/// Satır tutarları (brüt, indirim, kdv, toplam) — veritabanındaki hesapla aynı.
(double, double, double, double) satirHesap(Map s, bool kdvDahil) {
  final miktar = sayiOf(s['miktar']), fiyat = sayiOf(s['fiyat']);
  final oran = sayiOf(s['kdv_orani']), ind = sayiOf(s['indirim_orani']);
  double y(double v) => (v * 100).roundToDouble() / 100;
  var brut = miktar * fiyat;
  if (kdvDahil) brut = brut / (1 + oran / 100);
  brut = y(brut);
  final indt = y(brut * ind / 100);
  final kdv = y((brut - indt) * oran / 100);
  return (brut, indt, kdv, brut - indt + kdv);
}

/// Yeni fatura veya mevcut faturanın düzenlenmesi.
class FaturaFormu extends StatefulWidget {
  final int? faturaId;
  final int trcode;
  final Map<String, dynamic>? cari;
  const FaturaFormu({super.key, this.faturaId, this.trcode = 8, this.cari});

  @override
  State<FaturaFormu> createState() => _FaturaFormuState();
}

class _FaturaFormuState extends State<FaturaFormu> {
  late int _tr = widget.trcode;
  DateTime _tarih = DateTime.now();
  Map<String, dynamic>? _cari;
  int _ambar = 0;
  bool _kdvDahil = false;
  bool _pesin = false;
  int? _kasaId;
  DateTime? _vade; // boşsa veritabanı tarih + carinin vade gününü yazar
  String? _no;
  final _belge = TextEditingController();
  final _aciklama = TextEditingController();
  final List<Map<String, dynamic>> _satirlar = [];
  List<Map<String, dynamic>> _ambarlar = [
    {'no': 0, 'ad': 'Merkez'}
  ];
  List<Map<String, dynamic>> _kasalar = [];
  bool _kasaYuklendi = false;
  bool _yukleniyor = false;
  bool _kaydediliyor = false;

  bool get _alisFiyati => _tr == 1 || _tr == 4 || _tr == 6;

  @override
  void initState() {
    super.initState();
    _cari = widget.cari;
    _kdvDahil = _tr == 7 || _tr == 2;
    _pesin = _tr == 7;
    Api.get('/api/ambar').then((r) {
      if (mounted) setState(() => _ambarlar = ((r as Map)['kayitlar'] as List).cast<Map<String, dynamic>>());
    }).catchError((_) {});
    _kasalariYukle();
    if (widget.faturaId != null) _yukle();
  }

  /// Kasalar okunur. Hiç kasa yoksa yeni fatura veresiye (peşin kapalı) başlar; yoksa kasa
  /// seçilemediği için fatura kaydedilemiyordu.
  Future<void> _kasalariYukle({bool ilkOtomatik = true}) async {
    try {
      final r = await Api.get('/api/kasa');
      if (!mounted) return;
      setState(() {
        _kasalar = ((r as Map)['kayitlar'] as List).cast<Map<String, dynamic>>();
        _kasaYuklendi = true;
        if (_kasaId == null || !_kasalar.any((k) => k['ref'] == _kasaId)) {
          _kasaId = _kasalar.isEmpty ? null : (_kasalar.first['ref'] as num).toInt();
        }
        if (_kasalar.isEmpty && ilkOtomatik && widget.faturaId == null) _pesin = false;
      });
    } catch (_) {
      if (mounted) setState(() => _kasaYuklendi = true);
    }
  }

  Future<void> _kasaEkle() async {
    final id = await yeniKasaEkle(context);
    if (id == null) return;
    await _kasalariYukle(ilkOtomatik: false);
    // Yeni eklenen kasa seçilir.
    if (mounted && _kasalar.any((k) => k['ref'] == id)) setState(() => _kasaId = id);
  }

  Future<void> _yukle() async {
    setState(() => _yukleniyor = true);
    try {
      final f = await Api.get('/api/fatura/${widget.faturaId}') as Map<String, dynamic>;
      setState(() {
        _no = metin(f['fisno']);
        _tr = (f['trcode'] as num).toInt();
        _tarih = tarihOf(f['tarih']) ?? DateTime.now();
        _cari = {'ref': f['cari_ref'], 'kod': f['cari_kod'], 'ad': f['cari']};
        _ambar = (f['ambar'] as num?)?.toInt() ?? 0;
        _kdvDahil = f['kdv_dahil'] == true;
        _pesin = f['nakit_kasa_id'] != null;
        _vade = tarihOf(f['vade']);
        if (_pesin) _kasaId = (f['nakit_kasa_id'] as num).toInt();
        _belge.text = metin(f['belgeno']);
        _aciklama.text = metin(f['aciklama']);
        for (final s in (f['satirlar'] as List)) {
          _satirlar.add({
            'urun_id': s['urun_id'],
            'kod': s['kod'],
            'ad': s['ad'],
            'birim': s['birim'],
            'carpan': s['carpan'],
            'miktar': sayiOf(s['miktar']),
            'fiyat': sayiOf(s['fiyat']),
            'kdv_orani': sayiOf(s['kdv_orani']),
            'indirim_orani': sayiOf(s['indirim_orani']),
          });
        }
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Fatura yüklenemedi: $e')));
    } finally {
      if (mounted) setState(() => _yukleniyor = false);
    }
  }

  @override
  void dispose() {
    _belge.dispose();
    _aciklama.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _urunDetay(dynamic urunId) async =>
      await Api.get('/api/stok/$urunId') as Map<String, dynamic>;

  /// Kart fiyatını faturanın KDV dahil/hariç ayarına çevirir (ör. KDV dahil kayıtlı perakende
  /// fiyatı, KDV hariç toptan faturada KDV'siz hale getirilir; aksi halde KDV iki kez eklenirdi).
  double _kdvUyarla(Map u, Map f) {
    final fiyat = sayiOf(f['fiyat']);
    final kartKdvDahil = f['kdv_dahil'] == 1 || f['kdv_dahil'] == true;
    final oran = sayiOf(u['kdv_orani']);
    double y(double v) => (v * 10000).roundToDouble() / 10000;
    if (kartKdvDahil && !_kdvDahil) return y(fiyat / (1 + oran / 100));
    if (!kartKdvDahil && _kdvDahil) return y(fiyat * (1 + oran / 100));
    return fiyat;
  }

  double _birimFiyati(Map u, String birim) {
    final tur = _alisFiyati ? 'alis' : 'satis';
    final f = (u['fiyatlar'] as List? ?? []).where((x) => x['tur'] == tur);
    final ayni = f.where((x) => x['birim'] == birim).toList();
    if (ayni.isNotEmpty) return _kdvUyarla(u, ayni.first as Map);
    final ana = f.where((x) => x['birim'] == u['ana_birim']).toList();
    final carpan = sayiOf(
        (u['birimler'] as List? ?? []).firstWhere((b) => b['birim'] == birim, orElse: () => {'carpan': 1})['carpan']);
    if (ana.isNotEmpty) return _kdvUyarla(u, ana.first as Map) * carpan;
    return 0;
  }

  Future<void> _satirEkle() async {
    final st = await stokSec(context);
    if (st == null || !mounted) return;
    Map<String, dynamic> u;
    try {
      u = await _urunDetay(st['ref']);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      return;
    }
    // Faturadan yeni açılan ürün en büyük birimiyle (ör. KOLİ) başlar; alışta genelde öyle gelir.
    var birim = metin(u['ana_birim']);
    if (st['yeni'] == true) {
      final bl = (u['birimler'] as List? ?? []).cast<Map>();
      if (bl.isNotEmpty) {
        birim = metin((bl.reduce((a, b) => sayiOf(b['carpan']) > sayiOf(a['carpan']) ? b : a))['birim']);
      }
    }
    double carpan = 1;
    for (final b in (u['birimler'] as List? ?? []).cast<Map>()) {
      if (b['birim'] == birim) carpan = sayiOf(b['carpan']) <= 0 ? 1 : sayiOf(b['carpan']);
    }
    final s = <String, dynamic>{
      'urun_id': u['ref'],
      'kod': u['kod'],
      'ad': u['ad'],
      'birim': birim,
      'carpan': carpan,
      'miktar': 1.0,
      'fiyat': _birimFiyati(u, birim),
      'kdv_orani': sayiOf(u['kdv_orani']),
      'indirim_orani': 0.0,
    };
    final d = await _satirDuzenle(s, u);
    if (d != null) setState(() => _satirlar.add(d));
  }

  /// Satır düzenleme. Üründe koli / paket tanımlı değilse satırdan ürün kartı açılıp tanımlanabilir;
  /// kart kaydedilince satır yeni birimlerle yeniden açılır.
  Future<Map<String, dynamic>?> _satirDuzenle(Map<String, dynamic> s,
      [Map<String, dynamic>? urun, VoidCallback? sil]) async {
    var u = urun;
    while (true) {
      final r = await _satirSayfasi(s, u, sil);
      if (r == null || r['__kart'] != true) return r;
      if (!mounted) return null;
      final kayit = await Navigator.push<dynamic>(
          context, MaterialPageRoute(builder: (_) => UrunFormu(urunId: (s['urun_id'] as num).toInt())));
      if (!mounted) return null;
      u = null; // ürün yeniden okunur
      if (kayit != null) {
        // Yeni birimlerle çarpan bozulmasın diye satır ana birime döner.
        try {
          final y = await _urunDetay(s['urun_id']);
          s = {...s, 'birim': metin(y['ana_birim']), 'carpan': 1.0};
          u = y;
        } catch (_) {}
      }
    }
  }

  Future<Map<String, dynamic>?> _satirSayfasi(Map<String, dynamic> s,
      [Map<String, dynamic>? urun, VoidCallback? sil]) async {
    Map<String, dynamic> u;
    try {
      u = urun ?? await _urunDetay(s['urun_id']);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      return null;
    }
    if (!mounted) return null;
    final birimler = (u['birimler'] as List? ?? []).cast<Map>();
    var birim = metin(s['birim']);
    final m = TextEditingController(text: sayiYaz(s['miktar']));
    final f = TextEditingController(text: sayiYaz(s['fiyat']));
    final k = TextEditingController(text: sayiYaz(s['kdv_orani']));
    final i = TextEditingController(text: sayiYaz(s['indirim_orani']));
    String? hata;
    // Birimler büyükten küçüğe: KOLİ, PAKET, ADET.
    final sirali = [...birimler]..sort((a, b) => sayiOf(b['carpan']).compareTo(sayiOf(a['carpan'])));
    String dokum(double ana) => miktarDokumu(ana, birimler, metin(u['ana_birim']));
    double carpanOf(String b) => b == metin(u['ana_birim'])
        ? 1
        : sayiOf(birimler.firstWhere((x) => x['birim'] == b, orElse: () => {'carpan': 1})['carpan']);
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(builder: (c, ss) {
        final mm = sayiCoz(m.text) ?? 0;
        return Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(c).viewInsets.bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(metin(u['ad']), style: Theme.of(c).textTheme.titleMedium),
            Text('${metin(u['kod'])}  •  Stok: ${miktar(u['miktar'])} ${metin(u['ana_birim'])}'
                '${dokum(sayiOf(u['miktar'])).isEmpty ? '' : ' (${dokum(sayiOf(u['miktar']))})'}'),
            const SizedBox(height: 12),
            if (birimler.length > 1) ...[
              Text('Hangi birimle giriyorsunuz?', style: Theme.of(c).textTheme.labelLarge),
              const SizedBox(height: 4),
              Wrap(spacing: 6, children: [
                for (final b in sirali)
                  ChoiceChip(
                    label: Text('${b['birim']}'),
                    selected: birim == b['birim'],
                    onSelected: (_) => ss(() {
                      birim = '${b['birim']}';
                      f.text = sayiYaz(_birimFiyati(u, birim));
                    }),
                  ),
              ]),
              if (carpanOf(birim) != 1)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(birimZinciri(birim, birimler, metin(u['ana_birim'])),
                      style: TextStyle(color: Theme.of(c).hintColor, fontSize: 12)),
                ),
              const SizedBox(height: 8),
            ],
            if (birimler.length <= 1 && !_yukleniyor)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => Navigator.pop(c, <String, dynamic>{'__kart': true}),
                  icon: const Icon(Icons.inventory_2_outlined, size: 18),
                  label: const Text('Koli / paket tanımla'),
                ),
              ),
            Row(children: [
              Expanded(child: _sayiAlani(m, 'Miktar ($birim)', otomatik: true, degisti: () => ss(() {}))),
              const SizedBox(width: 8),
              Expanded(child: _sayiAlani(f, _kdvDahil ? 'Birim fiyat (KDV dahil)' : 'Birim fiyat')),
            ]),
            if (carpanOf(birim) != 1)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Builder(builder: (_) {
                  final toplam = mm * carpanOf(birim);
                  final d = dokum(toplam);
                  final ek = d.isEmpty || d == '${miktar(mm)} $birim' ? '' : ' ($d)';
                  return Text('${miktar(mm)} $birim = ${miktar(toplam)} ${metin(u['ana_birim'])}$ek',
                      style: TextStyle(color: Colors.green.shade800, fontWeight: FontWeight.w600));
                }),
              ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _sayiAlani(k, 'KDV %')),
              const SizedBox(width: 8),
              Expanded(child: _sayiAlani(i, 'İndirim %')),
            ]),
            if (hata != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(hata!, style: TextStyle(color: Theme.of(c).colorScheme.error)),
              ),
            const SizedBox(height: 12),
            if (sil != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  onPressed: () {
                    Navigator.pop(c);
                    sil();
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Satırı sil'),
                ),
              ),
            FilledButton(
              onPressed: () {
                final m2 = sayiCoz(m.text), ff = sayiCoz(f.text), kk = sayiCoz(k.text) ?? 0, ii = sayiCoz(i.text) ?? 0;
                if (m2 == null || m2 <= 0) {
                  ss(() => hata = 'Miktar sıfırdan büyük olmalı');
                  return;
                }
                if (ff == null || ff < 0) {
                  ss(() => hata = 'Fiyat geçersiz');
                  return;
                }
                if (ii < 0 || ii > 100) {
                  ss(() => hata = 'İndirim %0-100 arası olmalı');
                  return;
                }
                Navigator.pop(c, <String, dynamic>{
                  ...s,
                  'birim': birim,
                  'carpan': carpanOf(birim),
                  'miktar': m2,
                  'fiyat': ff,
                  'kdv_orani': kk,
                  'indirim_orani': ii,
                });
              },
              child: const Text('Tamam'),
            ),
          ]),
        );
      }),
    );
  }

  Widget _sayiAlani(TextEditingController c, String etiket, {bool otomatik = false, VoidCallback? degisti}) =>
      TextField(
        controller: c,
        autofocus: otomatik,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: etiket, border: const OutlineInputBorder(), isDense: true),
        onChanged: degisti == null ? null : (_) => degisti(),
        onTap: () => c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length),
      );

  Future<void> _kaydet() async {
    String? hata;
    if (_cari == null) hata = 'Cari hesap seçin';
    if (_satirlar.isEmpty) hata ??= 'En az bir satır ekleyin';
    if (!_pesin && _vade != null && _vade!.isBefore(DateTime(_tarih.year, _tarih.month, _tarih.day))) {
      hata ??= 'Vade fatura tarihinden önce olamaz';
    }
    if (_pesin && _kasaId == null) {
      hata ??= _kasalar.isEmpty
          ? 'Tanımlı kasa yok. Kasa ekleyin ya da "Peşin" düğmesini kapatıp veresiye kaydedin.'
          : 'Peşin fatura için kasa seçin ya da "Peşin" düğmesini kapatın (veresiye).';
    }
    if (hata != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hata)));
      return;
    }
    setState(() => _kaydediliyor = true);
    try {
      final id = await Api.rpc('fatura_kaydet', {
        'p': {
          'id': widget.faturaId,
          'tur': _tr,
          'tarih': isoTarih(_tarih),
          'cari_id': _cari!['ref'],
          'ambar_no': _ambar,
          'belge_no': _belge.text.trim(),
          'aciklama': _aciklama.text.trim(),
          'kdv_dahil': _kdvDahil,
          'nakit_kasa_id': _pesin ? _kasaId : null,
          'vade': _pesin || _vade == null ? null : isoTarih(_vade!),
          'satirlar': [
            for (final s in _satirlar)
              {
                'urun_id': s['urun_id'],
                'birim': s['birim'],
                'miktar': s['miktar'],
                'fiyat': s['fiyat'],
                'kdv_orani': s['kdv_orani'],
                'indirim_orani': s['indirim_orani'],
              }
          ],
        }
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Fatura kaydedildi.')));
      Navigator.pop(context, id);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Kaydedilemedi: $e')));
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    var brut = 0.0, ind = 0.0, kdv = 0.0, top = 0.0;
    for (final s in _satirlar) {
      final h = satirHesap(s, _kdvDahil);
      brut += h.$1;
      ind += h.$2;
      kdv += h.$3;
      top += h.$4;
    }
    final odemeYonu = _alisFiyati || _tr == 2 || _tr == 3;
    return Scaffold(
      appBar: AppBar(title: Text(widget.faturaId == null ? 'Yeni fatura' : 'Fatura ${_no ?? ''}')),
      body: _yukleniyor
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(12), children: [
              DropdownButtonFormField<int>(
                value: _tr,
                decoration: const InputDecoration(labelText: 'Fatura türü', border: OutlineInputBorder()),
                items: [for (final e in faturaTurleri.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => setState(() => _tr = v ?? _tr),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: SecimAlani(
                    etiket: 'Tarih',
                    deger: tarih(_tarih),
                    ikon: Icons.event,
                    onTap: () async {
                      final t = await tarihSec(context, _tarih);
                      if (t != null) setState(() => _tarih = t);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _ambarlar.any((a) => a['no'] == _ambar) ? _ambar : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Ambar', border: OutlineInputBorder()),
                    items: [
                      for (final a in _ambarlar)
                        DropdownMenuItem(value: (a['no'] as num).toInt(), child: Text('${a['no']} ${metin(a['ad'])}')),
                    ],
                    onChanged: (v) => setState(() => _ambar = v ?? 0),
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              SecimAlani(
                etiket: 'Cari hesap',
                deger: _cari == null ? null : '${metin(_cari!['kod'])}  ${metin(_cari!['ad'])}',
                ikon: Icons.person,
                onTap: () async {
                  final c = await cariSec(context, yeniTur: _alisFiyati ? 2 : 1);
                  if (c != null) setState(() => _cari = c);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _belge,
                decoration: const InputDecoration(labelText: 'Belge no (isteğe bağlı)', border: OutlineInputBorder()),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Fiyatlar KDV dahil'),
                value: _kdvDahil,
                onChanged: (v) => setState(() => _kdvDahil = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(odemeYonu ? 'Peşin ödendi (kasadan)' : 'Peşin tahsil edildi (kasaya)'),
                subtitle: Text(
                    _pesin
                        ? (odemeYonu ? 'Tutar seçilen kasadan çıkar' : 'Tutar seçilen kasaya girer')
                        : 'Veresiye: tutar cari hesabın bakiyesine yazılır, ödeme sonra alınır',
                    style: const TextStyle(fontSize: 12)),
                value: _pesin,
                onChanged: (v) => setState(() => _pesin = v),
              ),
              if (!_pesin)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    Expanded(
                      child: SecimAlani(
                        etiket: 'Vade (ödeme günü)',
                        deger: _vade == null ? 'Otomatik: carinin vade günü kadar sonra' : tarih(_vade),
                        ikon: Icons.event_available,
                        onTap: () async {
                          final t = await tarihSec(context, _vade ?? _tarih.add(const Duration(days: 30)));
                          if (t != null) setState(() => _vade = t);
                        },
                      ),
                    ),
                    if (_vade != null)
                      IconButton(
                        tooltip: 'Vadeyi otomatik yap',
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => _vade = null),
                      ),
                  ]),
                ),
              if (_pesin && _kasaYuklendi && _kasalar.isEmpty)
                Card(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Henüz kasa tanımlı değil, bu yüzden kasa seçilemiyor.'),
                      const SizedBox(height: 6),
                      Wrap(spacing: 8, runSpacing: 4, children: [
                        FilledButton.tonalIcon(
                          onPressed: _kasaEkle,
                          icon: const Icon(Icons.add),
                          label: const Text('Kasa ekle'),
                        ),
                        OutlinedButton(
                          onPressed: () => setState(() => _pesin = false),
                          child: const Text('Veresiye kaydet'),
                        ),
                      ]),
                    ]),
                  ),
                )
              else if (_pesin)
                Row(children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: _kasalar.any((k) => k['ref'] == _kasaId) ? _kasaId : null,
                      decoration: const InputDecoration(labelText: 'Kasa', border: OutlineInputBorder()),
                      items: [
                        for (final k in _kasalar)
                          DropdownMenuItem(
                              value: (k['ref'] as num).toInt(), child: Text('${k['kod']}  ${metin(k['ad'])}')),
                      ],
                      onChanged: (v) => setState(() => _kasaId = v),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    tooltip: 'Yeni kasa',
                    onPressed: _kasaEkle,
                    icon: const Icon(Icons.add),
                  ),
                ]),
              const SizedBox(height: 8),
              Row(children: [
                Text('Satırlar', style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                TextButton.icon(onPressed: _satirEkle, icon: const Icon(Icons.add), label: const Text('Ürün ekle')),
              ]),
              if (_satirlar.isEmpty)
                const Padding(padding: EdgeInsets.all(16), child: Text('Henüz satır yok. "Ürün ekle" ile ekleyin.')),
              for (var i = 0; i < _satirlar.length; i++) _satirKarti(i),
              const SizedBox(height: 10),
              TextField(
                controller: _aciklama,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Açıklama', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 90),
            ]),
      bottomNavigationBar: SafeArea(
        child: Material(
          elevation: 8,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(children: [
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Ara toplam ${para(brut - ind)}  •  KDV ${para(kdv)}', style: const TextStyle(fontSize: 12)),
                  Text('Genel toplam ${para(top)}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                ]),
              ),
              FilledButton.icon(
                onPressed: _kaydediliyor || _yukleniyor ? null : _kaydet,
                icon: _kaydediliyor
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.save),
                label: const Text('Kaydet'),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _satirKarti(int i) {
    final s = _satirlar[i];
    final h = satirHesap(s, _kdvDahil);
    return Dismissible(
      key: ObjectKey(s),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: Colors.red,
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      onDismissed: (_) => setState(() => _satirlar.remove(s)),
      child: Card(
        child: ListTile(
          title: Text(metin(s['ad']), maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text('${sayiYaz(s['miktar'])} ${metin(s['birim'])} × ${para(s['fiyat'])}'
              '${sayiOf(s['indirim_orani']) > 0 ? '  −%${sayiYaz(s['indirim_orani'])}' : ''}'
              '  •  KDV %${sayiYaz(s['kdv_orani'])}'),
          trailing: Text(para(h.$4), style: const TextStyle(fontWeight: FontWeight.bold)),
          onTap: () async {
            final y = await _satirDuzenle(s, null, () => setState(() => _satirlar.remove(s)));
            if (y != null) {
              final j = _satirlar.indexOf(s);
              if (j >= 0) setState(() => _satirlar[j] = y);
            }
          },
        ),
      ),
    );
  }
}
