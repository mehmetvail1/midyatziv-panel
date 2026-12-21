import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/logo_aktarim.dart';
import 'secici.dart';

/// LogoAktarim.exe'nin ürettiği "siteye_aktarim_*.json" dosyasını buluta yükler.
class LogoAktarEkrani extends StatefulWidget {
  const LogoAktarEkrani({super.key});
  @override
  State<LogoAktarEkrani> createState() => _LogoAktarEkraniState();
}

class _LogoAktarEkraniState extends State<LogoAktarEkrani> {
  Map<String, dynamic>? _veri;
  String? _dosya;
  DateTime _tarih = DateTime.now();
  bool _bekle = false;
  String? _sonuc;
  String? _ilerleme;

  int _say(String k) => (_veri?[k] as List?)?.length ?? 0;

  Future<void> _sec() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json'], withData: true);
    final f = r?.files.single;
    if (f?.bytes == null) return;
    try {
      final j = aktarimDosyasiCoz(f!.bytes!);
      setState(() {
        _veri = j;
        _dosya = f.name;
        _sonuc = null;
        final t = DateTime.tryParse('${j['tarih'] ?? ''}');
        if (t != null) _tarih = t;
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Dosya okunamadı: $e')));
    }
  }

  Future<void> _aktar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Aktarım başlasın mı?'),
        content: const Text('Kartlar koduna göre eklenir veya güncellenir. Daha önce aktarılmış açılış bakiyeleri ve '
            'açılış stokları bu dosyadakilerle DEĞİŞTİRİLİR. Sitede girdiğiniz faturalar ve kasa işlemleri silinmez.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Aktar')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _bekle = true;
      _sonuc = null;
    });
    final toplam = <String, int>{'urun': 0, 'cari': 0, 'kasa': 0, 'stok': 0, 'atlanan_barkod': 0};
    try {
      if (Ayarlar.demo) throw ApiHatasi('Demo modunda Logo aktarımı yapılmaz. Önce bulut bağlantısını kurun.');
      // Parça parça aktarım için veritabanı fonksiyonlarının güncel olması gerekir; eski sürüm
      // her parçada açılış bakiyelerini silerdi.
      try {
        final s = await Api.rpc('api_surum');
        if (s is! num || s < 2) throw ApiHatasi('');
      } catch (_) {
        throw ApiHatasi('Veritabanı fonksiyonları eski. Önce Supabase SQL Editor\'de 02_islemler.sql '
            'dosyasını yeniden çalıştırın.');
      }
      final parcalar = aktarimParcalari(_veri!, isoTarih(_tarih));
      for (var i = 0; i < parcalar.length; i++) {
        if (mounted) setState(() => _ilerleme = 'Aktarılıyor… ${i + 1} / ${parcalar.length}');
        final r = await Api.rpc('logo_aktar', {'p': parcalar[i]}) as Map;
        for (final k in toplam.keys) {
          toplam[k] = toplam[k]! + ((r[k] as num?)?.toInt() ?? 0);
        }
      }
      setState(() => _sonuc = 'Aktarım tamamlandı: ${toplam['urun']} ürün, ${toplam['cari']} cari, '
          '${toplam['kasa']} kasa, ${toplam['stok']} stok kaydı.${toplam['atlanan_barkod']! > 0 ? '\n'
              '${toplam['atlanan_barkod']} barkod başka üründe kayıtlı olduğu için atlandı.' : ''}');
    } catch (e) {
      setState(() => _sonuc = 'Aktarılamadı: $e\n'
          '${toplam['urun']! + toplam['cari']! > 0 ? 'Kısmen aktarıldı; aktarımı yeniden başlatabilirsiniz, kayıtlar '
              'koduna göre güncellenir ve açılışlar baştan yazılır.' : ''}');
    } finally {
      if (mounted) {
        setState(() {
          _bekle = false;
          _ilerleme = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Logo\'dan veri aktar')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
          '1) Logo\'nun kurulu olduğu bilgisayarda LogoAktarim.exe\'yi çalıştırın (ilk açılışta Logo\'nun '
          'veritabanı bilgilerini sorar; Logo\'da hiçbir şey değiştirmez).\n'
          '2) Program yanına "siteye_aktarim_….json" dosyasını yazar.\n'
          '3) O dosyayı burada seçin ve "Buluta aktar" düğmesine basın.',
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(onPressed: _sec, icon: const Icon(Icons.folder_open), label: Text(_dosya ?? 'Dosya seç')),
        if (_veri != null) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Dosyada: ${_say('urunler')} ürün, ${_say('cariler')} cari, ${_say('kasalar')} kasa, '
                    '${_say('stoklar')} stok miktarı, ${_say('ambarlar')} ambar'),
                if (_veri!['firma'] != null) Text('Logo firma: ${_veri!['firma']}'),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          SecimAlani(
            etiket: 'Açılış tarihi (bakiyeler bu tarihle yazılır)',
            deger: tarih(_tarih),
            ikon: Icons.event,
            onTap: () async {
              final t = await tarihSec(context, _tarih);
              if (t != null) setState(() => _tarih = t);
            },
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _bekle ? null : _aktar,
            icon: _bekle
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.cloud_upload),
            label: const Text('Buluta aktar'),
          ),
          if (_ilerleme != null) ...[
            const SizedBox(height: 8),
            Text(_ilerleme!, textAlign: TextAlign.center),
          ],
        ],
        if (_sonuc != null) ...[
          const SizedBox(height: 16),
          Card(child: Padding(padding: const EdgeInsets.all(12), child: Text(_sonuc!))),
        ],
      ]),
    );
  }
}
