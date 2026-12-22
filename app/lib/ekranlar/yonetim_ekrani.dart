import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/bicim.dart';
import '../core/yetki.dart';

/// Yalnızca yöneticinin gördüğü panel: kullanıcı hesabı, izinler ve işlem günlüğü.
class YonetimEkrani extends StatelessWidget {
  const YonetimEkrani({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Yönetim'),
          bottom: const TabBar(tabs: [Tab(text: 'Kullanıcılar'), Tab(text: 'İşlem günlüğü')]),
        ),
        body: const TabBarView(children: [_Kullanicilar(), _Gunluk()]),
      ),
    );
  }
}

String _zaman(dynamic v) {
  final t = DateTime.tryParse('${v ?? ''}')?.toLocal();
  return t == null ? '' : '${tarih(t)} ${saat(t)}';
}

class _Kullanicilar extends StatefulWidget {
  const _Kullanicilar();
  @override
  State<_Kullanicilar> createState() => _KullanicilarState();
}

class _KullanicilarState extends State<_Kullanicilar> {
  List<Map<String, dynamic>>? _liste;
  String? _hata;
  bool _bekle = false;

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  Future<void> _yukle() async {
    try {
      final r = await Api.rpc('yonetim_kullanicilar') as List;
      if (mounted) {
        setState(() {
          _liste = [for (final x in r) Map<String, dynamic>.from(x as Map)];
          _hata = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _hata = '$e');
    }
  }

  void _mesaj(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(m)));
    }
  }

  Future<void> _kaydet(Map<String, dynamic> k, {bool? aktif, Map<String, dynamic>? izinler}) async {
    final yeniAktif = aktif ?? k['aktif'] != false;
    final yeniIzin = izinler ?? Map<String, dynamic>.from((k['izinler'] as Map?) ?? const {});
    if (aktif == false) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Girişi kapatılsın mı?'),
          content: Text('${k['eposta']} siteye giremez ve verileri göremez. Açık oturumu da kapanır. '
              'İstediğiniz zaman yeniden açabilirsiniz; veriler silinmez.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Kapat')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _bekle = true);
    try {
      await Api.rpc('yonetim_kullanici_ayarla', {'p_user': k['user_id'], 'p_aktif': yeniAktif, 'p_izinler': yeniIzin});
      await _yukle();
      _mesaj('Kaydedildi');
    } catch (e) {
      _mesaj('Kaydedilemedi: $e');
    } finally {
      if (mounted) setState(() => _bekle = false);
    }
  }

  Future<void> _sifre(Map<String, dynamic> k) async {
    final s = await showDialog<String>(context: context, builder: (_) => _SifreDialog(eposta: '${k['eposta']}'));
    if (s == null) return;
    setState(() => _bekle = true);
    try {
      await Api.rpc('yonetim_sifre', {'p_user': k['user_id'], 'p_sifre': s});
      _mesaj('Şifre değiştirildi. Kullanıcı yeni şifreyle girecek.');
    } catch (e) {
      _mesaj('Şifre değiştirilemedi: $e');
    } finally {
      if (mounted) setState(() => _bekle = false);
    }
  }

  Future<void> _ekle() async {
    final r = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _YeniKullaniciDialog());
    if (r == null) return;
    setState(() => _bekle = true);
    try {
      await Api.rpc('yonetim_kullanici_ekle', {'p_kullanici': r['kullanici'], 'p_sifre': r['sifre'], 'p_izinler': r['izinler']});
      await _yukle();
      _mesaj('${r['kullanici']} eklendi. Kullanıcı adı ve şifresiyle girebilir.');
    } catch (e) {
      _mesaj('Eklenemedi: $e');
    } finally {
      if (mounted) setState(() => _bekle = false);
    }
  }

  Future<void> _sil(Map<String, dynamic> k) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Kullanıcı silinsin mi?'),
        content: Text('${k['eposta']} hesabı silinir ve bir daha giremez. Bu geri alınamaz. '
            'Girdiği faturalar ve kayıtlar silinmez; işlem günlüğünde görünmeye devam eder. '
            'Yalnızca bir süre girmesin istiyorsanız "Siteye girebilir"i kapatın.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _bekle = true);
    try {
      await Api.rpc('yonetim_kullanici_sil', {'p_user': k['user_id']});
      await _yukle();
      _mesaj('${k['eposta']} silindi.');
    } catch (e) {
      _mesaj('Silinemedi: $e');
    } finally {
      if (mounted) setState(() => _bekle = false);
    }
  }

  Widget _kart(Map<String, dynamic> k) {
    final yonetici = k['rol'] == 'admin';
    final aktif = k['aktif'] != false;
    final izinler = Map<String, dynamic>.from((k['izinler'] as Map?) ?? const {});
    final son = _zaman(k['son_giris']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ListTile(
            leading: Icon(yonetici ? Icons.admin_panel_settings : Icons.person,
                color: !aktif ? Colors.grey : (yonetici ? Colors.red.shade700 : Colors.indigo)),
            title: Text('${k['eposta'] ?? ''}'),
            subtitle: Text('${yonetici ? 'Yönetici' : 'Kullanıcı'} • ${son.isEmpty ? 'henüz giriş yapmadı' : 'son giriş $son'}'),
          ),
          if (yonetici)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Yönetici her şeye izinlidir. Kendi şifrenizi Ayarlar > Şifre değiştir\'den değiştirirsiniz.',
                  style: TextStyle(fontSize: 12)),
            )
          else ...[
            SwitchListTile(
              dense: true,
              title: const Text('Siteye girebilir'),
              subtitle: aktif ? null : Text('Giriş kapalı', style: TextStyle(color: Colors.red.shade700)),
              value: aktif,
              onChanged: _bekle ? null : (v) => _kaydet(k, aktif: v),
            ),
            for (final e in Yetki.izinAdlari.entries)
              SwitchListTile(
                dense: true,
                title: Text(e.value),
                value: izinler[e.key] is bool ? izinler[e.key] as bool : Yetki.varsayilan(e.key),
                onChanged: _bekle || !aktif ? null : (v) => _kaydet(k, izinler: {...izinler, e.key: v}),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Wrap(spacing: 8, runSpacing: 4, children: [
                OutlinedButton.icon(
                  onPressed: _bekle ? null : () => _sifre(k),
                  icon: const Icon(Icons.password),
                  label: const Text('Şifresini değiştir'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
                  onPressed: _bekle ? null : () => _sil(k),
                  icon: const Icon(Icons.person_remove),
                  label: const Text('Kullanıcıyı sil'),
                ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_hata != null) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        Card(color: Colors.red.shade50, child: Padding(padding: const EdgeInsets.all(12), child: Text(_hata!))),
      ]);
    }
    if (_liste == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _yukle,
      child: ListView(padding: const EdgeInsets.all(12), children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('Her kullanıcının neleri yapabileceğini buradan açıp kapatın. Satış, alış, tahsilat ve kart girişi '
              'her zaman açıktır. Bilgisayara yedek ve Logo aktarımı başta kapalıdır, isterseniz açarsınız; '
              'yedekten geri yükleme ve bu panel yalnızca yöneticidedir.'),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _bekle ? null : _ekle,
            icon: const Icon(Icons.person_add),
            label: const Text('Kullanıcı ekle'),
          ),
        ),
        const SizedBox(height: 8),
        for (final k in _liste!) _kart(k),
      ]),
    );
  }
}

