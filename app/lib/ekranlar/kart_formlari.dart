import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/birim.dart';
import '../core/yetki.dart';
import 'secici.dart' show sayiCoz, sayiYaz;

/// Addan kart kodu önerir: "Çay Bardağı 6'lı" -> "CAY-BARDAGI-6-LI" (en çok 20 karakter).
String kodOner(String ad) {
  const tr = {'ç': 'C', 'Ç': 'C', 'ğ': 'G', 'Ğ': 'G', 'ı': 'I', 'İ': 'I', 'i': 'I', 'ö': 'O', 'Ö': 'O',
    'ş': 'S', 'Ş': 'S', 'ü': 'U', 'Ü': 'U'};
  final b = StringBuffer();
  for (final r in ad.trim().split('')) {
    b.write(tr[r] ?? r.toUpperCase());
  }
  var k = b.toString().replaceAll(RegExp(r'[^A-Z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  if (k.length > 20) k = k.substring(0, 20).replaceAll(RegExp(r'-+$'), '');
  return k;
}

/// Kod kullanıcı tarafından yazılmadıysa (öneriyse) ve başka kartta varsa sonuna -2, -3... eklenip
/// yeniden denenir.
Future<dynamic> _otomatikKodla(String kod, bool oneri, Future<dynamic> Function(String kod) kaydet) async {
  for (var i = 1;; i++) {
    final k = i == 1 ? kod : '$kod-$i';
    try {
      return await kaydet(k);
    } catch (e) {
      if (!oneri || i >= 9 || !'$e'.contains('kodu zaten')) rethrow;
    }
  }
}

// =================================================================== ÜRÜN
class _Birim {
  final TextEditingController ad;
  final TextEditingController icAdet;
  final TextEditingController barkod;
  final TextEditingController satis;
  final TextEditingController toptan;
  final TextEditingController alis;
  String? icBirim;
  // Fiyatın kartta KDV dahil mi kayıtlı olduğu (Logo'dan gelen perakende fiyatları genelde dahildir).
  // Kaydederken korunur; yoksa KDV dahil fiyat KDV hariç sanılıp faturaya fazla yansırdı.
  final kdvDahil = <TextEditingController, bool>{};
  _Birim({String ad = '', String icAdet = '', String barkod = '', this.icBirim})
      : ad = TextEditingController(text: ad),
        icAdet = TextEditingController(text: icAdet),
        barkod = TextEditingController(text: barkod),
        satis = TextEditingController(),
        toptan = TextEditingController(),
        alis = TextEditingController();
  String get kod => ad.text.trim().toUpperCase();
  void dispose() {
    for (final c in [ad, icAdet, barkod, satis, toptan, alis]) {
      c.dispose();
    }
  }
}

/// Ürün (malzeme) kartı: genel bilgiler, birimler (koli/paket/adet), barkodlar ve fiyatlar.
class UrunFormu extends StatefulWidget {
  final int? urunId;
  /// Yeni ürün için hazır ad (ör. faturada aranıp bulunamayan ad).
  final String? ilkAd;
  const UrunFormu({super.key, this.urunId, this.ilkAd});
  @override
  State<UrunFormu> createState() => _UrunFormuState();
}

class _UrunFormuState extends State<UrunFormu> {
  final _kod = TextEditingController();
  final _ad = TextEditingController();
  final _grup = TextEditingController();
  final _ozel = TextEditingController();
  final _uretici = TextEditingController();
  final _kdv = TextEditingController(text: '20');
  final _min = TextEditingController(text: '0');
  final _aciklama = TextEditingController();
  bool _aktif = true;
  final List<_Birim> _birimler = [_Birim(ad: 'ADET')]; // ilk eleman ana birim
  List<Map<String, dynamic>> _digerFiyatlar = []; // GENEL/TOPTAN dışındaki listeler korunur
  bool _yukleniyor = false;
  bool _kaydediliyor = false;
  String _oneriKod = ''; // addan önerilen kod; kullanıcı kodu değiştirmedikçe ad yazıldıkça güncellenir

  @override
  void initState() {
    super.initState();
    if (widget.urunId != null) {
      _yukle();
    } else {
      _ad.text = widget.ilkAd ?? '';
      _kod.text = _oneriKod = kodOner(_ad.text);
      _ad.addListener(_adDegisti);
    }
  }

  void _adDegisti() {
    if (_kod.text != _oneriKod) return;
    final k = kodOner(_ad.text);
    if (k == _oneriKod) return;
    _kod.text = _oneriKod = k;
  }

  @override
  void dispose() {
    _ad.removeListener(_adDegisti);
    for (final c in [_kod, _ad, _grup, _ozel, _uretici, _kdv, _min, _aciklama]) {
      c.dispose();
    }
    for (final b in _birimler) {
      b.dispose();
    }
    super.dispose();
  }

  Future<void> _yukle() async {
    setState(() => _yukleniyor = true);
    try {
      final u = await Api.get('/api/stok/${widget.urunId}') as Map<String, dynamic>;
      final ana = metin(u['ana_birim']);
      _kod.text = metin(u['kod']);
      _ad.text = metin(u['ad']);
      _grup.text = metin(u['grup']);
      _ozel.text = metin(u['ozel_kod']);
      _uretici.text = metin(u['uretici_kodu']);
      _kdv.text = sayiYaz(u['kdv_orani']);
      _min.text = sayiYaz(u['min_stok']);
      _aciklama.text = metin(u['aciklama']);
      _aktif = u['aktif'] != false;
      for (final b in _birimler) {
        b.dispose();
      }
      _birimler.clear();
      // Logo'dan gelen kartlarda "içinde" bilgisi yoksa çarpanlardan bulunur (KOLİ 120, PAKET 12 ->
      // 1 KOLİ içinde 10 PAKET). Birimler küçükten büyüğe sıralanır: ADET, PAKET, KOLİ.
      final bl = birimleriTamamla((u['birimler'] as List? ?? []).cast<Map>(), ana)
        ..sort((a, b) => sayiOf(a['carpan']).compareTo(sayiOf(b['carpan'])));
      final anaB = bl.where((b) => b['birim'] == ana).toList();
      _birimler.add(_Birim(ad: ana, barkod: anaB.isEmpty ? '' : metin(anaB.first['barkod'])));
      for (final b in bl.where((b) => b['birim'] != ana)) {
        _birimler.add(_Birim(ad: metin(b['birim']), icAdet: sayiYaz(b['ic_adet']), barkod: metin(b['barkod']),
            icBirim: metin(b['ic_birim'])));
      }
      _digerFiyatlar = [];
      for (final f in (u['fiyatlar'] as List? ?? []).cast<Map>()) {
        final liste = metin(f['liste']).isEmpty ? 'GENEL' : metin(f['liste']);
        final b = _birimler.where((x) => x.kod == f['birim']).toList();
        final c = b.isEmpty
            ? null
            : (f['tur'] == 'alis'
                ? (liste == 'GENEL' ? b.first.alis : null)
                : (liste == 'GENEL' ? b.first.satis : (liste == 'TOPTAN' ? b.first.toptan : null)));
        if (c != null && c.text.isEmpty) {
          c.text = sayiYaz(f['fiyat']);
          b.first.kdvDahil[c] = f['kdv_dahil'] == 1 || f['kdv_dahil'] == true;
        } else {
          _digerFiyatlar.add({
            'tur': f['tur'], 'liste': liste, 'birim': f['birim'], 'fiyat': f['fiyat'],
            'kdv_dahil': f['kdv_dahil'] == 1 || f['kdv_dahil'] == true
          });
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ürün yüklenemedi: $e')));
    } finally {
      if (mounted) setState(() => _yukleniyor = false);
    }
  }

  /// Birimin içindeki birim için seçilebilecekler: kendisi dışındaki bütün birimler
  /// (döngü olursa çarpan hesaplanamaz ve kart uyarı verir).
  List<String> _icSecenekler(_Birim b) =>
      _birimler.where((x) => !identical(x, b)).map((x) => x.kod).where((k) => k.isNotEmpty).toSet().toList();

  /// Formdaki birimler, ortak hesaplar için harita olarak.
  List<Map<String, dynamic>> _birimHaritalari() => [
        for (final b in _birimler)
          if (b.kod.isNotEmpty && _carpan(b) != null)
            {'birim': b.kod, 'carpan': _carpan(b), 'ic_birim': identical(b, _birimler.first) ? null : _icBirim(b),
             'ic_adet': identical(b, _birimler.first) ? null : sayiCoz(b.icAdet.text)}
      ];

  /// Hazır paketleme: "Koli ve paket" PAKET (içinde ADET) ve KOLİ (içinde PAKET) ekler,
  /// "Yalnızca koli" KOLİ (içinde ADET) ekler. Var olan birim tekrar eklenmez.
  void _hazirEkle(List<(String, String)> eklenecek) {
    setState(() {
      for (final (ad, ic) in eklenecek) {
        if (_birimler.any((x) => x.kod == ad)) continue;
        _birimler.add(_Birim(ad: ad, icBirim: ic == '' ? _birimler.first.kod : ic));
      }
    });
  }

  /// Ekranda seçili görünen iç birim. Kayıtlı değer artık yoksa (birim adı değişti, birim
  /// silindi, yeni eklenen birimin adı henüz yazılmamıştı) listedeki ilk birim kullanılır.
  String? _icBirim(_Birim b) {
    final s = _icSecenekler(b);
    if (s.contains(b.icBirim)) return b.icBirim;
    return s.isEmpty ? null : s.first;
  }

  /// Birimin ana birim cinsinden karşılığı (zincirleme: KOLİ -> PAKET -> ADET).
  double? _carpan(_Birim b, [int derinlik = 0]) {
    if (identical(b, _birimler.first)) return 1;
    if (derinlik > 10) return null;
    final n = sayiCoz(b.icAdet.text);
    if (n == null || n <= 0) return null;
    final icAd = _icBirim(b);
    final ic = _birimler.where((x) => x.kod == icAd && !identical(x, b)).toList();
    if (ic.isEmpty) return null;
    final c = _carpan(ic.first, derinlik + 1);
    return c == null ? null : n * c;
  }

  Future<void> _kaydet() async {
    if (_kod.text.trim().isEmpty || _ad.text.trim().isEmpty) {
      _uyar('Ürün kodu ve adı zorunlu');
      return;
    }
    final kodlar = <String>{};
    for (final b in _birimler) {
      if (b.kod.isEmpty) {
        _uyar('Birim adı boş olamaz');
        return;
      }
      if (!kodlar.add(b.kod)) {
        _uyar('${b.kod} birimi iki kez yazılmış');
        return;
      }
      if (_carpan(b) == null) {
        _uyar('${b.kod}: içindeki miktarı ve birimi girin');
        return;
      }
    }
    final fiyatlar = <Map<String, dynamic>>[..._digerFiyatlar];
    for (final b in _birimler) {
      void ekle(TextEditingController c, String tur, String liste) {
        final v = sayiCoz(c.text);
        if (v != null) {
          fiyatlar.add({'tur': tur, 'liste': liste, 'birim': b.kod, 'fiyat': v, 'kdv_dahil': b.kdvDahil[c] ?? false});
        }
      }

      ekle(b.satis, 'satis', 'GENEL');
      ekle(b.toptan, 'satis', 'TOPTAN');
      ekle(b.alis, 'alis', 'GENEL');
    }
    setState(() => _kaydediliyor = true);
    try {
      final kod = _kod.text.trim();
      final id = await _otomatikKodla(kod, widget.urunId == null && kod == _oneriKod, (kod) => Api.rpc('urun_kaydet', {
        'p': {
          'id': widget.urunId,
          'kod': kod,
          'ad': _ad.text.trim(),
          'grup': _grup.text.trim(),
          'ozel_kod': _ozel.text.trim(),
          'uretici_kodu': _uretici.text.trim(),
          'kdv': sayiCoz(_kdv.text) ?? 20,
          'ana_birim': _birimler.first.kod,
          'min_stok': sayiCoz(_min.text) ?? 0,
          'aktif': _aktif,
          'aciklama': _aciklama.text.trim(),
          'birimler': [
            for (final b in _birimler)
              {
                'birim': b.kod,
                'carpan': _carpan(b),
                'ic_birim': identical(b, _birimler.first) ? null : _icBirim(b),
                'ic_adet': identical(b, _birimler.first) ? null : sayiCoz(b.icAdet.text),
                'barkod': b.barkod.text.trim(),
              }
          ],
          'fiyatlar': fiyatlar,
        }
      }));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ürün kaydedildi.')));
      Navigator.pop(context, id);
    } catch (e) {
      _uyar('Kaydedilemedi: $e');
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  String _fiyatEtiket(_Birim b, TextEditingController c, String ad) =>
      b.kdvDahil[c] == true ? '$ad (KDV dahil)' : ad;

  void _uyar(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Widget _alan(TextEditingController c, String etiket, {bool sayi = false, bool buyuk = false, bool enabled = true}) =>
      TextField(
        controller: c,
        enabled: enabled,
        keyboardType: sayi ? const TextInputType.numberWithOptions(decimal: true) : null,
        textCapitalization: buyuk ? TextCapitalization.characters : TextCapitalization.sentences,
        decoration: InputDecoration(labelText: etiket, border: const OutlineInputBorder(), isDense: true),
        onChanged: (_) => setState(() {}),
      );

  @override
  Widget build(BuildContext context) {
    final ana = _birimler.first;
    // Var olan ürünün fiyatları yalnızca izinli kullanıcıca değiştirilir (veritabanı da denetler).
    final fiyatKilitli = widget.urunId != null && !Yetki.izin('fiyat_degistir');
    return Scaffold(
      appBar: AppBar(title: Text(widget.urunId == null ? 'Yeni ürün' : 'Ürün kartı')),
      body: _yukleniyor
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(12), children: [
              Row(children: [
                Expanded(flex: 2, child: _alan(_kod, 'Ürün kodu *', buyuk: true)),
                const SizedBox(width: 8),
                Expanded(child: _alan(_kdv, 'KDV %', sayi: true)),
              ]),
              const SizedBox(height: 10),
              _alan(_ad, 'Ürün adı *'),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _alan(_grup, 'Grup kodu', buyuk: true)),
                const SizedBox(width: 8),
                Expanded(child: _alan(_ozel, 'Özel kod', buyuk: true)),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _alan(_uretici, 'Üretici kodu')),
                const SizedBox(width: 8),
                Expanded(child: _alan(_min, 'Asgari stok (${ana.kod})', sayi: true)),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Aktif (listelerde görünsün)'),
                value: _aktif,
                onChanged: (v) => setState(() => _aktif = v),
              ),
              const Divider(),
              Row(children: [
                Text('Birimler ve barkodlar', style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => setState(() => _birimler.add(_Birim(icBirim: _birimler.last.kod))),
                  icon: const Icon(Icons.add),
                  label: const Text('Başka birim'),
                ),
              ]),
              Text('Stok ${ana.kod.isEmpty ? 'ana birimle' : ana.kod} olarak sayılır. Ürün koli ya da paketle '
                  'geliyorsa her birimin içinde kaç tane olduğunu yazın; faturada koli, paket veya '
                  '${ana.kod.isEmpty ? 'ana birim' : ana.kod.toLowerCase()} seçip girebilirsiniz.',
                  style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 8),
              for (var i = 0; i < _birimler.length; i++) _birimKarti(i),
              if (_birimler.length == 1)
                Wrap(spacing: 8, runSpacing: 4, children: [
                  OutlinedButton.icon(
                    onPressed: () => _hazirEkle([('PAKET', ''), ('KOLİ', 'PAKET')]),
                    icon: const Icon(Icons.inventory_2_outlined),
                    label: const Text('Koli ve paket ekle'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _hazirEkle([('KOLİ', '')]),
                    icon: const Icon(Icons.inventory_outlined),
                    label: const Text('Yalnızca koli ekle'),
                  ),
                ]),
              const Divider(),
              Text('Fiyatlar', style: Theme.of(context).textTheme.titleMedium),
              if (fiyatKilitli)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('Fiyat değiştirme yetkiniz yok; fiyatları yönetici değiştirir.',
                      style: TextStyle(fontSize: 12, color: Colors.orange.shade900)),
                ),
              const Text('Yeni girilen fiyatlar KDV hariçtir. Logo\'dan KDV dahil gelen fiyatlar "KDV dahil" diye '
                  'işaretlidir ve öyle saklanır.', style: TextStyle(fontSize: 12)),
              const SizedBox(height: 8),
              for (final b in _birimler)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    SizedBox(width: 70, child: Text(b.kod, style: const TextStyle(fontWeight: FontWeight.bold))),
                    Expanded(child: _alan(b.satis, _fiyatEtiket(b, b.satis, 'Satış'), sayi: true, enabled: !fiyatKilitli)),
                    const SizedBox(width: 6),
                    Expanded(child: _alan(b.toptan, _fiyatEtiket(b, b.toptan, 'Toptan'), sayi: true, enabled: !fiyatKilitli)),
                    const SizedBox(width: 6),
                    Expanded(child: _alan(b.alis, _fiyatEtiket(b, b.alis, 'Alış'), sayi: true, enabled: !fiyatKilitli)),
                  ]),
                ),
              if (_digerFiyatlar.isNotEmpty)
                Text('Ayrıca ${_digerFiyatlar.length} farklı fiyat listesi kaydı korunuyor.',
                    style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
              const SizedBox(height: 10),
              _alan(_aciklama, 'Açıklama'),
              const SizedBox(height: 80),
            ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            onPressed: _kaydediliyor || _yukleniyor ? null : _kaydet,
            icon: const Icon(Icons.save),
            label: const Text('Kaydet'),
          ),
        ),
      ),
    );
  }

  Widget _birimKarti(int i) {
    final b = _birimler[i];
    final anaMi = i == 0;
    final secenekler = _icSecenekler(b);
    final c = _carpan(b);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: _alan(b.ad, anaMi ? 'Ana birim (stokta sayılan, ör. ADET)' : 'Birim adı (ör. KOLİ)',
                    buyuk: true)),
            if (!anaMi)
              IconButton(
                tooltip: 'Birimi kaldır',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => setState(() => _birimler.removeAt(i).dispose()),
              ),
          ]),
          if (!anaMi) ...[
            const SizedBox(height: 8),
            Row(children: [
              Text('1 ${b.kod.isEmpty ? 'birim' : b.kod} içinde  '),
              SizedBox(width: 90, child: _alan(b.icAdet, 'Kaç tane', sayi: true)),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _icBirim(b),
                  isDense: true,
                  decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                  items: [for (final s in secenekler) DropdownMenuItem(value: s, child: Text(s))],
                  onChanged: (v) => setState(() => b.icBirim = v),
                ),
              ),
            ]),
            const SizedBox(height: 4),
            Text(
                c == null
                    ? (sayiCoz(b.icAdet.text) == null
                        ? 'İçinde kaç tane olduğunu yazın'
                        : 'Birimler birbirinin içinde olamaz, içindeki birimi değiştirin')
                    : birimZinciri(b.kod, _birimHaritalari(), _birimler.first.kod),
                style: TextStyle(color: c == null ? Colors.red : Colors.green.shade800, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 8),
          _alan(b.barkod, '${b.kod.isEmpty ? 'Birim' : b.kod} barkodu'),
        ]),
      ),
    );
  }
}

