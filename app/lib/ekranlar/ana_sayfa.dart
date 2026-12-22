import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/yetki.dart';
import '../main.dart';
import 'ayarlar_ekrani.dart';
import 'cari_ekranlari.dart';
import 'fatura_ekranlari.dart';
import 'islem_menusu.dart';
import 'kasa_rapor_ekranlari.dart';
import 'stok_ekranlari.dart';
import 'vade_ekrani.dart';
import 'yedek_ekrani.dart';
import 'yonetim_ekrani.dart';

class _Modul {
  final String ad;
  final IconData ikon;
  final Color renk;
  final Widget Function() ekran;
  const _Modul(this.ad, this.ikon, this.renk, this.ekran);
}

class AnaSayfa extends StatefulWidget {
  const AnaSayfa({super.key});
  @override
  State<AnaSayfa> createState() => _AnaSayfaState();
}

class _AnaSayfaState extends State<AnaSayfa> {
  int _surum = 0;

  static final _moduller = [
    _Modul('Stok / Ürünler', Icons.inventory_2, Colors.indigo, () => const StokListeEkrani()),
    _Modul('Cari Hesaplar', Icons.people_alt, Colors.teal, () => const CariListeEkrani()),
    _Modul('Satış Faturaları', Icons.point_of_sale, Colors.green, () => const FaturaListeEkrani(tur: 'satis')),
    _Modul('Alış Faturaları', Icons.local_shipping, Colors.orange, () => const FaturaListeEkrani(tur: 'alis')),
    _Modul('Kasa', Icons.account_balance_wallet, Colors.brown, () => const KasaListeEkrani()),
    _Modul('Raporlar', Icons.bar_chart, Colors.purple, () => const RaporEkrani()),
  ];
  static final _yedekModulu = _Modul('Yedekleme', Icons.save_alt, Colors.blueGrey, () => const YedekEkrani());
  static final _yonetimModulu =
      _Modul('Yönetim', Icons.admin_panel_settings, Colors.red, () => const YonetimEkrani());

  @override
  void initState() {
    super.initState();
    _rolYukle();
  }

  Future<void> _rolYukle() async {
    await Yetki.yukle();
    if (mounted) setState(() {});
  }

  Future<void> _ac(Widget ekran) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ekran));
    setState(() => _surum++);
  }

  @override
  Widget build(BuildContext context) {
    final demo = Ayarlar.demo;
    final genis = MediaQuery.of(context).size.width > 600;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Midyatziv Panel'),
        actions: [
          IconButton(
              onPressed: () {
                setState(() => _surum++);
                _rolYukle();
              },
              icon: const Icon(Icons.refresh),
              tooltip: 'Yenile'),
          IconButton(
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const AyarlarEkrani()));
              oturumDegisti.value++;
            },
            icon: const Icon(Icons.settings),
            tooltip: 'Ayarlar',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final r = await yeniIslemMenusu(context);
          if (r == true) setState(() => _surum++);
        },
        icon: const Icon(Icons.add),
        label: const Text('Yeni işlem'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
        children: [
          if (demo)
            Card(
              color: Colors.amber.shade100,
              child: const ListTile(
                leading: Icon(Icons.science),
                title: Text('Demo modu'),
                subtitle: Text('Örnek verilerle çalışıyor; yaptığınız kayıtlar saklanmaz.'),
              ),
            ),
          if (!demo && Yetki.izin('yedek_al')) _YedekHatirlatma(key: ValueKey('y$_surum'), ac: _ac),
          _VadeUyari(key: ValueKey('v$_surum'), ac: _ac),
          _BugunOzet(key: ValueKey(_surum), ac: _ac),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: genis ? 3 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.5,
            children: [
              for (final m in [..._moduller, if (Yetki.izin('yedek_al')) _yedekModulu, if (Yetki.yonetici) _yonetimModulu])
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _ac(m.ekran()),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: m.renk.withValues(alpha: 0.15),
                        child: Icon(m.ikon, color: m.renk, size: 26),
                      ),
                      const SizedBox(height: 8),
                      Text(m.ad, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Center(
            child: Text('Sürüm $uygulamaSurumu${Bulut.kullanici != null ? '  •  ${Bulut.kullanici}' : ''}'
                '${demo ? '' : '  •  ${Yetki.yonetici ? 'Yönetici' : 'Kullanıcı'}'}',
                style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

/// Bugünün satış, tahsilat ve kritik stok özeti.
class _BugunOzet extends StatelessWidget {
  final Future<void> Function(Widget) ac;
  const _BugunOzet({super.key, required this.ac});

  @override
  Widget build(BuildContext context) {
    final bugun = isoTarih(DateTime.now());
    return FutureBuilder<dynamic>(
      future: Api.get('/api/rapor/ozet', {'bas': bugun, 'bit': bugun}),
      builder: (c, s) {
        if (s.hasError) {
          return Card(
            color: Colors.red.shade50,
            child: ListTile(leading: const Icon(Icons.cloud_off), title: Text('${s.error}')),
          );
        }
        final r = (s.data as Map?) ?? {};
        final kasa = (r['kasa'] as Map?) ?? {};
        final kritik = (r['kritik_stok'] as List?) ?? [];
        Widget kutu(String ad, dynamic v, Color renk) => Expanded(
              child: Column(children: [
                Text(ad, style: TextStyle(fontSize: 12, color: Theme.of(c).hintColor)),
                const SizedBox(height: 2),
                FittedBox(
                  child: Text(s.hasData ? para(v) : '…',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: renk)),
                ),
              ]),
            );
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              Row(children: [
                Text('Bugün', style: Theme.of(c).textTheme.titleMedium),
                const Spacer(),
                Text(tarih(DateTime.now()), style: TextStyle(color: Theme.of(c).hintColor)),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                kutu('Net satış', r['net_satis'], Colors.green.shade800),
                kutu('Kasa giriş', kasa['giris'], Colors.teal.shade800),
                kutu('Kasa çıkış', kasa['cikis'], Colors.red.shade800),
              ]),
              if (kritik.isNotEmpty) ...[
                const Divider(),
                InkWell(
                  onTap: () => ac(const StokListeEkrani()),
                  child: Row(children: [
                    Icon(Icons.warning_amber, color: Colors.orange.shade800),
                    const SizedBox(width: 8),
                    Expanded(child: Text('${kritik.length} üründe stok asgari seviyenin altında')),
                    const Icon(Icons.chevron_right),
                  ]),
                ),
              ],
            ]),
          ),
        );
      },
    );
  }
}

