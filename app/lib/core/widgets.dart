import 'dart:async';

import 'package:flutter/material.dart';

import 'bicim.dart';

/// Hata gösterimi + tekrar dene düğmesi.
class HataKutusu extends StatelessWidget {
  final Object hata;
  final VoidCallback? tekrar;
  const HataKutusu({super.key, required this.hata, this.tekrar});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.cloud_off, size: 48, color: Theme.of(context).colorScheme.error),
          const SizedBox(height: 12),
          Text(hata.toString(), textAlign: TextAlign.center),
          if (tekrar != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: tekrar, icon: const Icon(Icons.refresh), label: const Text('Tekrar dene')),
          ],
        ]),
      ),
    );
  }
}

class BosDurum extends StatelessWidget {
  final String mesaj;
  const BosDurum(this.mesaj, {super.key});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(mesaj, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
        ),
      );
}

/// Tek seferlik veri yükleyen ekran gövdesi.
class VeriYukleyici<T> extends StatefulWidget {
  final Future<T> Function() yukle;
  final Widget Function(BuildContext, T, Future<void> Function() yenile) olustur;
  const VeriYukleyici({super.key, required this.yukle, required this.olustur});

  @override
  State<VeriYukleyici<T>> createState() => _VeriYukleyiciState<T>();
}

class _VeriYukleyiciState<T> extends State<VeriYukleyici<T>> {
  late Future<T> _f;

  @override
  void initState() {
    super.initState();
    _f = widget.yukle();
  }

  @override
  void didUpdateWidget(covariant VeriYukleyici<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.key != widget.key) _f = widget.yukle();
  }

  Future<void> _yenile() async {
    final f = widget.yukle();
    setState(() => _f = f);
    try {
      await f;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _f,
      builder: (c, s) {
        if (s.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (s.hasError) return HataKutusu(hata: s.error!, tekrar: _yenile);
        return widget.olustur(c, s.data as T, _yenile);
      },
    );
  }
}

/// Arama kutulu, sayfalı (kaydırdıkça yükleyen) liste.
/// [yukle] {"kayitlar": [...], "devami": bool} döndürmelidir.
class AramaliListe extends StatefulWidget {
  final Future<Map<String, dynamic>> Function(String ara, int sayfa) yukle;
  final Widget Function(BuildContext, Map<String, dynamic>) satir;
  final String ipucu;
  final Widget? ustBilgi;
  final Widget Function(Map<String, dynamic> ilkSayfa)? ozet;
  final bool aramaVar;
  /// Arama kutusuna yazılan her değişiklik (ör. "yeni ekle" düğmesi aranan adla açılsın diye).
  final ValueChanged<String>? araDegisti;
  const AramaliListe({
    super.key,
    required this.yukle,
    required this.satir,
    this.ipucu = 'Ara...',
    this.ustBilgi,
    this.ozet,
    this.aramaVar = true,
    this.araDegisti,
  });

  @override
  State<AramaliListe> createState() => _AramaliListeState();
}

class _AramaliListeState extends State<AramaliListe> {
  final _kayitlar = <Map<String, dynamic>>[];
  final _kaydir = ScrollController();
  Map<String, dynamic>? _ilk;
  String _ara = '';
  int _sayfa = 0;
  bool _devami = true;
  bool _yukleniyor = false;
  Object? _hata;
  Timer? _gecikme;
  int _nesil = 0;

  @override
  void initState() {
    super.initState();
    _kaydir.addListener(() {
      if (_kaydir.position.pixels > _kaydir.position.maxScrollExtent - 300) _devamYukle();
    });
    _bastan();
  }

