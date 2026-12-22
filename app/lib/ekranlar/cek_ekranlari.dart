import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/widgets.dart';
import '../core/yetki.dart';
import 'kart_formlari.dart' show yeniKasaEkle;
import 'secici.dart';
import 'yonlendir.dart';

/// Çek işlemleri: ekrandaki ad, açıklama, gereken seçim.
class _Islem {
  final String kod;
  final String ad;
  final String aciklama;
  final bool cariGerekli;
  final bool kasaGerekli;
  final IconData ikon;
  const _Islem(this.kod, this.ad, this.aciklama, this.ikon, {this.cariGerekli = false, this.kasaGerekli = false});
}

const _ciro = _Islem('ciro', 'Tedarikçiye ciro et', 'Çek tedarikçiye verilir, ona olan borcunuz düşer.',
    Icons.forward, cariGerekli: true);
const _tahsil = _Islem('tahsil', 'Tahsil edildi', 'Çekin parası seçilen kasaya girer.', Icons.savings,
    kasaGerekli: true);
const _karsiliksiz = _Islem('karsiliksiz', 'Karşılıksız çıktı', 'Çekin tutarı müşteriye tekrar borç yazılır.',
    Icons.report_gmailerrorred);
const _musteriyeIade = _Islem('iade', 'Müşteriye iade et', 'Çek müşteriye geri verilir, tutarı ona tekrar borç yazılır.',
    Icons.undo);
const _geriGeldi = _Islem('geri_geldi', 'Tedarikçiden geri geldi',
    'Ciro ettiğiniz çek geri geldi: tedarikçiye borcunuz geri yazılır, çek portföye döner.', Icons.reply);
const _odendi = _Islem('odendi', 'Ödendi', 'Kendi çekinizin parası seçilen kasadan çıkar.', Icons.payments,
    kasaGerekli: true);
const _geriAlindi = _Islem('iade', 'Tedarikçiden geri alındı',
    'Kendi çekinizi geri aldınız: tutarı tedarikçiye tekrar borcunuz olur.', Icons.undo);

List<_Islem> _yapilabilir(Map c) => switch (((c['tur'] as num?)?.toInt(), c['durum'])) {
      (1, 'portfoy') => const [_ciro, _tahsil, _karsiliksiz, _musteriyeIade],
      (1, 'ciro') => const [_geriGeldi],
      (2, 'odenecek') => const [_odendi, _geriAlindi],
      _ => const [],
    };

bool _acik(Map c) => const ['portfoy', 'ciro', 'odenecek'].contains(c['durum']);

void cekAc(BuildContext c, int ref) => Navigator.push(c, MaterialPageRoute(builder: (_) => CekDetayEkrani(ref: ref)));

/// Yeni çek: müşteri çeki girişi ya da kendi çekimizi verme. Kayıt yapılırsa true döner.
Future<bool?> yeniCekMenusu(BuildContext context, {Map<String, dynamic>? cari}) => showModalBottomSheet<bool>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.call_received, color: Colors.teal),
            title: const Text('Müşteri çeki girişi'),
            subtitle: const Text('Müşteriden alınan çek portföye girer'),
            onTap: () async {
              final r = await Navigator.push(c, MaterialPageRoute(builder: (_) => CekFormu(tur: 1, cari: cari)));
              if (c.mounted) Navigator.pop(c, r == true);
            },
          ),
          ListTile(
            leading: const Icon(Icons.call_made, color: Colors.deepOrange),
            title: const Text('Kendi çekimizi ver'),
            subtitle: const Text('Tedarikçiye verilen kendi çekiniz'),
            onTap: () async {
              final r = await Navigator.push(c, MaterialPageRoute(builder: (_) => CekFormu(tur: 2, cari: cari)));
              if (c.mounted) Navigator.pop(c, r == true);
            },
          ),
        ]),
      ),
    );

// ------------------------------------------------------------------ liste --
class CekListeEkrani extends StatefulWidget {
  const CekListeEkrani({super.key});
  @override
  State<CekListeEkrani> createState() => _CekListeEkraniState();
}

class _CekListeEkraniState extends State<CekListeEkrani> {
  int _surum = 0;

