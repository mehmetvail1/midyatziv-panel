import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ticari_mobil/core/yetki.dart';

import 'yardimci.dart';

/// Yönetici paneli ve kullanıcı kısıtları (demo veritabanıyla).
void main() {
  setUp(() => Yetki.demoRol = 'admin');
  tearDown(() {
    Yetki.demoRol = 'kullanici';
    Yetki.rol = 'admin';
    Yetki.izinler = const {};
  });

  testWidgets('Yönetici kullanıcı izinlerini değiştirir, şifre belirler, günlüğü görür', (t) async {
    await uygulamayiAc(t);
    await dokun(t, find.text('Yönetim'));
    expect(find.text('admin@ticari.app'), findsOneWidget);
    expect(find.text('kullanici@ticari.app'), findsOneWidget);
    // Yönetici hesabında izin anahtarı yok
    expect(find.text('Fatura silebilir'), findsOneWidget);

    await dokun(t, find.text('Fatura silebilir'));
    expect(find.text('Kaydedildi'), findsOneWidget);
    final k = ((await calistir(t, 'yonetim_kullanicilar', {})) as List).firstWhere((x) => x['rol'] == 'kullanici');
    expect(k['izinler']['fatura_sil'], false);

    await dokun(t, find.text('Siteye girebilir'));
    expect(find.text('Girişi kapatılsın mı?'), findsOneWidget);
    await dokun(t, find.text('Kapat'));
    expect(find.text('Giriş kapalı'), findsOneWidget);
    await dokun(t, find.text('Siteye girebilir'));
    expect(find.text('Giriş kapalı'), findsNothing);

    await dokun(t, find.text('Şifresini değiştir'));
    await t.enterText(find.widgetWithText(TextField, 'Yeni şifre (en az 8 karakter)'), 'kisa');
    await t.enterText(find.widgetWithText(TextField, 'Yeni şifre (tekrar)'), 'kisa');
    await t.tap(find.text('Değiştir'));
    await t.pump();
    expect(find.text('Şifre en az 8 karakter olmalı.'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Yeni şifre (en az 8 karakter)'), 'Dukkan2026!');
    await t.enterText(find.widgetWithText(TextField, 'Yeni şifre (tekrar)'), 'Dukkan2026!');
    await t.tap(find.text('Değiştir'));
    await bekle(t);
    expect(find.textContaining('Şifre değiştirildi'), findsOneWidget);

    await dokun(t, find.text('İşlem günlüğü'));
    expect(find.textContaining('Kullanıcı şifre değişti'), findsOneWidget);
    expect(find.textContaining('giriş kapalı'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Kullanıcı yönetim, yedek ve izni kapalı işlemleri görmez', (t) async {
    await uygulamayiAc(t);
    Yetki.rol = 'kullanici';
    Yetki.izinler = {'fatura_iptal': false, 'fatura_sil': false, 'fiyat_degistir': false};
    await geriVeYenile(t);
    expect(find.text('Yönetim'), findsNothing);
    expect(find.text('Yedekleme'), findsNothing);

    await dokun(t, find.text('Satış Faturaları'));
    await dokun(t, find.byType(ListTile).first);
    await dokun(t, find.byType(PopupMenuButton<String>));
    expect(find.text('Düzenle'), findsOneWidget);
    expect(find.text('İptal et'), findsNothing);
    expect(find.text('Sil'), findsNothing);
    await geri(t);
    await geri(t);
    await geri(t);

    await dokun(t, find.text('Stok / Ürünler'));
    await dokun(t, find.byType(ListTile).first);
    await dokun(t, find.byTooltip('Ürün kartını düzenle'));
    await bul(t, find.text('Fiyat değiştirme yetkiniz yok; fiyatları yönetici değiştirir.'));
    expect(find.text('Fiyat değiştirme yetkiniz yok; fiyatları yönetici değiştirir.'), findsOneWidget);
    final satis = find.byWidgetPredicate((w) => w is TextField && (w.decoration?.labelText ?? '').startsWith('Satış'));
    await bul(t, satis);
    expect(t.widget<TextField>(satis.first).enabled, isFalse);
    expect(t.takeException(), isNull);
  });
}

/// Ana sayfayı yeniden çizer (yetki değişince kutular güncellensin).
Future<void> geriVeYenile(WidgetTester t) async {
  final s = t.state<State>(find.byWidgetPredicate((w) => w.runtimeType.toString() == 'AnaSayfa'));
  // ignore: invalid_use_of_protected_member
  s.setState(() {});
  await bekle(t);
}