class _SifreDialog extends StatefulWidget {
  final String eposta;
  const _SifreDialog({required this.eposta});
  @override
  State<_SifreDialog> createState() => _SifreDialogState();
}

class _SifreDialogState extends State<_SifreDialog> {
  final _a = TextEditingController();
  final _b = TextEditingController();
  String? _hata;
  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  void _tamam() {
    final h = _a.text.length < 8 ? 'Şifre en az 8 karakter olmalı.' : (_a.text != _b.text ? 'Şifreler aynı değil.' : null);
    if (h != null) {
      setState(() => _hata = h);
      return;
    }
    Navigator.pop(context, _a.text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Kullanıcı şifresi'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${widget.eposta} için yeni şifre. Açık oturumu kapanır, yeni şifreyle girer.'),
          const SizedBox(height: 10),
          TextField(
              controller: _a,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Yeni şifre (en az 8 karakter)', border: OutlineInputBorder(), isDense: true)),
          const SizedBox(height: 10),
          TextField(
              controller: _b,
              obscureText: true,
              onSubmitted: (_) => _tamam(),
              decoration: const InputDecoration(labelText: 'Yeni şifre (tekrar)', border: OutlineInputBorder(), isDense: true)),
          if (_hata != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_hata!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: _tamam, child: const Text('Değiştir')),
        ],
      );
}

const _tabloAd = {
  'urun': 'Ürün', 'fiyat': 'Fiyat', 'cari': 'Cari', 'kasa': 'Kasa kartı', 'fatura': 'Fatura',
  'kasa_hareket': 'Kasa işlemi', 'kullanici': 'Kullanıcı', 'yedek': 'Yedek',
};
const _islemAd = {
  'ekle': 'eklendi', 'degistir': 'değiştirildi', 'sil': 'silindi', 'iptal': 'iptal edildi',
  'geri_yukle': 'geri yüklendi', 'sifre': 'şifre değişti',
};
const _islemIkon = {
  'ekle': Icons.add_circle_outline, 'degistir': Icons.edit_outlined, 'sil': Icons.delete_outline, 'iptal': Icons.block,
  'geri_yukle': Icons.restore, 'sifre': Icons.password,
};

class _Gunluk extends StatefulWidget {
  const _Gunluk();
  @override
  State<_Gunluk> createState() => _GunlukState();
}

class _GunlukState extends State<_Gunluk> {
  final _ara = TextEditingController();
  final List<Map<String, dynamic>> _kayitlar = [];
  int _sayfa = 0;
  bool _devami = false;
  bool _bekle = false;
  String? _hata;

  @override
  void initState() {
    super.initState();
    _yukle(bastan: true);
  }