  static const _gruplar = {'portfoy': 'Portföy', 'verilen': 'Verilen', 'kapanan': 'Kapanan', '': 'Tümü'};

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _gruplar.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Çekler'),
          bottom: TabBar(tabs: [for (final g in _gruplar.values) Tab(text: g)]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () async {
            final r = await yeniCekMenusu(context);
            if (r == true) setState(() => _surum++);
          },
          icon: const Icon(Icons.add),
          label: const Text('Çek ekle'),
        ),
        body: TabBarView(children: [
          for (final g in _gruplar.keys)
            AramaliListe(
              key: ValueKey('$g-$_surum'),
              ipucu: 'Çek no, banka, cari ara',
              yukle: (ara, sayfa) async {
                final r = Map<String, dynamic>.from(await Api.get('/api/cek', {'grup': g, 'ara': ara}) as Map);
                return {...r, 'devami': false};
              },
              ozet: (r) => _Ozet(r, grup: g),
              satir: (c, k) => _CekSatiri(k, degisti: () => setState(() => _surum++)),
            ),
        ]),
      ),
    );
  }
}

class _Ozet extends StatelessWidget {
  final Map<String, dynamic> r;
  final String grup;
  const _Ozet(this.r, {required this.grup});

  @override
  Widget build(BuildContext context) {
    final o = (r['ozet'] as Map?) ?? {};
    final t = (r['toplam'] as Map?) ?? {};
    Widget kutu(String ad, dynamic v) => Expanded(
          child: Column(children: [
            Text(ad, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
            FittedBox(child: Text(para(v), style: const TextStyle(fontWeight: FontWeight.bold))),
          ]),
        );
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: grup == 'kapanan' || grup == ''
            ? Row(children: [kutu('${t['adet'] ?? 0} çek', t['tutar'])])
            : Row(children: [
                kutu('Portföyde', o['portfoy']),
                kutu('Ciro edilen', o['ciro']),
                kutu('Ödenecek (kendi)', o['odenecek']),
              ]),
      ),
    );
  }
}

class _CekSatiri extends StatelessWidget {
  final Map<String, dynamic> k;
  final VoidCallback degisti;
  const _CekSatiri(this.k, {required this.degisti});

  @override
  Widget build(BuildContext context) {
    final musteri = k['tur'] == 1;
    final vade = tarihOf(k['vade']);
    final bugun = DateTime.now();
    final gecti = _acik(k) && vade != null && vade.isBefore(DateTime(bugun.year, bugun.month, bugun.day));
    final kime = k['durum'] == 'ciro' ? '  →  ${metin(k['ciro_cari'])}' : '';
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: (musteri ? Colors.teal : Colors.deepOrange).withValues(alpha: 0.15),
        child: Icon(musteri ? Icons.call_received : Icons.call_made, color: musteri ? Colors.teal : Colors.deepOrange),
      ),
      title: Text('${metin(k['cari'])}$kime', maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text.rich(TextSpan(children: [
        TextSpan(
          text: 'Vade ${tarih(k['vade'])}',
          style: gecti ? TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w600) : null,
        ),
        TextSpan(text: [' ', metin(k['banka']), metin(k['cek_no'])].where((e) => e.trim().isNotEmpty).join('  •  ')),
      ])),
      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(para(k['tutar']), style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(metin(k['durum_ad']), style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
      ]),
      onTap: () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => CekDetayEkrani(ref: (k['ref'] as num).toInt())));
        degisti();
      },
    );
  }
}

// ------------------------------------------------------------------ yeni çek --
class CekFormu extends StatefulWidget {
  final int tur; // 1 müşteri çeki, 2 kendi çekimiz
  final Map<String, dynamic>? cari;
  const CekFormu({super.key, required this.tur, this.cari});
  @override
  State<CekFormu> createState() => _CekFormuState();
}

class _CekFormuState extends State<CekFormu> {
  Map<String, dynamic>? _cari;
  DateTime _tarih = DateTime.now();
  DateTime _vade = DateTime.now().add(const Duration(days: 30));
  final _cekNo = TextEditingController();
  final _banka = TextEditingController();
  final _kesideci = TextEditingController();
  final _tutar = TextEditingController();
  final _aciklama = TextEditingController();
  bool _kaydediliyor = false;

