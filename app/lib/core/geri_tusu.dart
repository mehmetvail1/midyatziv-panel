import 'dart:async';

import 'package:flutter/widgets.dart';

import 'gecmis_stub.dart' if (dart.library.js_interop) 'gecmis_web.dart' as platform;

/// Tarayıcının geri tuşu (ve iPhone'da kaydırarak geri) uygulama içindeki bir önceki ekrana döner.
///
/// Flutter web'in kendi geçmiş yönetimi, geçmiş kaydını sayfa açılırken (kullanıcı dokunmadan)
/// ekler; Safari ve Chrome böyle kayıtları geri tuşunda atladığı için site kapanıyordu.
/// Burada her yeni ekran, dokunuşun hemen ardından tarayıcı geçmişine eklenir.
abstract class TarayiciGecmisi {
  void ekle();
  void geri(int adim);
  void dinle(void Function() geriBasildi);
}

class GeriTusu extends NavigatorObserver {
  GeriTusu(this.gecmis) {
    gecmis.dinle(_tarayicidanGeri);
  }

  /// Web'de gerçek tarayıcı geçmişiyle çalışır; başka yerde (testler) hiçbir şey yapmaz.
  static GeriTusu? kur() {
    final g = platform.tarayiciGecmisi();
    return g == null ? null : GeriTusu(g);
  }

  final TarayiciGecmisi gecmis;

  /// Uygulamadaki ekran (ve açık menü/pencere) sayısı, ana sayfa hariç.
  int _uygulama = 0;

  /// Tarayıcı geçmişinde bizim eklediğimiz kayıt sayısı.
  int _tarayici = 0;

  /// Tarayıcının bize bildireceği, kendi istediğimiz geri gidişler.
  int _beklenenGeri = 0;
  bool _tarayicidanGeliyor = false;
  bool _zamanlandi = false;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null) return; // ilk (ana) ekran
    _uygulama++;
    // Hemen eklenir: dokunuşun içinde eklenen kayıt geri tuşunda atlanmaz.
    if (_uygulama > _tarayici) {
      gecmis.ekle();
      _tarayici++;
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _azalt();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _azalt();

  void _azalt() {
    if (_uygulama == 0) return;
    _uygulama--;
    if (_tarayicidanGeliyor) return; // tarayıcı zaten geri gitti
    // Uygulama içinden kapandı (geri oku, kaydet vb.): tarayıcıyı da geri al. Hemen ardından
    // yeni bir ekran açılırsa (menüden seçip forma geçmek gibi) kayıt yerinde kalır.
    if (_zamanlandi) return;
    _zamanlandi = true;
    Timer(Duration.zero, _esitle);
  }

  void _esitle() {
    _zamanlandi = false;
    final fazla = _tarayici - _uygulama;
    if (fazla > 0) {
      _tarayici -= fazla;
      _beklenenGeri++;
      gecmis.geri(fazla);
    }
  }

  void _tarayicidanGeri() {
    if (_beklenenGeri > 0) {
      _beklenenGeri--; // kendi istediğimiz geri gidiş
      return;
    }
    if (_tarayici > 0) _tarayici--; // tarayıcı bir kayıt geri gitti
    final nav = navigator;
    if (nav == null || _uygulama <= _tarayici) return;
    _tarayicidanGeliyor = true;
    nav.maybePop().whenComplete(() {
      _tarayicidanGeliyor = false;
      if (_uygulama > _tarayici) {
        // Ekran kapanmadı (ör. kapanmayı soran bir pencere): tarayıcı kaydını geri koy.
        gecmis.ekle();
        _tarayici++;
      }
    });
  }
}
