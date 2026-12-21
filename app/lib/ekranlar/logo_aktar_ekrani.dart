import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/logo_aktarim.dart';
import '../core/logo_kontrol.dart';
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
  List<KontrolSatiri>? _rapor;
  String? _raporHatasi;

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
        _rapor = null;
        _raporHatasi = null;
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
      _rapor = null;
      _raporHatasi = null;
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
      await _karsilastir();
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

  /// Dosyadaki Logo toplamlarını sitedeki toplamlarla karşılaştırır (veri değiştirmez).
  Future<void> _karsilastir() async {
    try {
      if (Ayarlar.demo) throw ApiHatasi('Demo modunda karşılaştırma yapılmaz.');
      final site = await Api.rpc('logo_kontrol') as Map;
      if (mounted) {
        setState(() {
          _rapor = logoKontrolKarsilastir(logoToplamlari(_veri!), site);
          _raporHatasi = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _raporHatasi = 'Kontrol raporu alınamadı: $e');
    }
  }

  Widget _raporKarti(BuildContext context) {
    final r = _rapor!;
    final hepsi = r.every((x) => x.tamam);
    final kaynak = _veri!['kontrol'] is Map ? 'Logo' : 'Dosya';
    TextStyle k(bool kalin) => TextStyle(fontSize: 13, fontWeight: kalin ? FontWeight.w600 : FontWeight.normal);
    return Card(
      color: hepsi ? Colors.green.shade50 : Colors.orange.shade50,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(hepsi ? 'Kontrol raporu: Logo ile site birebir aynı' : 'Kontrol raporu: ${r.where((x) => !x.tamam).length} kalemde fark var',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Table(
            columnWidths: const {0: FlexColumnWidth(3), 1: FlexColumnWidth(2), 2: FlexColumnWidth(2), 3: IntrinsicColumnWidth()},
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(children: [Text('Kalem', style: k(true)), Text(kaynak, style: k(true)), Text('Site', style: k(true)), const SizedBox()]),
              for (final x in r)
                TableRow(children: [
                  Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(x.ad, style: k(false))),
                  Text(x.logoMetin, style: k(false)),
                  Text(x.siteMetin, style: k(!x.tamam)),
                  Icon(x.tamam ? Icons.check_circle : Icons.error, size: 18,
                      color: x.tamam ? Colors.green.shade700 : Colors.orange.shade800),
                ]),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            kaynak == 'Logo'
                ? 'Logo sütunu LogoAktarim\'in Logo\'dan doğrudan okuduğu toplamlardır. Site sütunu Logo\'dan gelen kartları '
                    've "Logo devir" açılışlarını sayar; sitede sonradan girdiğiniz kayıtlar bu karşılaştırmaya girmez.'
                : 'Bu dosya LogoAktarim\'in eski sürümüyle alınmış; Logo toplamları yerine dosyadaki satırlar sayıldı. '
                    'Logo ile karşılaştırmak için LogoAktarim\'in yeni sürümüyle dosyayı yeniden alın.',
            style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
          ),
          if (!hepsi)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Fark varsa: aktarımı yeniden başlatmak güvenlidir (kartlar koduna göre güncellenir, açılışlar baştan yazılır). '
                'Barkod farkı aynı barkodun Logo\'da iki üründe olmasından, fiyat farkı aynı birime iki fiyat girilmiş '
                'olmasından kaynaklanabilir.',
                style: const TextStyle(fontSize: 12),
              ),
            ),
        ]),
      ),
    );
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
          '3) O dosyayı burada seçin ve "Buluta aktar" düğmesine basın.\n'
          '4) Aktarım bitince kontrol raporu Logo\'daki toplamlarla sitedekileri yan yana gösterir.',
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
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _bekle ? null : _karsilastir,
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Aktarmadan karşılaştır (kontrol raporu)'),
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
        if (_rapor != null) ...[const SizedBox(height: 12), _raporKarti(context)],
        if (_raporHatasi != null) ...[
          const SizedBox(height: 12),
          Card(color: Colors.red.shade50, child: Padding(padding: const EdgeInsets.all(12), child: Text(_raporHatasi!))),
        ],
      ]),
    );
  }
}
