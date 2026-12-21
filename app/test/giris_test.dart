import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ticari_mobil/core/api.dart';
import 'package:ticari_mobil/main.dart';

import 'yardimci.dart';

void main() {
  testWidgets('Giriş ekranı: boş alanlar uyarı verir, sunucuya istek atılmaz', (t) async {
    SharedPreferences.setMockInitialValues({'demo2': false, 'sb_url': 'https://ornek.supabase.co', 'sb_anahtar': 'anahtar'});
    await initializeDateFormatting('tr_TR');
    await Ayarlar.yukle();
    t.view.physicalSize = const Size(400, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const TicariMobil());
    await t.pump();
    expect(find.text('Giriş yap'), findsOneWidget);
    expect(find.text('Midyatziv Panel'), findsOneWidget);
    await t.tap(find.text('Giriş yap'));
    await t.pump();
    expect(find.text('Kullanıcı adı ve şifreyi girin.'), findsOneWidget);
    expect(Bulut.eposta('Midyatziv '), 'midyatziv@ticari.app');
    expect(Bulut.eposta('a@b.com'), 'a@b.com');
  });

  testWidgets('Ayarlardan demo modu açılınca ana sayfaya geçilir', (t) async {
    SharedPreferences.setMockInitialValues({'demo2': false, 'sb_url': 'https://ornek.supabase.co', 'sb_anahtar': 'anahtar'});
    await Ayarlar.yukle();
    await t.pumpWidget(const TicariMobil());
    await t.pump();
    await dokun(t, find.text('Ayarlar / demo modu'));
    await dokun(t, find.byType(Switch).first);
    await dokun(t, find.text('Kaydet'));
    await bekle(t);
    expect(find.text('Demo modu'), findsOneWidget);
    expect(find.text('Stok / Ürünler'), findsOneWidget);
  });

  testWidgets('Ana sayfadan demo modu kapatılınca sayfa yenilemeden giriş ekranına dönülür', (t) async {
    SharedPreferences.setMockInitialValues({'demo2': true, 'sb_url': 'https://ornek.supabase.co', 'sb_anahtar': 'anahtar'});
    await Ayarlar.yukle();
    t.view.physicalSize = const Size(400, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const TicariMobil());
    await bekle(t);
    expect(find.text('Stok / Ürünler'), findsOneWidget);
    await dokun(t, find.byTooltip('Ayarlar'));
    await dokun(t, find.byType(Switch).first);
    // Bulut kütüphanesi testte bulunmayan bir eklentiyi (bağlantı dinleyici) arar; o hata bu testle ilgisiz.
    final eskiHata = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exception is MissingPluginException) return;
      eskiHata?.call(d);
    };
    addTearDown(() => FlutterError.onError = eskiHata);
    await t.runAsync(() async {
      await t.tap(find.text('Kaydet'));
      await Future.delayed(const Duration(seconds: 2));
    });
    await bekle(t);
    expect(find.text('Giriş yap'), findsOneWidget);
    expect(find.text('Stok / Ürünler'), findsNothing);
  });
}