  bool get _musteri => widget.tur == 1;

  @override
  void initState() {
    super.initState();
    _cari = widget.cari;
  }

  @override
  void dispose() {
    for (final c in [_cekNo, _banka, _kesideci, _tutar, _aciklama]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _kaydet() async {
    final tutar = sayiCoz(_tutar.text);
    String? hata;
    if (_cari == null) hata = _musteri ? 'Çeki aldığınız cariyi seçin' : 'Çeki verdiğiniz cariyi seçin';
    if (tutar == null || tutar <= 0) hata ??= 'Tutar girin';
    if (hata != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hata)));
      return;
    }
    setState(() => _kaydediliyor = true);
    try {
      await Api.rpc('cek_ekle', {
        'p': {
          'tur': widget.tur,
          'cari_id': _cari!['ref'],
          'tarih': isoTarih(_tarih),
          'vade': isoTarih(_vade),
          'tutar': tutar,
          'cek_no': _cekNo.text.trim(),
          'banka': _banka.text.trim(),
          'kesideci': _musteri ? _kesideci.text.trim() : '',
          'aciklama': _aciklama.text.trim(),
        }
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Çek kaydedildi.')));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Kaydedilemedi: $e')));
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget alan(TextEditingController c, String etiket, IconData ikon, {TextInputType? klavye, TextStyle? stil}) =>
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: TextField(
            controller: c,
            keyboardType: klavye,
            style: stil,
            decoration: InputDecoration(labelText: etiket, border: const OutlineInputBorder(), prefixIcon: Icon(ikon)),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(_musteri ? 'Müşteri çeki girişi' : 'Kendi çekimizi ver')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(
          _musteri
              ? 'Çek portföye girer, müşterinin borcundan düşer.'
              : 'Çek tedarikçiye verilir, ona olan borcunuzdan düşer. Vadesinde "Ödendi" ile kasadan çıkarsınız.',
          style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13),
        ),
        const SizedBox(height: 12),
        SecimAlani(
          etiket: _musteri ? 'Çeki veren cari' : 'Çekin verildiği cari',
          deger: _cari == null ? null : '${metin(_cari!['kod'])}  ${metin(_cari!['ad'])}'.trim(),
          ikon: Icons.person,
          onTap: () async {
            final c = await cariSec(context, tur: _musteri ? 'alici' : 'satici', yeniTur: _musteri ? 1 : 2);
            if (c != null) setState(() => _cari = c);
          },
        ),
        alan(_tutar, 'Tutar (₺)', Icons.payments,
            klavye: const TextInputType.numberWithOptions(decimal: true),
            stil: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        SecimAlani(
          etiket: 'Vade',
          deger: tarih(_vade),
          ikon: Icons.event_available,
          onTap: () async {
            final t = await tarihSec(context, _vade);
            if (t != null) setState(() => _vade = t);
          },
        ),
        alan(_cekNo, 'Çek no', Icons.tag),
        alan(_banka, 'Banka / şube', Icons.account_balance),
        if (_musteri) alan(_kesideci, 'Keşideci (çeki yazan)', Icons.edit_note),
        const SizedBox(height: 12),
        SecimAlani(
          etiket: _musteri ? 'Alındığı tarih' : 'Verildiği tarih',
          deger: tarih(_tarih),
          ikon: Icons.event,
          onTap: () async {
            final t = await tarihSec(context, _tarih);
            if (t != null) setState(() => _tarih = t);
          },
        ),
        alan(_aciklama, 'Açıklama', Icons.notes),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _kaydediliyor ? null : _kaydet,
          icon: const Icon(Icons.save),
          label: const Text('Kaydet'),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ detay --
class CekDetayEkrani extends StatefulWidget {
  final int ref;
  const CekDetayEkrani({super.key, required this.ref});
  @override
  State<CekDetayEkrani> createState() => _CekDetayEkraniState();
}

class _CekDetayEkraniState extends State<CekDetayEkrani> {
  int _surum = 0;

  Future<void> _islem(Map<String, dynamic> c, _Islem i) async {
    final r = await Navigator.push(context, MaterialPageRoute(builder: (_) => _CekIslemFormu(cek: c, islem: i)));
    if (r == true) setState(() => _surum++);
  }

  Future<void> _geriAl(Map<String, dynamic> c) async {
    final hl = (c['hareketler'] as List?) ?? const [];
    final sonuncu = hl.length <= 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(sonuncu ? 'Çek kaydı silinsin mi?' : 'Son işlem geri alınsın mı?'),
        content: Text(sonuncu
            ? 'Çek ve cari hesaptaki karşılığı silinir.'
            : '"${metin((hl.last as Map)['islem_ad'])}" işlemi, cari ve kasa karşılıklarıyla birlikte geri alınır.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(sonuncu ? 'Sil' : 'Geri al')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await Api.rpc('cek_geri_al', {'p_id': widget.ref});
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(sonuncu ? 'Çek silindi.' : 'Son işlem geri alındı.')));
      if (sonuncu) {
        Navigator.pop(context, true);
      } else {
        setState(() => _surum++);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Yapılamadı: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Çek')),
      body: VeriYukleyici<dynamic>(
        key: ValueKey(_surum),
        yukle: () => Api.get('/api/cek/${widget.ref}'),
        olustur: (c, v, yenile) {
          final k = Map<String, dynamic>.from(v as Map);
          final islemler = _yapilabilir(k);
          final hl = ((k['hareketler'] as List?) ?? const []).cast<Map>();
          return RefreshIndicator(
            onRefresh: yenile,
            child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
              Card(
                margin: const EdgeInsets.all(12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(metin(k['tur_ad']), style: Theme.of(c).textTheme.titleMedium)),
                      Chip(label: Text(metin(k['durum_ad']))),
                    ]),
                    Text(para(k['tutar']), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    BilgiSatiri('Vade', tarih(k['vade']), kalin: true),
                    BilgiSatiri(k['tur'] == 1 ? 'Alındığı cari' : 'Verildiği cari', metin(k['cari'])),
                    BilgiSatiri('Ciro edilen', metin(k['ciro_cari'])),
                    BilgiSatiri('Çek no', metin(k['cek_no'])),
                    BilgiSatiri('Banka / şube', metin(k['banka'])),
                    BilgiSatiri('Keşideci', metin(k['kesideci'])),
                    BilgiSatiri('Portföy no', metin(k['no'])),
                    BilgiSatiri('Açıklama', metin(k['aciklama'])),
                  ]),
                ),
              ),
              if (k['cari_ref'] != null)
                ListTile(
                  leading: const Icon(Icons.person),
                  title: Text(metin(k['cari'])),
                  subtitle: const Text('Cari hesabı aç'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => cariAc(c, (k['cari_ref'] as num).toInt(), metin(k['cari'])),
                ),
              if (islemler.isNotEmpty) ...[
                const Baslik('İşlem yap'),
                for (final i in islemler)
                  ListTile(
                    leading: Icon(i.ikon),
                    title: Text(i.ad),
                    subtitle: Text(i.aciklama),
                    onTap: () => _islem(k, i),
                  ),
              ],
              const Baslik('Hareketler'),
              for (final h in hl)
                ListTile(
                  dense: true,
                  title: Text(metin(h['islem_ad'])),
                  subtitle: Text([tarih(h['tarih']), metin(h['cari']), metin(h['kasa']), metin(h['aciklama'])]
                      .where((e) => e.isNotEmpty)
                      .join('  •  ')),
                ),
              if (hl.isNotEmpty && Yetki.izin('kasa_sil'))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                    onPressed: () => _geriAl(k),
                    icon: Icon(hl.length <= 1 ? Icons.delete_outline : Icons.undo),
                    label: Text(hl.length <= 1 ? 'Çek kaydını sil' : 'Son işlemi geri al'),
                  ),
                ),
            ]),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------ çek işlemi --
