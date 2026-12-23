import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/yetki.dart';
import '../core/bicim.dart';
import '../core/yedek_dosyasi.dart';

/// Dosyayı kaydetme / seçme. Testlerde gerçek dosya penceresi yerine başka işlev konur.
class YedekDosyaIslemleri {
  static Future<void> Function(String ad, Uint8List bayt) kaydet = (ad, bayt) async {
    // Web'de dosyayı tarayıcının "İndirilenler" klasörüne indirir.
    await FilePicker.platform.saveFile(fileName: ad, bytes: bayt, type: FileType.custom, allowedExtensions: [yedekUzantisi]);
  };
  static Future<(String, Uint8List)?> Function() sec = () async {
    final r = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
    final f = r?.files.single;
    if (f?.bytes == null) return null;
    return (f!.name, f.bytes!);
  };
  static int sifreTuru = varsayilanTur;
}

/// Son yerel yedeğin zamanı (veritabanında tutulur, bütün cihazlarda aynı görünür).
Future<DateTime?> sonYerelYedek() async {
  final r = await Api.rpc('yedek_durum');
  final t = r is Map ? r['son_yerel_yedek'] : null;
  return t == null ? null : DateTime.tryParse('$t')?.toLocal();
}

/// Son otomatik gece yedeğinin zamanı. GitHub'daki "Gece yedeği" işi her başarılı yedekten sonra yazar.
Future<DateTime?> sonGeceYedegi() async {
  final r = await Api.rpc('yedek_durum');
  final t = r is Map ? r['son_gece_yedek'] : null;
  return t == null ? null : DateTime.tryParse('$t')?.toLocal();
}

/// Ayarlar ve yedek ekranındaki "Otomatik gece yedeği" satırı: son yedeğin günü ve saati.
class GeceYedegiSatiri extends StatefulWidget {
  const GeceYedegiSatiri({super.key});
  @override
  State<GeceYedegiSatiri> createState() => _GeceYedegiSatiriState();
}

class _GeceYedegiSatiriState extends State<GeceYedegiSatiri> {
  late final Future<DateTime?> _son = sonGeceYedegi();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DateTime?>(
      future: _son,
      builder: (context, d) {
        final t = d.data;
        // Gece yedeği her gece alınır; 30 saatten eskiyse son gece alınmamış demektir.
        final eski = t == null || DateTime.now().difference(t) > const Duration(hours: 30);
        final String alt;
        if (d.connectionState != ConnectionState.done) {
          alt = 'Okunuyor…';
        } else if (d.hasError) {
          alt = 'Okunamadı: ${d.error}';
        } else if (t == null) {
          alt = 'Henüz kayıt yok';
        } else {
          alt = 'Son yedek: ${tarih(t)} ${saat(t)} (${kacGunOnce(t)})'
              '${eski ? ' • Son gece yedek alınmamış görünüyor' : ''}';
        }
        final hazir = d.connectionState == ConnectionState.done && !d.hasError;
        return ListTile(
          leading: Icon(hazir && !eski ? Icons.cloud_done : Icons.cloud_off,
              color: hazir && !eski ? Colors.green : (hazir ? Colors.orange : null)),
          title: const Text('Otomatik gece yedeği'),
          subtitle: Text(alt),
        );
      },
    );
  }
}

String kacGunOnce(DateTime t) {
  final bugun = DateTime.now();
  final g = DateTime(bugun.year, bugun.month, bugun.day).difference(DateTime(t.year, t.month, t.day)).inDays;
  return g <= 0 ? 'bugün' : (g == 1 ? 'dün' : '$g gün önce');
}

class YedekEkrani extends StatefulWidget {
  const YedekEkrani({super.key});
  @override
  State<YedekEkrani> createState() => _YedekEkraniState();
}

class _YedekEkraniState extends State<YedekEkrani> {
  DateTime? _son;
  bool _sonOkundu = false;
  String? _durumHatasi;
  String? _bekle; // sürmekte olan işin açıklaması
  String? _sonuc;
  bool _sonucHata = false;

  @override
  void initState() {
    super.initState();
    _durumYukle();
  }

  Future<void> _durumYukle() async {
    try {
      final t = await sonYerelYedek();
      if (mounted) {
        setState(() {
          _son = t;
          _sonOkundu = true;
          _durumHatasi = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _sonOkundu = true;
          _durumHatasi = '$e';
        });
      }
    }
  }

  void _bitir(String mesaj, {bool hata = false}) {
    if (!mounted) return;
    setState(() {
      _bekle = null;
      _sonuc = mesaj;
      _sonucHata = hata;
    });
  }

