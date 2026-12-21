import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/yetki.dart';
import 'kart_formlari.dart' show yeniKasaEkle;
import 'secici.dart';

const kasaIslemleri = <String, String>{
  'tahsilat': 'Tahsilat (cariden)',
  'odeme': 'Ödeme (cariye)',
  'masraf': 'Masraf / gider',
  'gelir': 'Diğer gelir',
};

/// Kasa işlemi: tahsilat, ödeme, masraf, gelir. [islem] verilirse düzenlenir.
class KasaFormu extends StatefulWidget {
  final Map<String, dynamic>? islem; // kasa detayındaki satır
  final int? kasaId;
  final String tur;
  final Map<String, dynamic>? cari;
  const KasaFormu({super.key, this.islem, this.kasaId, this.tur = 'tahsilat', this.cari});

  @override
  State<KasaFormu> createState() => _KasaFormuState();
}

class _KasaFormuState extends State<KasaFormu> {
  late String _tur;
  late DateTime _tarih;
  Map<String, dynamic>? _cari;
  int? _kasaId;
  List<Map<String, dynamic>> _kasalar = [];
  final _tutar = TextEditingController();
  final _aciklama = TextEditingController();
  bool _kaydediliyor = false;

  bool get _cariGerekli => _tur == 'tahsilat' || _tur == 'odeme';

  @override
  void initState() {
    super.initState();
    final i = widget.islem;
    _tur = i?['tur'] ?? widget.tur;
    _tarih = tarihOf(i?['tarih']) ?? DateTime.now();
    _kasaId = widget.kasaId;
    _cari = widget.cari ?? (i?['cari_id'] != null ? {'ref': i!['cari_id'], 'ad': i['unvan'], 'kod': ''} : null);
    if (i != null) {
      _tutar.text = sayiYaz(sayiOf(i['giris']) > 0 ? i['giris'] : i['cikis']);
      _aciklama.text = metin(i['aciklama']);
    }
    _kasalariYukle();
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

  Future<void> _kasaEkle() async {
    final id = await yeniKasaEkle(context);
    if (id != null) await _kasalariYukle(id);
  }

  @override
  void dispose() {
    _tutar.dispose();
    _aciklama.dispose();
    super.dispose();
  }

  Future<void> _sil() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Kasa işlemi silinsin mi?'),
        content: const Text('Cari hesaptaki karşılığı da silinir.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _kaydediliyor = true);
    try {
      await Api.rpc('kasa_islem_sil', {'p_id': widget.islem!['id']});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Silindi.')));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Silinemedi: $e')));
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  Future<void> _kaydet() async {
    final tutar = sayiCoz(_tutar.text);
    String? hata;
    if (_kasaId == null) hata = 'Kasa seçin ya da yanındaki + ile yeni kasa ekleyin';
    if (_cariGerekli && _cari == null) hata ??= 'Cari hesap seçin';
    if (tutar == null || tutar <= 0) hata ??= 'Tutar girin';
    if (hata != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hata)));
      return;
    }
    setState(() => _kaydediliyor = true);
    try {
      await Api.rpc('kasa_islem_kaydet', {
        'p': {
          'id': widget.islem?['id'],
          'kasa_id': _kasaId,
          'tur': _tur,
          'tarih': isoTarih(_tarih),
          'tutar': tutar,
          'cari_id': _cariGerekli ? _cari!['ref'] : null,
          'aciklama': _aciklama.text.trim(),
        }
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Kaydedildi.')));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Kaydedilemedi: $e')));
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.islem == null ? 'Kasa işlemi' : 'Kasa işlemi ${metin(widget.islem!['fisno'])}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in kasaIslemleri.entries)
            ChoiceChip(label: Text(e.value), selected: _tur == e.key, onSelected: (_) => setState(() => _tur = e.key)),
        ]),
        const SizedBox(height: 6),
        Text(
          switch (_tur) {
            'tahsilat' => 'Kasaya giriş, cari hesaba alacak kaydı.',
            'odeme' => 'Kasadan çıkış, cari hesaba borç kaydı.',
            'masraf' => 'Kasadan çıkış (kira, elektrik, yakıt...).',
            _ => 'Kasaya giriş (cari dışı).',
          },
          style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<int>(
              value: _kasalar.any((k) => k['ref'] == _kasaId) ? _kasaId : null,
              isExpanded: true,
              decoration: InputDecoration(
                  labelText: 'Kasa',
                  hintText: _kasalar.isEmpty ? 'Kasa yok, + ile ekleyin' : null,
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.point_of_sale)),
              items: [
                for (final k in _kasalar)
                  DropdownMenuItem(value: (k['ref'] as num).toInt(), child: Text('${k['kod']}  ${metin(k['ad'])}')),
              ],
              onChanged: (v) => setState(() => _kasaId = v),
            ),
          ),
          const SizedBox(width: 4),
          IconButton.filledTonal(tooltip: 'Yeni kasa', onPressed: _kasaEkle, icon: const Icon(Icons.add)),
        ]),
        if (_cariGerekli) ...[
          const SizedBox(height: 12),
          SecimAlani(
            etiket: 'Cari hesap',
            deger: _cari == null ? null : '${metin(_cari!['kod'])}  ${metin(_cari!['ad'])}'.trim(),
            ikon: Icons.person,
            onTap: () async {
              final c = await cariSec(context);
              if (c != null) setState(() => _cari = c);
            },
          ),
        ],
        const SizedBox(height: 12),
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
          controller: _tutar,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          decoration: const InputDecoration(labelText: 'Tutar (₺)', border: OutlineInputBorder(), prefixIcon: Icon(Icons.payments)),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _aciklama,
          decoration: const InputDecoration(labelText: 'Açıklama', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _kaydediliyor ? null : _kaydet,
          icon: const Icon(Icons.save),
          label: const Text('Kaydet'),
        ),
        if (widget.islem != null && Yetki.izin('kasa_sil')) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
            onPressed: _kaydediliyor ? null : _sil,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Sil'),
          ),
        ],
      ]),
    );
  }
}