class _CekIslemFormu extends StatefulWidget {
  final Map<String, dynamic> cek;
  final _Islem islem;
  const _CekIslemFormu({required this.cek, required this.islem});
  @override
  State<_CekIslemFormu> createState() => _CekIslemFormuState();
}

class _CekIslemFormuState extends State<_CekIslemFormu> {
  DateTime _tarih = DateTime.now();
  Map<String, dynamic>? _cari;
  int? _kasaId;
  List<Map<String, dynamic>> _kasalar = [];
  final _aciklama = TextEditingController();
  bool _kaydediliyor = false;

  @override
  void initState() {
    super.initState();
    if (widget.islem.kasaGerekli) _kasalariYukle();
  }

  @override
  void dispose() {
    _aciklama.dispose();
    super.dispose();
  }

  Future<void> _kasalariYukle([int? sec]) async {
    try {
      final r = await Api.get('/api/kasa');
      if (!mounted) return;
      setState(() {
        _kasalar = ((r as Map)['kayitlar'] as List).cast<Map<String, dynamic>>();
        if (sec != null && _kasalar.any((k) => k['ref'] == sec)) _kasaId = sec;
        _kasaId ??= _kasalar.isEmpty ? null : (_kasalar.first['ref'] as num).toInt();
      });
    } catch (_) {}
  }