// =================================================================== CARİ
const _cariAlanlar = [
  ('kod', 'Cari kodu *', TextInputType.text),
  ('ad', 'Unvan *', TextInputType.text),
  ('tel1', 'Telefon', TextInputType.phone),
  ('tel2', 'Telefon 2', TextInputType.phone),
  ('eposta', 'E-posta', TextInputType.emailAddress),
  ('adres1', 'Adres', TextInputType.streetAddress),
  ('adres2', 'Adres 2', TextInputType.streetAddress),
  ('ilce', 'İlçe', TextInputType.text),
  ('sehir', 'Şehir', TextInputType.text),
  ('vergi_dairesi', 'Vergi dairesi', TextInputType.text),
  ('vergi_no', 'Vergi no / TC kimlik no', TextInputType.number),
  ('risk_limiti', 'Risk limiti (₺)', TextInputType.number),
  ('vade_gun', 'Ödeme vadesi (gün)', TextInputType.number),
  ('aciklama', 'Açıklama', TextInputType.text),
];

class CariFormu extends StatefulWidget {
  final int? cariId;
  /// Yeni cari için hazır unvan ve tür (1 müşteri, 2 tedarikçi, 3 ikisi de).
  final String? ilkAd;
  final int? ilkTur;
  const CariFormu({super.key, this.cariId, this.ilkAd, this.ilkTur});
  @override
  State<CariFormu> createState() => _CariFormuState();
}

