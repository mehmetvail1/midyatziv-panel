import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'bicim.dart';

/// Fatura ve cari ekstresi için A4 PDF. Türkçe harfler için sitenin Roboto yazı tipi gömülür.
/// Bu belge bilgi ve paylaşma amaçlıdır; resmi e-Fatura / e-Arşiv yerine geçmez.

String _tl(dynamic v) => '${para(v).replaceAll('₺', '').trim()} TL';

class _Yazi {
  static pw.Font? normal, kalin;
  static Future<void> yukle() async {
    normal ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-400.ttf'));
    kalin ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-700.ttf'));
  }

  static pw.ThemeData get tema => pw.ThemeData.withFont(base: normal, bold: kalin);
}

pw.Widget _firmaBasligi(Map firma, String belgeAdi, List<String> sag) {
  final satirlar = [
    metin(firma['adres']),
    [metin(firma['telefon']), metin(firma['eposta'])].where((e) => e.isNotEmpty).join('  •  '),
    [metin(firma['vergi_dairesi']), metin(firma['vergi_no'])].where((e) => e.isNotEmpty).join(' / '),
  ].where((e) => e.isNotEmpty);
  return pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    pw.Expanded(
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text(metin(firma['unvan']).isEmpty ? 'Midyatziv' : metin(firma['unvan']),
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        for (final s in satirlar) pw.Text(s, style: const pw.TextStyle(fontSize: 9)),
      ]),
    ),
    pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
      pw.Text(belgeAdi, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      for (final s in sag) pw.Text(s, style: const pw.TextStyle(fontSize: 10)),
    ]),
  ]);
}

pw.Widget _altBilgi(pw.Context c) => pw.Row(children: [
      pw.Text('Bilgi amaçlıdır, e-Fatura yerine geçmez.', style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600)),
      pw.Spacer(),
      pw.Text('Sayfa ${c.pageNumber} / ${c.pagesCount}', style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600)),
    ]);

pw.Widget _tablo(List<String> baslik, List<List<String>> satirlar, Map<int, pw.TableColumnWidth> genislik,
        {Set<int> sagaYasli = const {}}) =>
    pw.TableHelper.fromTextArray(
      headers: baslik,
      data: satirlar,
      columnWidths: genislik,
      headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
      cellStyle: const pw.TextStyle(fontSize: 8),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      cellAlignments: {for (final i in sagaYasli) i: pw.Alignment.centerRight},
      headerAlignments: {for (final i in sagaYasli) i: pw.Alignment.centerRight},
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
    );

pw.Widget _toplamSatiri(String ad, dynamic v, {bool kalin = false}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
        pw.SizedBox(width: 110, child: pw.Text(ad, style: pw.TextStyle(fontSize: kalin ? 11 : 9, fontWeight: kalin ? pw.FontWeight.bold : null))),
        pw.SizedBox(
            width: 90,
            child: pw.Text(_tl(v),
                textAlign: pw.TextAlign.right,
                style: pw.TextStyle(fontSize: kalin ? 11 : 9, fontWeight: kalin ? pw.FontWeight.bold : null))),
      ]),
    );

/// Fatura PDF'i. [f] /api/fatura/{id} cevabı, [firma] firma_oku cevabı.
Future<Uint8List> faturaPdf(Map f, Map firma) async {
  await _Yazi.yukle();
  final d = pw.Document(theme: _Yazi.tema, title: 'Fatura ${metin(f['fisno'])}', author: metin(firma['unvan']));
  final satirlar = (f['satirlar'] as List? ?? []).cast<Map>();
  d.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    footer: _altBilgi,
    build: (c) => [
      _firmaBasligi(firma, metin(f['tur_ad']).isEmpty ? 'Fatura' : metin(f['tur_ad']), [
        'No: ${metin(f['fisno'])}',
        'Tarih: ${tarih(f['tarih'])}',
        if (metin(f['vade']).isNotEmpty && f['nakit_kasa_id'] == null) 'Vade: ${tarih(f['vade'])}',
        if (f['nakit_kasa_id'] != null) 'Peşin',
        if (metin(f['belgeno']).isNotEmpty) 'Belge no: ${metin(f['belgeno'])}',
      ]),
      if (f['iptal'] == true)
        pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6),
            child: pw.Text('İPTAL EDİLDİ', style: pw.TextStyle(color: PdfColors.red, fontWeight: pw.FontWeight.bold))),
      pw.SizedBox(height: 14),
      pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('Sayın', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
          pw.Text(metin(f['cari']), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          if (metin(f['cari_adres']).isNotEmpty) pw.Text(metin(f['cari_adres']), style: const pw.TextStyle(fontSize: 9)),
          if ([metin(f['vergi_dairesi']), metin(f['vergi_no'])].any((e) => e.isNotEmpty))
            pw.Text('Vergi d. / no: ${[metin(f['vergi_dairesi']), metin(f['vergi_no'])].where((e) => e.isNotEmpty).join(' / ')}',
                style: const pw.TextStyle(fontSize: 9)),
        ]),
      ),
      pw.SizedBox(height: 12),
      _tablo(
        ['#', 'Kod', 'Ürün', 'Miktar', 'Birim fiyat', 'İnd. %', 'KDV %', 'Tutar'],
        [
          for (var i = 0; i < satirlar.length; i++)
            [
              '${i + 1}',
              metin(satirlar[i]['kod']),
              metin(satirlar[i]['ad']).isEmpty ? metin(satirlar[i]['aciklama']) : metin(satirlar[i]['ad']),
              '${miktar(satirlar[i]['miktar'])} ${metin(satirlar[i]['birim'])}',
              _tl(satirlar[i]['fiyat']),
              sayiOf(satirlar[i]['indirim_orani']) > 0 ? miktar(satirlar[i]['indirim_orani']) : '',
              miktar(satirlar[i]['kdv_orani']),
              _tl(satirlar[i]['tutar']),
            ]
        ],
        {
          0: const pw.FixedColumnWidth(18), 1: const pw.FlexColumnWidth(1.3), 2: const pw.FlexColumnWidth(3.2),
          3: const pw.FlexColumnWidth(1.4), 4: const pw.FlexColumnWidth(1.4), 5: const pw.FixedColumnWidth(30),
          6: const pw.FixedColumnWidth(30), 7: const pw.FlexColumnWidth(1.5),
        },
        sagaYasli: {3, 4, 5, 6, 7},
      ),
      pw.SizedBox(height: 10),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          _toplamSatiri('Ara toplam', f['brut']),
          if (sayiOf(f['indirim']) > 0) _toplamSatiri('İndirim', -sayiOf(f['indirim'])),
          _toplamSatiri('KDV', f['kdv']),
          pw.Divider(thickness: 0.5),
          _toplamSatiri('Genel toplam', f['net'], kalin: true),
        ]),
      ),
      if ([metin(f['aciklama1']), metin(f['aciklama2'])].any((e) => e.isNotEmpty)) ...[
        pw.SizedBox(height: 12),
        pw.Text('Açıklama: ${[metin(f['aciklama1']), metin(f['aciklama2'])].where((e) => e.isNotEmpty).join(' ')}',
            style: const pw.TextStyle(fontSize: 9)),
      ],
      if (metin(firma['not']).isNotEmpty) ...[
        pw.SizedBox(height: 8),
        pw.Text(metin(firma['not']), style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
      ],
    ],
  ));
  return d.save();
}