  Future<void> _kaydet() async {
    final i = widget.islem;
    String? hata;
    if (i.cariGerekli && _cari == null) hata = 'Çekin verileceği cariyi seçin';
    if (i.kasaGerekli && _kasaId == null) hata = 'Kasa seçin ya da yanındaki + ile yeni kasa ekleyin';
    if (hata != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hata)));
      return;
    }
    setState(() => _kaydediliyor = true);
    try {
      await Api.rpc('cek_islem', {
        'p': {
          'cek_id': widget.cek['ref'],
          'islem': i.kod,
          'tarih': isoTarih(_tarih),
          'cari_id': i.cariGerekli ? _cari!['ref'] : null,
          'kasa_id': i.kasaGerekli ? _kasaId : null,
          'aciklama': _aciklama.text.trim(),
        }
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Kaydedildi.')));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Kaydedilemedi: $e')));
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.islem;
    final k = widget.cek;
    return Scaffold(
      appBar: AppBar(title: Text(i.ad)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${metin(k['cari'])}  •  ${para(k['tutar'])}  •  vade ${tarih(k['vade'])}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(i.aciklama, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
        if (i.cariGerekli) ...[
          const SizedBox(height: 16),
          SecimAlani(
            etiket: 'Ciro edilecek cari',
            deger: _cari == null ? null : '${metin(_cari!['kod'])}  ${metin(_cari!['ad'])}'.trim(),
            ikon: Icons.person,
            onTap: () async {
              final c = await cariSec(context, tur: 'satici', yeniTur: 2);
              if (c != null) setState(() => _cari = c);
            },
          ),
        ],
        if (i.kasaGerekli) ...[
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                value: _kasalar.any((x) => x['ref'] == _kasaId) ? _kasaId : null,
                isExpanded: true,
                decoration: InputDecoration(
                    labelText: 'Kasa',
                    hintText: _kasalar.isEmpty ? 'Kasa yok, + ile ekleyin' : null,
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.point_of_sale)),
                items: [
                  for (final x in _kasalar)
                    DropdownMenuItem(value: (x['ref'] as num).toInt(), child: Text('${x['kod']}  ${metin(x['ad'])}')),
                ],
                onChanged: (v) => setState(() => _kasaId = v),
              ),
            ),
            const SizedBox(width: 4),
            IconButton.filledTonal(
              tooltip: 'Yeni kasa',
              onPressed: () async {
                final id = await yeniKasaEkle(context);
                if (id != null) await _kasalariYukle(id);
              },
              icon: const Icon(Icons.add),
            ),
          ]),
        ],
        const SizedBox(height: 16),
        SecimAlani(
          etiket: 'Tarih',
          deger: tarih(_tarih),
          ikon: Icons.event,
          onTap: () async {
            final t = await tarihSec(context, _tarih);
            if (t != null) setState(() => _tarih = t);
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _aciklama,
          decoration: const InputDecoration(labelText: 'Açıklama', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _kaydediliyor ? null : _kaydet,
          icon: const Icon(Icons.check),
          label: const Text('Kaydet'),
        ),
      ]),
    );
  }
}