  Future<void> _indir() async {
    final s = await showDialog<(String, String)>(context: context, builder: (_) => const _IndirmeSifreleri());
    if (s == null) return;
    setState(() {
      _sonuc = null;
      _bekle = 'Şifre denetleniyor…';
    });
    try {
      await Bulut.sifreDogrula(s.$1);
      setState(() => _bekle = 'Veriler alınıyor…');
      final veri = Map<String, dynamic>.from(await Api.rpc('yedek_al') as Map);
      setState(() => _bekle = 'Dosya şifreleniyor…');
      final bayt = await yedekSifrele(veri, s.$2, tur: YedekDosyaIslemleri.sifreTuru);
      final ad = yedekDosyaAdi(DateTime.now());
      await YedekDosyaIslemleri.kaydet(ad, bayt);
      await Api.rpc('yedek_indirildi');
      await _durumYukle();
      _bitir('Yedek indirildi: $ad\n${yedekOzeti(veri)}.\n'
          'Dosyayı tarayıcının İndirilenler klasöründe bulursunuz; dilerseniz bir USB belleğe de kopyalayın.');
    } catch (e) {
      _bitir('Yedek alınamadı: $e', hata: true);
    }
  }

  Future<void> _geriYukle() async {
    setState(() => _sonuc = null);
    final dosya = await YedekDosyaIslemleri.sec();
    if (dosya == null || !mounted) return;
    DateTime? alinma;
    try {
      alinma = yedekDosyaTarihi(dosya.$2);
    } catch (e) {
      _bitir('$e', hata: true);
      return;
    }
    final sifre = await showDialog<String>(
      context: context,
      builder: (_) => _TekSifre(
        baslik: 'Yedek dosyasının şifresi',
        aciklama: '${dosya.$1}${alinma == null ? '' : '\nAlınma: ${tarih(alinma)} ${saat(alinma)}'}',
        etiket: 'Dosya şifresi',
        dugme: 'Aç',
      ),
    );
    if (sifre == null || !mounted) return;
    setState(() => _bekle = 'Dosya açılıyor…');
    Map<String, dynamic> veri;
    try {
      veri = await yedekCoz(dosya.$2, sifre);
    } catch (e) {
      _bitir('$e', hata: true);
      return;
    }
    setState(() => _bekle = null);
    if (!mounted) return;
    final t = DateTime.tryParse('${veri['tarih'] ?? ''}')?.toLocal();
    final site = await showDialog<String>(
      context: context,
      builder: (_) => _GeriYuklemeOnayi(tarihMetni: t == null ? '' : '${tarih(t)} ${saat(t)}', ozet: yedekOzeti(veri)),
    );
    if (site == null || !mounted) return;
    setState(() => _bekle = 'Şifre denetleniyor…');
    try {
      await Bulut.sifreDogrula(site);
      // Yanlış dosya seçilirse geri dönülebilsin diye önce şimdiki veriler aynı şifreyle indirilir.
      setState(() => _bekle = 'Şimdiki veriler yedekleniyor…');
      final simdiki = Map<String, dynamic>.from(await Api.rpc('yedek_al') as Map);
      final onceki = 'geri-yukleme-oncesi-${yedekDosyaAdi(DateTime.now()).replaceFirst('midyatziv-yedek-', '')}';
      await YedekDosyaIslemleri.kaydet(onceki, await yedekSifrele(simdiki, sifre, tur: YedekDosyaIslemleri.sifreTuru));
      setState(() => _bekle = 'Geri yükleniyor…');
      await Api.rpc('yedek_geri_yukle', {'p': veri});
      _bitir('Geri yükleme tamamlandı. Veriler ${t == null ? 'yedekteki' : '${tarih(t)} ${saat(t)} tarihindeki'} '
          'haline döndü: ${yedekOzeti(veri)}.\n'
          'Geri yüklemeden önceki veriler "$onceki" dosyasına aynı dosya şifresiyle indirildi.');
    } catch (e) {
      _bitir('Geri yüklenemedi: $e\nSitedeki veriler değişmedi.', hata: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mesgul = _bekle != null;
    final gecikti = _son == null || DateTime.now().difference(_son!).inDays >= 7;
    return Scaffold(
      appBar: AppBar(title: const Text('Bilgisayara yedek')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: ListTile(
            leading: Icon(Icons.history, color: _sonOkundu && gecikti ? Colors.orange.shade800 : Colors.green.shade800),
            title: Text(!_sonOkundu
                ? 'Son yerel yedek: …'
                : _durumHatasi != null
                    ? 'Son yerel yedek bilinmiyor'
                    : _son == null
                        ? 'Henüz bilgisayara yedek alınmadı'
                        : 'Son yerel yedek: ${kacGunOnce(_son!)}'),
            subtitle: Text(_durumHatasi ??
                (_son == null
                    ? 'Haftada bir yedek almanızı öneririm.'
                    : '${tarih(_son)} ${saat(_son!)}${gecikti ? ' • 7 günü geçti, yeni yedek almanızı öneririm.' : ''}')),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Yedek dosyası bütün ürün, cari, fatura, kasa ve stok kayıtlarını içerir ve sizin belirlediğiniz '
          'şifreyle kilitlenir. Şifre olmadan dosya açılamaz; şifreyi unutursanız dosya da kullanılamaz. '
          'Her gece alınan otomatik yedek bundan ayrı olarak devam eder.',
        ),
        const SizedBox(height: 8),
        const Card(child: GeceYedegiSatiri()),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: mesgul ? null : _indir,
          icon: const Icon(Icons.download),
          label: const Text('Yedeği bilgisayara indir'),
        ),
        // Geri yükleme bütün verileri değiştirir; yalnızca yönetici yapar.
        if (Yetki.yonetici) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: mesgul ? null : _geriYukle,
            icon: const Icon(Icons.restore),
            label: const Text('Yedekten geri yükle'),
          ),
        ],
        if (_bekle != null) ...[
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 10),
            Text(_bekle!),
          ]),
        ],
        if (_sonuc != null) ...[
          const SizedBox(height: 16),
          Card(
            color: _sonucHata ? Colors.red.shade50 : Colors.green.shade50,
            child: Padding(padding: const EdgeInsets.all(12), child: Text(_sonuc!)),
          ),
        ],
      ]),
    );
  }
}

