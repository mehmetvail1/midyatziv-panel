import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/yetki.dart';
import '../main.dart';
import 'firma_ekrani.dart';
import 'logo_aktar_ekrani.dart';
import 'yedek_ekrani.dart';

class AyarlarEkrani extends StatefulWidget {
  const AyarlarEkrani({super.key});
  @override
  State<AyarlarEkrani> createState() => _AyarlarEkraniState();
}

class _AyarlarEkraniState extends State<AyarlarEkrani> {
  final _url = TextEditingController(text: Ayarlar.url);
  final _anahtar = TextEditingController(text: Ayarlar.anahtar);
  bool _demo = Ayarlar.demo;
  bool _bekle = false;

  @override
  void dispose() {
    _url.dispose();
    _anahtar.dispose();
    super.dispose();
  }

  Future<void> _kaydet() async {
    if (!_demo && (_url.text.trim().isEmpty || _anahtar.text.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Bulut adresi ve anahtarını girin veya demo modunu açın.')));
      return;
    }
    setState(() => _bekle = true);
    await Ayarlar.kaydet(url: _url.text, anahtar: _anahtar.text, demo: _demo);
    try {
      await Bulut.baslat();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Bağlanılamadı: $e')));
    }
    if (!mounted) return;
    setState(() => _bekle = false);
    oturumDegisti.value++;
    Navigator.pop(context);
  }

  Future<void> _sifreDegistir() async {
    final c = TextEditingController();
    final yeni = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Şifre değiştir'),
        content: TextField(
          controller: c,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Yeni şifre (en az 8 karakter)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Değiştir')),
        ],
      ),
    );
    if (yeni == null) return;
    if (yeni.length < 8) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Şifre en az 8 karakter olmalı')));
      return;
    }
    try {
      await Bulut.sifreDegistir(yeni);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Şifre değiştirildi')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Değiştirilemedi: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final girisli = !Ayarlar.demo && Bulut.girisYapildi;
    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (girisli) ...[
          Card(
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.account_circle),
                title: Text(Bulut.kullanici ?? ''),
                subtitle: const Text('Oturum açık'),
              ),
              ListTile(leading: const Icon(Icons.password), title: const Text('Şifre değiştir'), onTap: _sifreDegistir),
              if (Yetki.yonetici) ListTile(
                leading: const Icon(Icons.store),
                title: const Text('Firma bilgileri'),
                subtitle: const Text('Fatura ve ekstrelerin başında görünür'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FirmaEkrani())),
              ),
              if (Yetki.izin('yedek_al')) ListTile(
                leading: const Icon(Icons.save_alt),
                title: const Text('Bilgisayara yedek'),
                subtitle: Text(Yetki.yonetici ? 'Şifreli yedek indir veya yedekten geri yükle' : 'Şifreli yedek indir'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const YedekEkrani())),
              ),
              if (Yetki.izin('yedek_gor')) const GeceYedegiSatiri(),
              if (Yetki.izin('logo_aktar')) ListTile(
                leading: const Icon(Icons.upload_file),
                title: const Text('Logo\'dan veri aktar'),
                subtitle: const Text('LogoAktarim.exe\'nin ürettiği dosyayı yükleyin'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LogoAktarEkrani())),
              ),
              ListTile(
                leading: const Icon(Icons.logout, color: Colors.red),
                title: const Text('Çıkış yap'),
                onTap: () async {
                  await Bulut.cikis();
                  oturumDegisti.value++;
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ]),
          ),
          const SizedBox(height: 12),
        ],
        SwitchListTile(
          value: _demo,
          onChanged: (v) => setState(() => _demo = v),
          title: const Text('Demo modu'),
          subtitle: const Text('Açıkken örnek verilerle çalışır; buluta bağlanmaz, kayıtlar saklanmaz.'),
        ),
        if (!Ayarlar.gomulu) ...[
          const Divider(),
          Text('Bulut bağlantısı', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          TextField(
            controller: _url,
            enabled: !_demo,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'Proje adresi', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _anahtar,
            enabled: !_demo,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Genel anahtar', border: OutlineInputBorder()),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _bekle ? null : _kaydet,
          icon: const Icon(Icons.save),
          label: const Text('Kaydet'),
        ),
        const SizedBox(height: 24),
        Center(child: Text('Sürüm $uygulamaSurumu', style: TextStyle(color: Theme.of(context).hintColor))),
      ]),
    );
  }
}
