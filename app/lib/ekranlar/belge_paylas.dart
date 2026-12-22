import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// PDF belge için yazdır / indir / paylaş seçenekleri. Site kendiliğinden kimseye bir şey göndermez:
/// paylaşma ve WhatsApp, kullanıcının kendi telefonundaki veya bilgisayarındaki uygulamayla yapılır.
class BelgeIslemleri {
  /// Testlerde gerçek yazdırma / paylaşma yerine geçer.
  static Future<void> Function(String islem, Uint8List pdf, String dosyaAdi)? testIcin;

  /// WhatsApp için telefon: 0532 123 45 67 / +90 532... / 532... -> 905321234567. Uygun değilse boş.
  static String whatsappNo(String? tel) {
    var d = (tel ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (d.startsWith('00')) d = d.substring(2);
    if (d.length == 11 && d.startsWith('0')) d = '9$d';
    if (d.length == 10 && d.startsWith('5')) d = '90$d';
    return d.length >= 11 && d.length <= 15 ? d : '';
  }

  static Uri whatsappAdresi(String mesaj, {String? tel}) {
    final no = whatsappNo(tel);
    // boşluk %20 olarak yazılır ("+" bazı telefonlarda mesajda aynen görünür)
    return Uri.parse('https://wa.me/$no?text=${Uri.encodeComponent(mesaj)}');
  }
}

/// [olustur] PDF'i hazırlar (firma bilgisi vb. okunarak). [whatsappMesaj] verilirse WhatsApp seçeneği çıkar.
Future<void> belgeSecenekleri(
  BuildContext context, {
  required String baslik,
  required String dosyaAdi,
  required Future<Uint8List> Function() olustur,
  String? whatsappMesaj,
  String? telefon,
}) async {
  // PDF menü açılırken hazırlanır: telefonda paylaş menüsü dokunuştan hemen sonra açılmalı,
  // beklerse tarayıcı paylaşmaya izin vermez.
  final hazir = olustur();
  hazir.ignore();
  final secim = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(baslik, style: Theme.of(c).textTheme.titleMedium),
        ),
        ListTile(
          leading: const Icon(Icons.print),
          title: const Text('Yazdır'),
          onTap: () => Navigator.pop(c, 'yazdir'),
        ),
        ListTile(
          leading: const Icon(Icons.picture_as_pdf),
          title: const Text('PDF indir'),
          onTap: () => Navigator.pop(c, 'indir'),
        ),
        ListTile(
          leading: const Icon(Icons.share),
          title: const Text('PDF paylaş'),
          subtitle: const Text('Telefonda WhatsApp, e-posta vb. seçilir'),
          onTap: () => Navigator.pop(c, 'paylas'),
        ),
        if (whatsappMesaj != null)
          ListTile(
            leading: const Icon(Icons.chat, color: Color(0xFF25D366)),
            title: const Text('WhatsApp ile PDF gönder'),
            subtitle: const Text('Paylaş menüsünden WhatsApp ve kişi seçilir'),
            onTap: () => Navigator.pop(c, 'whatsapp'),
          ),
      ]),
    ),
  );
  if (secim == null || !context.mounted) return;
  final mesaj = ScaffoldMessenger.of(context);
  void yaz(String m) => mesaj
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Uint8List pdf;
  try {
    pdf = await hazir;
  } catch (e) {
    yaz('Belge hazırlanamadı: $e');
    return;
  }
  final waAdresi =
      whatsappMesaj == null ? null : BelgeIslemleri.whatsappAdresi(whatsappMesaj, tel: telefon);
  if (BelgeIslemleri.testIcin != null) {
    await BelgeIslemleri.testIcin!(secim == 'whatsapp' ? 'whatsapp:$waAdresi' : secim, pdf, dosyaAdi);
    return;
  }
  try {
    switch (secim) {
      case 'yazdir':
        await Printing.layoutPdf(onLayout: (_) async => pdf, name: dosyaAdi);
      case 'indir':
        await Printing.sharePdf(bytes: pdf, filename: dosyaAdi);
      case 'paylas':
        if (!await _dosyaPaylas(pdf, dosyaAdi, baslik)) {
          await Printing.sharePdf(bytes: pdf, filename: dosyaAdi);
          yaz('Bu tarayıcı paylaşmayı desteklemiyor; PDF indirildi, oradan gönderebilirsiniz.');
        }
      case 'whatsapp':
        // WhatsApp bağlantısı dosya taşıyamaz; PDF telefonun paylaş menüsüyle gönderilir.
        if (!await _dosyaPaylas(pdf, dosyaAdi, baslik)) {
          // Bilgisayar: PDF indirilir, WhatsApp özet mesajla açılır, dosya ataçla eklenir.
          await Printing.sharePdf(bytes: pdf, filename: dosyaAdi);
          await launchUrl(waAdresi!, mode: LaunchMode.externalApplication);
          yaz('PDF indirildi. WhatsApp açıldı; indirilen dosyayı ataç düğmesiyle ekleyin.');
        }
    }
  } catch (e) {
    yaz('İşlem yapılamadı: $e');
  }
}

/// Telefonun paylaş menüsünü PDF dosyasıyla açar. Tarayıcı dosya paylaşamıyorsa false döner.
// Metin eklenmez: iPhone'da metin ile dosya birlikte verilince WhatsApp bazen yalnız metni alıyor.
Future<bool> _dosyaPaylas(Uint8List pdf, String dosyaAdi, String baslik) async {
  try {
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(pdf, name: dosyaAdi, mimeType: 'application/pdf')],
      fileNameOverrides: [dosyaAdi],
      title: baslik,
      downloadFallbackEnabled: false,
    ));
    return true; // paylaşıldı ya da kullanıcı vazgeçti
  } catch (_) {
    return false;
  }
}