class _IndirmeSifreleri extends StatefulWidget {
  const _IndirmeSifreleri();
  @override
  State<_IndirmeSifreleri> createState() => _IndirmeSifreleriState();
}

class _IndirmeSifreleriState extends State<_IndirmeSifreleri> {
  final _site = TextEditingController();
  final _dosya = TextEditingController();
  final _tekrar = TextEditingController();
  String? _hata;

  @override
  void dispose() {
    for (final c in [_site, _dosya, _tekrar]) {
      c.dispose();
    }
    super.dispose();
  }

  void _tamam() {
    final h = _site.text.isEmpty
        ? 'Site şifrenizi girin.'
        : _dosya.text.length < 8
            ? 'Dosya şifresi en az 8 karakter olmalı.'
            : _dosya.text != _tekrar.text
                ? 'Dosya şifreleri aynı değil.'
                : null;
    if (h != null) {
      setState(() => _hata = h);
      return;
    }
    Navigator.pop(context, (_site.text, _dosya.text));
  }

  Widget _alan(TextEditingController c, String etiket) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
          controller: c,
          obscureText: true,
          decoration: InputDecoration(labelText: etiket, border: const OutlineInputBorder(), isDense: true),
          onSubmitted: (_) => _tamam(),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Yedeği indir'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Önce siteye girdiğiniz şifre, sonra bu yedek dosyası için yeni bir şifre. '
                'Dosya şifresini unutmayacağınız bir yere not edin.'),
            _alan(_site, 'Site şifreniz'),
            _alan(_dosya, 'Dosya şifresi (en az 8 karakter)'),
            _alan(_tekrar, 'Dosya şifresi (tekrar)'),
            if (_hata != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_hata!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: _tamam, child: const Text('İndir')),
        ],
      );
}

class _TekSifre extends StatefulWidget {
  final String baslik, aciklama, etiket, dugme;
  const _TekSifre({required this.baslik, required this.aciklama, required this.etiket, required this.dugme});
  @override
  State<_TekSifre> createState() => _TekSifreState();
}

class _TekSifreState extends State<_TekSifre> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.baslik),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.aciklama),
          const SizedBox(height: 10),
          TextField(
            controller: _c,
            obscureText: true,
            autofocus: true,
            decoration: InputDecoration(labelText: widget.etiket, border: const OutlineInputBorder(), isDense: true),
            onSubmitted: (v) => v.isEmpty ? null : Navigator.pop(context, v),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(
              onPressed: () => _c.text.isEmpty ? null : Navigator.pop(context, _c.text), child: Text(widget.dugme)),
        ],
      );
}

class _GeriYuklemeOnayi extends StatefulWidget {
  final String tarihMetni, ozet;
  const _GeriYuklemeOnayi({required this.tarihMetni, required this.ozet});
  @override
  State<_GeriYuklemeOnayi> createState() => _GeriYuklemeOnayiState();
}

class _GeriYuklemeOnayiState extends State<_GeriYuklemeOnayi> {
  final _site = TextEditingController();
  bool _anladim = false;
  @override
  void dispose() {
    _site.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hazir = _anladim && _site.text.isNotEmpty;
    return AlertDialog(
      title: const Text('Yedek geri yüklensin mi?'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.tarihMetni.isNotEmpty) Text('Yedek tarihi: ${widget.tarihMetni}', style: const TextStyle(fontWeight: FontWeight.w600)),
          Text('İçinde: ${widget.ozet}'),
          const SizedBox(height: 10),
          Text('Sitedeki bütün veriler bu yedektekilerle değiştirilir. Yedekten sonra girdiğiniz kayıtlar silinir. '
              'Önce şimdiki veriler aynı şifreyle ayrı bir dosyaya indirilir.',
              style: TextStyle(color: Colors.red.shade800)),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _anladim,
            onChanged: (v) => setState(() => _anladim = v ?? false),
            title: const Text('Anladım, geri yüklensin'),
          ),
          TextField(
            controller: _site,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Site şifreniz', border: OutlineInputBorder(), isDense: true),
            onChanged: (_) => setState(() {}),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
          onPressed: hazir ? () => Navigator.pop(context, _site.text) : null,
          child: const Text('Geri yükle'),
        ),
      ],
    );
  }
}