  @override
  void dispose() {
    _ara.dispose();
    super.dispose();
  }

  Future<void> _yukle({bool bastan = false}) async {
    if (_bekle) return;
    setState(() {
      _bekle = true;
      if (bastan) {
        _sayfa = 0;
        _kayitlar.clear();
      }
    });
    try {
      final r = await Api.rpc('yonetim_gunluk', {'p_sayfa': _sayfa, 'p_ara': _ara.text.trim()}) as Map;
      setState(() {
        _kayitlar.addAll([for (final x in (r['kayitlar'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)]);
        _devami = r['devami'] == true;
        _sayfa++;
        _hata = null;
      });
    } catch (e) {
      setState(() => _hata = '$e');
    } finally {
      if (mounted) setState(() => _bekle = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          controller: _ara,
          decoration: InputDecoration(
            labelText: 'Ara (kod, fatura no, kullanıcı)',
            border: const OutlineInputBorder(),
            isDense: true,
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(icon: const Icon(Icons.refresh), onPressed: () => _yukle(bastan: true)),
          ),
          onSubmitted: (_) => _yukle(bastan: true),
        ),
      ),
      if (_hata != null)
        Card(color: Colors.red.shade50, child: Padding(padding: const EdgeInsets.all(12), child: Text(_hata!))),
      Expanded(
        child: _kayitlar.isEmpty && !_bekle
            ? const Center(child: Text('Kayıt yok'))
            : ListView.builder(
                itemCount: _kayitlar.length + 1,
                itemBuilder: (c, i) {
                  if (i == _kayitlar.length) {
                    if (_bekle) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
                    return _devami
                        ? Padding(
                            padding: const EdgeInsets.all(12),
                            child: OutlinedButton(onPressed: _yukle, child: const Text('Daha eski kayıtlar')))
                        : const SizedBox(height: 24);
                  }
                  final g = _kayitlar[i];
                  final islem = '${g['islem']}';
                  return ListTile(
                    dense: true,
                    leading: Icon(_islemIkon[islem] ?? Icons.history,
                        color: islem == 'sil' || islem == 'iptal' ? Colors.red.shade700 : null),
                    title: Text('${_tabloAd[g['tablo']] ?? g['tablo']} ${_islemAd[islem] ?? islem}: ${g['ozet'] ?? ''}'),
                    subtitle: Text('${g['eposta'] ?? '-'} • ${_zaman(g['zaman'])}'),
                  );
                },
              ),
      ),
    ]);
  }
}

/// Yeni kullanıcı: kullanıcı adı, şifre (iki kez) ve izinler. {kullanici, sifre, izinler} döndürür.
class _YeniKullaniciDialog extends StatefulWidget {
  const _YeniKullaniciDialog();
  @override
  State<_YeniKullaniciDialog> createState() => _YeniKullaniciDialogState();
}

class _YeniKullaniciDialogState extends State<_YeniKullaniciDialog> {
  final _ad = TextEditingController();
  final _a = TextEditingController();
  final _b = TextEditingController();
  final _izin = {for (final k in Yetki.izinAdlari.keys) k: Yetki.varsayilan(k)};
  String? _hata;

  @override
  void dispose() {
    _ad.dispose();
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  void _tamam() {
    final ad = _ad.text.trim().toLowerCase();
    String? h;
    if (ad.isEmpty) {
      h = 'Kullanıcı adını yazın.';
    } else if (!RegExp(r'^[a-z0-9._-]+(@[a-z0-9.-]+\.[a-z]{2,})?$').hasMatch(ad)) {
      h = 'Kullanıcı adında yalnızca İngilizce harf, rakam, nokta, - ve _ olabilir (ör. ali, ali.kaya).';
    } else if (_a.text.length < 8) {
      h = 'Şifre en az 8 karakter olmalı.';
    } else if (_a.text != _b.text) {
      h = 'Şifreler aynı değil.';
    }
    if (h != null) {
      setState(() => _hata = h);
      return;
    }
    Navigator.pop(context, {'kullanici': ad, 'sifre': _a.text, 'izinler': Map<String, dynamic>.from(_izin)});
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Yeni kullanıcı'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
                controller: _ad,
                autofocus: true,
                decoration: const InputDecoration(
                    labelText: 'Kullanıcı adı', helperText: 'Girişte bunu yazacak (ör. ali)', border: OutlineInputBorder(), isDense: true)),
            const SizedBox(height: 10),
            TextField(
                controller: _a,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Şifre (en az 8 karakter)', border: OutlineInputBorder(), isDense: true)),
            const SizedBox(height: 10),
            TextField(
                controller: _b,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Şifre (tekrar)', border: OutlineInputBorder(), isDense: true)),
            const SizedBox(height: 6),
            for (final e in Yetki.izinAdlari.entries)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(e.value),
                value: _izin[e.key],
                onChanged: (v) => setState(() => _izin[e.key] = v ?? false),
              ),
            if (_hata != null) Text(_hata!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: _tamam, child: const Text('Ekle')),
        ],
      );
}