class _CariFormuState extends State<CariFormu> {
  final _c = {for (final a in _cariAlanlar) a.$1: TextEditingController()};
  late int _tur = widget.ilkTur ?? 1;
  bool _aktif = true;
  bool _yukleniyor = false;
  bool _kaydediliyor = false;
  String _oneriKod = '';

  @override
  void initState() {
    super.initState();
    if (widget.cariId != null) {
      _yukle();
    } else {
      _c['ad']!.text = widget.ilkAd ?? '';
      _c['kod']!.text = _oneriKod = kodOner(_c['ad']!.text);
      _c['vade_gun']!.text = '30';
      _c['ad']!.addListener(_adDegisti);
    }
  }

  void _adDegisti() {
    final kod = _c['kod']!;
    if (kod.text != _oneriKod) return;
    final k = kodOner(_c['ad']!.text);
    if (k == _oneriKod) return;
    kod.text = _oneriKod = k;
  }

  @override
  void dispose() {
    _c['ad']!.removeListener(_adDegisti);
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _yukle() async {
    setState(() => _yukleniyor = true);
    try {
      final c = await Api.get('/api/cari/${widget.cariId}', {'bas': isoTarih(DateTime.now()), 'bit': isoTarih(DateTime.now())})
          as Map<String, dynamic>;
      for (final a in _cariAlanlar) {
        final v = c[a.$1];
        _c[a.$1]!.text = (a.$1 == 'risk_limiti' || a.$1 == 'vade_gun') && v != null ? sayiYaz(v) : metin(v);
      }
      _tur = (c['tur'] as num?)?.toInt() ?? 3;
      _aktif = c['aktif'] != false;
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Yüklenemedi: $e')));
    } finally {
      if (mounted) setState(() => _yukleniyor = false);
    }
  }

  Future<void> _kaydet() async {
    if (_c['kod']!.text.trim().isEmpty || _c['ad']!.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cari kodu ve unvan zorunlu')));
      return;
    }
    setState(() => _kaydediliyor = true);
    try {
      final kod0 = _c['kod']!.text.trim();
      final id = await _otomatikKodla(kod0, widget.cariId == null && kod0 == _oneriKod, (kod) => Api.rpc('cari_kaydet', {
        'p': {
          'id': widget.cariId,
          for (final a in _cariAlanlar)
            a.$1: a.$1 == 'risk_limiti'
                ? sayiCoz(_c[a.$1]!.text)
                : (a.$1 == 'vade_gun' ? sayiCoz(_c[a.$1]!.text)?.round() : _c[a.$1]!.text.trim()),
          'kod': kod,
          'tur': _tur,
          'aktif': _aktif,
        }
      }));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cari kart kaydedildi.')));
      Navigator.pop(context, id);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Kaydedilemedi: $e')));
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.cariId == null ? 'Yeni cari hesap' : 'Cari kartı')),
      body: _yukleniyor
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(12), children: [
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('Müşteri')),
                  ButtonSegment(value: 2, label: Text('Tedarikçi')),
                  ButtonSegment(value: 3, label: Text('İkisi de')),
                ],
                selected: {_tur},
                onSelectionChanged: (s) => setState(() => _tur = s.first),
              ),
              const SizedBox(height: 12),
              for (final a in _cariAlanlar) ...[
                TextField(
                  controller: _c[a.$1],
                  keyboardType: a.$3,
                  textCapitalization: a.$1 == 'kod' ? TextCapitalization.characters : TextCapitalization.words,
                  decoration: InputDecoration(labelText: a.$2, border: const OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 10),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Aktif'),
                value: _aktif,
                onChanged: (v) => setState(() => _aktif = v),
              ),
              const SizedBox(height: 60),
            ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            onPressed: _kaydediliyor || _yukleniyor ? null : _kaydet,
            icon: const Icon(Icons.save),
            label: const Text('Kaydet'),
          ),
        ),
      ),
    );
  }
}

