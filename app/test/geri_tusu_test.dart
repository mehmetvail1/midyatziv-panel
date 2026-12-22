import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ticari_mobil/core/geri_tusu.dart';

/// Tarayıcı geçmişinin taklidi: kayıt yığını ve geri tuşu.
class SahteGecmis implements TarayiciGecmisi {
  int konum = 0; // 0 = sitenin açıldığı kayıt
  int uzunluk = 1;
  void Function()? _dinleyici;
  bool siteKapandi = false;

  @override
  void ekle() {
    konum++;
    uzunluk = konum + 1;
  }

  @override
  void geri(int adim) {
    konum -= adim;
    Future(() => _dinleyici!());
  }

  @override
  void dinle(void Function() geriBasildi) => _dinleyici = geriBasildi;

  void geriTusu() {
    if (konum == 0) {
      siteKapandi = true;
      return;
    }
    konum--;
    _dinleyici!();
  }
}

Widget ekran(String ad, {List<Widget> dugmeler = const []}) => Builder(
      builder: (c) => Scaffold(appBar: AppBar(title: Text(ad)), body: Column(children: dugmeler)),
    );

void main() {
  late SahteGecmis gecmis;
  late GeriTusu geri;

  Future<void> ac(WidgetTester t) async {
    gecmis = SahteGecmis();
    geri = GeriTusu(gecmis);
    await t.pumpWidget(MaterialApp(
      navigatorObservers: [geri],
      home: Builder(
        builder: (c) => Scaffold(
          appBar: AppBar(title: const Text('Ana')),
          body: Column(children: [
            TextButton(
              onPressed: () => Navigator.push(
                c,
                MaterialPageRoute(
                  builder: (c2) => ekran('Cari', dugmeler: [
                    TextButton(
                      onPressed: () => Navigator.push(c2, MaterialPageRoute(builder: (_) => ekran('Detay'))),
                      child: const Text('detay aç'),
                    ),
                    TextButton(
                      onPressed: () async {
                        final s = await showModalBottomSheet<String>(
                          context: c2,
                          builder: (c3) => TextButton(
                            onPressed: () => Navigator.pop(c3, 'form'),
                            child: const Text('form seç'),
                          ),
                        );
                        if (s != null && c2.mounted) {
                          Navigator.push(c2, MaterialPageRoute(builder: (_) => ekran('Form')));
                        }
                      },
                      child: const Text('menü aç'),
                    ),
                  ]),
                ),
              ),
              child: const Text('cari aç'),
            ),
          ]),
        ),
      ),
    ));
  }

  Future<void> bas(WidgetTester t, String yazi) async {
    await t.tap(find.text(yazi));
    await t.pumpAndSettle();
  }

  Future<void> tarayiciGeri(WidgetTester t) async {
    gecmis.geriTusu();
    await t.pumpAndSettle();
  }

  testWidgets('Tarayıcının geri tuşu önceki ekrana döner, site kapanmaz', (t) async {
    await ac(t);
    await bas(t, 'cari aç');
    await bas(t, 'detay aç');
    expect(gecmis.konum, 2);
    await tarayiciGeri(t);
    expect(find.text('Cari'), findsOneWidget);
    expect(find.text('Detay'), findsNothing);
    await tarayiciGeri(t);
    expect(find.text('Ana'), findsOneWidget);
    expect(gecmis.siteKapandi, isFalse);
  });

  testWidgets('Uygulamadaki geri oku tarayıcı geçmişini de geri alır', (t) async {
    await ac(t);
    await bas(t, 'cari aç');
    await bas(t, 'detay aç');
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('Cari'), findsOneWidget);
    expect(gecmis.konum, 1);
    await tarayiciGeri(t);
    expect(find.text('Ana'), findsOneWidget);
    expect(gecmis.konum, 0);
    expect(gecmis.siteKapandi, isFalse);
  });

  testWidgets('Menüden seçip yeni ekran açınca geçmiş kaymaz', (t) async {
    await ac(t);
    await bas(t, 'cari aç');
    await bas(t, 'menü aç');
    expect(gecmis.konum, 2); // açık menü de geri tuşuyla kapanır
    await bas(t, 'form seç');
    await t.pumpAndSettle();
    expect(find.text('Form'), findsOneWidget);
    expect(gecmis.konum, 2);
    await tarayiciGeri(t);
    expect(find.text('Cari'), findsOneWidget);
    await tarayiciGeri(t);
    expect(find.text('Ana'), findsOneWidget);
    expect(gecmis.siteKapandi, isFalse);
  });

  testWidgets('Açık menü geri tuşuyla kapanır', (t) async {
    await ac(t);
    await bas(t, 'cari aç');
    await bas(t, 'menü aç');
    await tarayiciGeri(t);
    expect(find.text('form seç'), findsNothing);
    expect(find.text('Cari'), findsOneWidget);
    expect(gecmis.konum, 1);
  });
}
