import 'package:flutter/material.dart';

import '../core/api.dart';
import '../main.dart';
import 'ayarlar_ekrani.dart';

class GirisEkrani extends StatefulWidget {
  const GirisEkrani({super.key});
  @override
  State<GirisEkrani> createState() => _GirisEkraniState();
}

class _GirisEkraniState extends State<GirisEkrani> {
  final _kullanici = TextEditingController();
  final _sifre = TextEditingController();
  bool _gizli = true;
  bool _bekle = false;
  String? _hata;

  @override
  void dispose() {
    _kullanici.dispose();
    _sifre.dispose();
    super.dispose();
  }

  Future<void> _giris() async {
    if (_kullanici.text.trim().isEmpty || _sifre.text.isEmpty) {
      setState(() => _hata = 'Kullanıcı adı ve şifreyi girin.');
      return;
    }
    setState(() {
      _bekle = true;
      _hata = null;
    });
    try {
      await Bulut.giris(_kullanici.text, _sifre.text);
      oturumDegisti.value++;
    } catch (e) {
      setState(() => _hata = e.toString());
    } finally {
      if (mounted) setState(() => _bekle = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final renk = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: AutofillGroup(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Icon(Icons.storefront, size: 64, color: renk.primary),
                  const SizedBox(height: 8),
                  Text('Midyatziv Panel',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  const Text('Stok, cari, fatura ve kasa', textAlign: TextAlign.center),
                  const SizedBox(height: 28),
                  if (!Ayarlar.bulutAyarli)
                    Card(
                      color: Colors.amber.shade100,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('Bulut bağlantısı ayarlanmamış. Ayarlar\'dan bağlantı bilgilerini girin '
                            'veya demo modunu açın.'),
                      ),
                    ),
                  TextField(
                    controller: _kullanici,
                    autofillHints: const [AutofillHints.username],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                        labelText: 'Kullanıcı adı', border: OutlineInputBorder(), prefixIcon: Icon(Icons.person)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _sifre,
                    obscureText: _gizli,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => _giris(),
                    decoration: InputDecoration(
                      labelText: 'Şifre',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.lock),
                      suffixIcon: IconButton(
                        icon: Icon(_gizli ? Icons.visibility : Icons.visibility_off),
                        onPressed: () => setState(() => _gizli = !_gizli),
                      ),
                    ),
                  ),
                  if (_hata != null) ...[
                    const SizedBox(height: 12),
                    Text(_hata!, style: TextStyle(color: renk.error)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _bekle || !Ayarlar.bulutAyarli ? null : _giris,
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                    child: _bekle
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Giriş yap'),
                  ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => const AyarlarEkrani()));
                      oturumDegisti.value++;
                    },
                    icon: const Icon(Icons.settings),
                    label: const Text('Ayarlar / demo modu'),
                  ),
                  Text('Sürüm $uygulamaSurumu',
                      textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