/// Kasa kartı ekleme: kasa adı yazılır, kod boş bırakılırsa addan önerilir (aynı kod varsa -2, -3 eklenir).
/// Eklenen kasanın numarasını döndürür; vazgeçilirse veya eklenemezse null.
Future<int?> yeniKasaEkle(BuildContext context) async {
  final ad = TextEditingController(), kod = TextEditingController();
  String? hata;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, ss) => AlertDialog(
        title: const Text('Yeni kasa'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: ad,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: 'Kasa adı *', hintText: 'ör. Dükkan kasası', errorText: hata),
          ),
          TextField(
            controller: kod,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Kasa kodu (boş bırakılabilir)'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(
            onPressed: () {
              if (ad.text.trim().isEmpty && kod.text.trim().isEmpty) {
                ss(() => hata = 'Kasa adını yazın');
                return;
              }
              Navigator.pop(c, true);
            },
            child: const Text('Ekle'),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return null;
  final adMetin = ad.text.trim().isEmpty ? kod.text.trim() : ad.text.trim();
  final elleKod = kod.text.trim();
  final oneri = elleKod.isEmpty;
  try {
    final id = await _otomatikKodla(oneri ? (kodOner(adMetin).isEmpty ? 'KASA' : kodOner(adMetin)) : elleKod, oneri,
        (k) => Api.rpc('kasa_ekle', {'p_kod': k, 'p_ad': adMetin}));
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('$adMetin eklendi.')));
    }
    return id is num ? id.toInt() : -1;
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Eklenemedi: $e')));
    return null;
  }
}