/// Son yerel yedek 7 günden eskiyse (ya da hiç alınmadıysa) hatırlatır.
class _YedekHatirlatma extends StatelessWidget {
  final Future<void> Function(Widget) ac;
  const _YedekHatirlatma({super.key, required this.ac});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DateTime?>(
      future: sonYerelYedek(),
      builder: (c, s) {
        // Veritabanı güncellemesi yapılmamışsa ya da bağlantı yoksa sessiz kalır.
        if (s.connectionState != ConnectionState.done || s.hasError) return const SizedBox.shrink();
        final t = s.data;
        if (t != null && DateTime.now().difference(t).inDays < 7) return const SizedBox.shrink();
        return Card(
          color: Colors.orange.shade50,
          child: ListTile(
            leading: Icon(Icons.save_alt, color: Colors.orange.shade800),
            title: Text(t == null ? 'Henüz bilgisayara yedek almadınız' : 'Son yerel yedek ${kacGunOnce(t)}'),
            subtitle: const Text('Şifreli yedeği bilgisayarınıza indirmek için dokunun.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => ac(const YedekEkrani()),
          ),
        );
      },
    );
  }
}

/// Vadesi geçen alacak varsa ana sayfada uyarı. Veritabanı güncellenmemişse sessiz kalır.
class _VadeUyari extends StatelessWidget {
  final Future<void> Function(Widget) ac;
  const _VadeUyari({super.key, required this.ac});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<dynamic>(
      future: Api.get('/api/vade'),
      builder: (c, s) {
        if (s.connectionState != ConnectionState.done || s.hasError || s.data is! Map) return const SizedBox.shrink();
        final v = s.data as Map;
        final n = (v['kayitlar'] as List? ?? []).length;
        if (sayiOf(v['toplam_gecikmis']) <= 0) return const SizedBox.shrink();
        return Card(
          color: Colors.red.shade50,
          child: ListTile(
            leading: Icon(Icons.event_busy, color: Colors.red.shade700),
            title: Text('Vadesi geçen alacak ${para(v['toplam_gecikmis'])}'),
            subtitle: Text('$n carinin ödemesi gecikti. Görmek için dokunun.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => ac(const VadeEkrani()),
          ),
        );
      },
    );
  }
}
