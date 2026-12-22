import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';

/// Firma bilgisi (fatura ve ekstre PDF'inin başlığı). Okunamazsa boş döner.
Future<Map<String, dynamic>> firmaOku() async {
  try {
    final r = await Api.rpc('firma_oku');
    return r is Map ? Map<String, dynamic>.from(r) : {};
  } catch (_) {
    return {};
  }
}

const _alanlar = [
  ('unvan', 'Firma unvanı'),
  ('adres', 'Adres'),
  ('telefon', 'Telefon'),
  ('eposta', 'E-posta'),
  ('vergi_dairesi', 'Vergi dairesi'),
  ('vergi_no', 'Vergi no'),
  ('not', 'Belgenin altına not (ör. banka / IBAN)'),
];

/// Yönetici firma bilgilerini girer; faturaların ve ekstrelerin başında görünür.
class FirmaEkrani extends StatefulWidget {
  const FirmaEkrani({super.key});
  @override
  State<FirmaEkrani> createState() => _FirmaEkraniState();
}

class _FirmaEkraniState extends State<FirmaEkrani> {
  final _c = {for (final a in _alanlar) a.$1: TextEditingController()};
  bool _yukleniyor = true;
  bool _kaydediliyor = false;

  @override
  void initState() {
    super.initState();
    firmaOku().then((f) {
      if (!mounted) return;
      setState(() {
        for (final a in _alanlar) {
          _c[a.$1]!.text = metin(f[a.$1]);
        }
        _yukleniyor = false;
      });
    });
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _kaydet() async {
    setState(() => _kaydediliyor = true);
    try {
      await Api.rpc('firma_kaydet', {'p': {for (final a in _alanlar) a.$1: _c[a.$1]!.text.trim()}});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Firma bilgileri kaydedildi.')));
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
      appBar: AppBar(title: const Text('Firma bilgileri')),
      body: _yukleniyor
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(12), children: [
              const Text('Bu bilgiler yazdırılan ve paylaşılan fatura ile ekstrelerin başında görünür.'),
              const SizedBox(height: 12),
              for (final a in _alanlar) ...[
                TextField(
                  controller: _c[a.$1],
                  maxLines: a.$1 == 'adres' || a.$1 == 'not' ? 2 : 1,
                  decoration: InputDecoration(labelText: a.$2, border: const OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 10),
              ],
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
