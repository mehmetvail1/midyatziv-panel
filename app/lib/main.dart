import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/api.dart';
import 'core/geri_tusu.dart';
import 'ekranlar/ana_sayfa.dart';
import 'ekranlar/giris_ekrani.dart';

const uygulamaSurumu = '0.10.2';

/// Tarayıcının geri tuşunu uygulama içi ekranlara bağlar (yalnız web'de).
GeriTusu? geriTusu;

Future<void> main() async {
  geriTusu = GeriTusu.kur(); // tarayıcı geçmişi uygulama başlamadan devralınır
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr_TR');
  await Ayarlar.yukle();
  try {
    await Bulut.baslat();
  } catch (_) {}
  runApp(const TicariMobil());
}

/// Oturum durumu değişince (giriş/çıkış) uygulamayı yeniden çizdirmek için.
final oturumDegisti = ValueNotifier<int>(0);

class TicariMobil extends StatelessWidget {
  const TicariMobil({super.key});

  @override
  Widget build(BuildContext context) {
    final renk = ColorScheme.fromSeed(seedColor: const Color(0xFF1F5FA8));
    return MaterialApp(
      title: 'Midyatziv Panel',
      debugShowCheckedModeBanner: false,
      navigatorObservers: [if (geriTusu != null) geriTusu!],
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        colorScheme: renk,
        useMaterial3: true,
        fontFamily: 'Uygulama',
        appBarTheme: AppBarTheme(backgroundColor: renk.primary, foregroundColor: renk.onPrimary),
      ),
      // Bilgisayarda geniş ekranda okunaklı kalsın diye içerik ortalanır
      builder: kIsWeb
          ? (c, child) => ColoredBox(
                color: const Color(0xFFE3E8EF),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: Material(elevation: 4, child: child),
                  ),
                ),
              )
          : null,
      home: ValueListenableBuilder<int>(
        valueListenable: oturumDegisti,
        // Sayaç her değiştiğinde (giriş, çıkış, ayar kaydı) ekran baştan kurulur; yenilemeye gerek kalmaz.
        builder: (_, sayac, ___) =>
            Bulut.girisYapildi ? AnaSayfa(key: ValueKey('ana-$sayac')) : GirisEkrani(key: ValueKey('giris-$sayac')),
      ),
    );
  }
}
