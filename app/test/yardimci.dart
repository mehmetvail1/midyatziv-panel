import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ticari_mobil/core/api.dart';
import 'package:ticari_mobil/main.dart';

/// Uygulamayı demo modunda (bellekteki örnek verilerle) telefon boyutunda açar.
bool _fontYuklu = false;

/// Testlerde gerçek yazı tipi kullanılır, böylece taşma denetimleri telefondakine yakın olur.
Future<void> _fontYukle() async {
  if (_fontYuklu) return;
  _fontYuklu = true;
  final l = FontLoader('Uygulama');
  for (final w in ['400', '500', '600', '700']) {
    final b = File('assets/fonts/Roboto-$w.ttf').readAsBytesSync();
    l.addFont(Future.value(ByteData.view(b.buffer)));
  }
  await l.load();
}

Future<void> uygulamayiAc(WidgetTester t, {Size boyut = const Size(400, 860)}) async {
  await t.runAsync(_fontYukle);
  t.view.physicalSize = boyut;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({'demo2': true});
  await initializeDateFormatting('tr_TR');
  await Ayarlar.yukle();
  await t.pumpWidget(const TicariMobil());
  await bekle(t);
}

/// Demo veritabanı her çağrıda 200 ms bekler; ekranın oturması için zaman ilerletilir.
Future<void> bekle(WidgetTester t, [int tur = 6]) async {
  for (var i = 0; i < tur; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

/// Uzun ekranlarda öğe henüz çizilmemiş olabilir; bulunana kadar kaydırılır.
Future<void> bul(WidgetTester t, Finder f) async {
  bool yok() {
    try {
      return f.evaluate().isEmpty;
    } catch (_) {
      return true;
    }
  }

  for (final yon in [-300.0, 300.0]) {
    for (var i = 0; i < 15 && yok(); i++) {
      final k = find.byType(Scrollable);
      if (k.evaluate().isEmpty) break;
      await t.drag(k.first, Offset(0, yon), warnIfMissed: false);
      await t.pump();
    }
  }
}

Future<void> dokun(WidgetTester t, Finder f) async {
  // Açık klavye/odak, odaktaki kutuyu görünür tutmak için sayfayı geri kaydırır.
  FocusManager.instance.primaryFocus?.unfocus();
  await t.pump();
  await bul(t, f);
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first);
  await bekle(t);
}

Future<void> geri(WidgetTester t) async {
  final NavigatorState n = t.state(find.byType(Navigator).last);
  n.pop();
  await bekle(t);
}

/// Etiketiyle bulunan metin kutusuna yazar.
Future<void> yaz(WidgetTester t, String etiket, String deger) async {
  final f = find.widgetWithText(TextField, etiket);
  await bul(t, f);
  await t.ensureVisible(f.first);
  await t.enterText(f.first, deger);
  await t.pump();
}

/// Arama kutusuna yazıp aramayı çalıştırır.
Future<void> ara(WidgetTester t, String ipucu, String deger) async {
  final f = find.widgetWithText(TextField, ipucu);
  await t.enterText(f.first, deger);
  await t.testTextInput.receiveAction(TextInputAction.search);
  await bekle(t);
}

/// Demo veritabanına ekran dışından okuma yapar (gerçek zamanlayıcıyla).
Future<dynamic> oku(WidgetTester t, String yol, [Map<String, String?> p = const {}]) =>
    t.runAsync(() => Api.get(yol, p));

Future<dynamic> calistir(WidgetTester t, String fn, Map<String, dynamic> p) => t.runAsync(() => Api.rpc(fn, p));

double sayi(dynamic v) => v is num ? v.toDouble() : double.parse('$v');