/// Cari ekstresi PDF'i. [c] /api/cari/{id} cevabı (ekstre dahil), [v] /api/vade/{id} cevabı.
Future<Uint8List> ekstrePdf(Map c, Map v, Map firma) async {
  await _Yazi.yukle();
  final e = (c['ekstre'] as Map?) ?? const {};
  final satirlar = (e['satirlar'] as List? ?? []).cast<Map>();
  final kalemler = (v['kalemler'] as List? ?? []).cast<Map>();
  final d = pw.Document(theme: _Yazi.tema, title: 'Ekstre ${metin(c['ad'])}', author: metin(firma['unvan']));
  d.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    footer: _altBilgi,
    build: (ctx) => [
      _firmaBasligi(firma, 'Cari Hesap Ekstresi', [
        '${tarih(e['bas'])} - ${tarih(e['bit'])}',
        'Düzenleme: ${tarih(DateTime.now())}',
      ]),
      pw.SizedBox(height: 14),
      pw.Text(metin(c['ad']), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
      pw.Text('Kod: ${metin(c['kod'])}${metin(c['tel1']).isEmpty ? '' : '   Tel: ${metin(c['tel1'])}'}',
          style: const pw.TextStyle(fontSize: 9)),
      pw.SizedBox(height: 10),
      _tablo(
        ['Tarih', 'İşlem', 'Belge', 'Borç', 'Alacak', 'Bakiye'],
        [
          ['', 'Devir', '', '', '', _tl(e['devir'])],
          for (final h in satirlar)
            [
              tarih(h['tarih']),
              metin(h['tur_ad']),
              metin(h['fisno']),
              sayiOf(h['borc']) > 0 ? _tl(h['borc']) : '',
              sayiOf(h['alacak']) > 0 ? _tl(h['alacak']) : '',
              _tl(h['bakiye']),
            ]
        ],
        {
          0: const pw.FixedColumnWidth(55), 1: const pw.FlexColumnWidth(2), 2: const pw.FlexColumnWidth(1.4),
          3: const pw.FlexColumnWidth(1.3), 4: const pw.FlexColumnWidth(1.3), 5: const pw.FlexColumnWidth(1.4),
        },
        sagaYasli: {3, 4, 5},
      ),
      pw.SizedBox(height: 8),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          _toplamSatiri('Güncel bakiye', c['bakiye'], kalin: true),
          if (sayiOf(v['gecikmis']) > 0) _toplamSatiri('Vadesi geçen', v['gecikmis']),
        ]),
      ),
      if (kalemler.isNotEmpty) ...[
        pw.SizedBox(height: 14),
        pw.Text('Ödenmemiş kalemler', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        _tablo(
          ['Belge', 'Tarih', 'Vade', 'Gecikme', 'Tutar', 'Kalan'],
          [
            for (final k in kalemler)
              [
                metin(k['no']).isEmpty ? (k['tur'] == 'acilis' ? 'Devir bakiyesi' : metin(k['tur'])) : metin(k['no']),
                tarih(k['tarih']),
                tarih(k['vade']),
                sayiOf(k['gecikme_gun']) > 0 ? '${miktar(k['gecikme_gun'])} gün' : '',
                _tl(k['tutar']),
                _tl(k['acik']),
              ]
          ],
          {
            0: const pw.FlexColumnWidth(1.6), 1: const pw.FixedColumnWidth(55), 2: const pw.FixedColumnWidth(55),
            3: const pw.FlexColumnWidth(1), 4: const pw.FlexColumnWidth(1.3), 5: const pw.FlexColumnWidth(1.3),
          },
          sagaYasli: {3, 4, 5},
        ),
      ],
    ],
  ));
  return d.save();
}
