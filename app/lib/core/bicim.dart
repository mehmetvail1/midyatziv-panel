import 'package:intl/intl.dart';

final _para = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);
final _sayi = NumberFormat('#,##0.##', 'tr_TR');
final _tarih = DateFormat('dd.MM.yyyy', 'tr_TR');
final _iso = DateFormat('yyyy-MM-dd');

double sayiOf(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

String para(dynamic v) => _para.format(sayiOf(v));
String miktar(dynamic v) => _sayi.format(sayiOf(v));

DateTime? tarihOf(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  return DateTime.tryParse(v.toString());
}

String saat(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String tarih(dynamic v) {
  final t = tarihOf(v);
  return t == null ? '' : _tarih.format(t);
}

String isoTarih(DateTime t) => _iso.format(t);

String metin(dynamic v) => v == null ? '' : v.toString().trim();
