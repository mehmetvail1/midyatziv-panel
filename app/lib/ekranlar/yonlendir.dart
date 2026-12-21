import 'package:flutter/material.dart';

import 'cari_ekranlari.dart';
import 'fatura_ekranlari.dart';
import 'stok_ekranlari.dart';

void stokAc(BuildContext c, int ref, String ad) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => StokDetayEkrani(ref: ref, ad: ad)));

void cariAc(BuildContext c, int ref, String ad) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => CariDetayEkrani(ref: ref, ad: ad)));

void faturaAc(BuildContext c, int ref) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => FaturaDetayEkrani(ref: ref)));

void cariFaturalariAc(BuildContext c, int cariRef, String ad) => Navigator.push(
    c, MaterialPageRoute(builder: (_) => FaturaListeEkrani(cariRef: cariRef, baslik: '$ad - Faturalar')));