  @override
  void didUpdateWidget(covariant AramaliListe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.key != widget.key) _bastan();
  }

  @override
  void dispose() {
    _gecikme?.cancel();
    _kaydir.dispose();
    super.dispose();
  }

  Future<void> _bastan() async {
    _nesil++;
    setState(() {
      _kayitlar.clear();
      _sayfa = 0;
      _devami = true;
      _hata = null;
      _ilk = null;
      _yukleniyor = false;
    });
    await _devamYukle();
  }

  Future<void> _devamYukle() async {
    if (_yukleniyor || !_devami) return;
    final nesil = _nesil;
    setState(() => _yukleniyor = true);
    try {
      final r = await widget.yukle(_ara, _sayfa);
      if (!mounted || nesil != _nesil) return;
      setState(() {
        _ilk ??= r;
        _kayitlar.addAll((r['kayitlar'] as List).cast<Map<String, dynamic>>());
        _devami = r['devami'] == true;
        _sayfa++;
        _yukleniyor = false;
      });
    } catch (e) {
      if (!mounted || nesil != _nesil) return;
      setState(() {
        _hata = e;
        _yukleniyor = false;
      });
    }
  }

  void _aramaDegisti(String s) {
    widget.araDegisti?.call(s.trim());
    _gecikme?.cancel();
    _gecikme = Timer(const Duration(milliseconds: 450), () {
      _ara = s.trim();
      _bastan();
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget govde;
    if (_hata != null && _kayitlar.isEmpty) {
      govde = HataKutusu(hata: _hata!, tekrar: _bastan);
    } else if (_kayitlar.isEmpty && _yukleniyor) {
      govde = const Center(child: CircularProgressIndicator());
    } else if (_kayitlar.isEmpty) {
      govde = RefreshIndicator(
        onRefresh: _bastan,
        child: ListView(children: const [SizedBox(height: 80), BosDurum('Kayıt bulunamadı')]),
      );
    } else {
      govde = RefreshIndicator(
        onRefresh: _bastan,
        child: ListView.separated(
          controller: _kaydir,
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: _kayitlar.length + (_devami ? 1 : 0),
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (c, i) {
            if (i >= _kayitlar.length) {
              if (_hata != null) {
                return TextButton(onPressed: () {
                  setState(() => _hata = null);
                  _devamYukle();
                }, child: const Text('Yüklenemedi, tekrar dene'));
              }
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            return widget.satir(c, _kayitlar[i]);
          },
        ),
      );
    }
    return Column(children: [
      if (widget.aramaVar)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: TextField(
            decoration: InputDecoration(
              hintText: widget.ipucu,
              prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            textInputAction: TextInputAction.search,
            onChanged: _aramaDegisti,
            onSubmitted: (s) {
              _gecikme?.cancel();
              _ara = s.trim();
              _bastan();
            },
          ),
        ),
      if (widget.ustBilgi != null) widget.ustBilgi!,
      if (widget.ozet != null && _ilk != null) widget.ozet!(_ilk!),
      Expanded(child: govde),
    ]);
  }
}

/// "Etiket: değer" satırı.
class BilgiSatiri extends StatelessWidget {
  final String etiket;
  final String deger;
  final bool kalin;
  const BilgiSatiri(this.etiket, this.deger, {super.key, this.kalin = false});

  @override
  Widget build(BuildContext context) {
    if (deger.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 130, child: Text(etiket, style: TextStyle(color: Theme.of(context).hintColor))),
        Expanded(
          child: SelectableText(deger,
              style: kalin ? const TextStyle(fontWeight: FontWeight.bold) : null),
        ),
      ]),
    );
  }
}

class Baslik extends StatelessWidget {
  final String metin;
  const Baslik(this.metin, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
        child: Text(metin, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
      );
}

/// Tarih aralığı seçici çipi.
class TarihAraligi extends StatelessWidget {
  final DateTimeRange aralik;
  final ValueChanged<DateTimeRange> degisti;
  const TarihAraligi({super.key, required this.aralik, required this.degisti});

  @override
  Widget build(BuildContext context) {
    final simdi = DateTime.now();
    final bugun = DateTime(simdi.year, simdi.month, simdi.day);
    Widget hazir(String ad, DateTime bas, [DateTime? bit]) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ChoiceChip(
            label: Text(ad),
            selected: aralik.start == bas && aralik.end == (bit ?? bugun),
            onSelected: (_) => degisti(DateTimeRange(start: bas, end: bit ?? bugun)),
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(children: [
        ActionChip(
          avatar: const Icon(Icons.date_range, size: 18),
          label: Text('${tarih(aralik.start)} - ${tarih(aralik.end)}'),
          onPressed: () async {
            final r = await showDateRangePicker(
              context: context,
              firstDate: DateTime(2000),
              lastDate: DateTime(simdi.year + 1, 12, 31),
              initialDateRange: aralik,
            );
            if (r != null) degisti(r);
          },
        ),
        const SizedBox(width: 6),
        hazir('Bugün', bugun),
        hazir('Bu hafta', bugun.subtract(Duration(days: bugun.weekday - 1))),
        hazir('Bu ay', DateTime(bugun.year, bugun.month, 1)),
        hazir('Bu yıl', DateTime(bugun.year, 1, 1)),
      ]),
    );
  }
}

/// Tutarı renkli gösterir (pozitif yeşil, negatif kırmızı).
class TutarYazi extends StatelessWidget {
  final dynamic tutar;
  final bool renkli;
  final TextStyle? stil;
  const TutarYazi(this.tutar, {super.key, this.renkli = true, this.stil});

  @override
  Widget build(BuildContext context) {
    final t = sayiOf(tutar);
    Color? renk;
    if (renkli && t > 0.004) renk = Colors.green.shade700;
    if (renkli && t < -0.004) renk = Colors.red.shade700;
    return Text(para(t), style: (stil ?? const TextStyle(fontWeight: FontWeight.w600)).copyWith(color: renk));
  }
}
