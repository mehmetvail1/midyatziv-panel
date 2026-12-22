import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:web/web.dart' as web;

import 'geri_tusu.dart';

class _WebGecmisi implements TarayiciGecmisi {
  _WebGecmisi() {
    // Flutter'ın kendi geçmiş yönetimi kapatılır; geçmişi GeriTusu yönetir.
    ui_web.urlStrategy = null;
  }

  @override
  void ekle() => web.window.history.pushState({'midyatziv': true}.jsify(), '');

  @override
  void geri(int adim) => web.window.history.go(-adim);

  @override
  void dinle(void Function() geriBasildi) {
    web.window.addEventListener('popstate', ((web.Event _) => geriBasildi()).toJS);
  }
}

TarayiciGecmisi? tarayiciGecmisi() => _WebGecmisi();
