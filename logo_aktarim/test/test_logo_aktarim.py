# -*- coding: utf-8 -*-
"""Logo Aktarım testleri. Logo veritabanı yerine Logo tablolarını taklit eden sahte sorgu kullanılır.

Çalıştırma:  python -m unittest discover -s logo_aktarim/test
Örnek çıktıyı yeniden üretmek için:  GUNCELLE=1 python -m unittest discover -s logo_aktarim/test
Üretilen test/ornek_cikti.json site testlerinde ve veritabanı testlerinde de kullanılır.
"""
import datetime
import decimal
import json
import os
import sys
import tempfile
import unittest

KLASOR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(KLASOR))
import logo_aktarim as la  # noqa: E402

D = decimal.Decimal
ORNEK = os.path.join(KLASOR, "ornek_cikti.json")


def sahte_logo(tablolar_var=True, ambar_tablosu=True):
    """Logo GO3 tablolarındaki örnek kayıtları, sorgudaki tablo adına göre döndürür."""
    def sorgu(sql, *params):
        if "/* kontrol */" in sql:
            # Logo'daki toplamlar: 2 aktif ürün, 2 cari, 1 kasa; pasif ürün 999'un stoğu sayılmaz
            return [{"urun": 2, "cari": 2, "kasa": 1, "cari_bakiye": D("-4800.25"), "kasa_bakiye": D("1500.50"),
                     "stok_miktar": D("516"), "barkod": 3, "fiyat": 3}]
        if "OBJECT_ID" in sql:
            return [{"items": 1 if tablolar_var else None, "invoice": 1 if tablolar_var else None}]
        if "sys.tables" in sql:
            return [{"name": "LG_002_ITEMS"}]
        if "L_CAPIWHOUSE" in sql:
            if not ambar_tablosu:
                raise RuntimeError("Invalid object name 'L_CAPIWHOUSE'")
            return [{"no": 0, "ad": "Merkez Depo"}, {"no": 1, "ad": "Mağaza"}]
        if "DISTINCT INVENNO" in sql:
            return [{"no": 0}]
        if "KSCARD" in sql:
            return [{"ref": 1, "kod": "100.01", "ad": "Merkez Kasa", "bakiye": D("1500.50")}]
        if "CLCARD" in sql:
            return [
                {"ref": 10, "kod": "120.001", "ad": "Örnek Market", "tur": 1, "tel1": "0000 000 00 00", "tel2": "",
                 "eposta": None, "adres1": "Çarşı", "adres2": None, "ilce": "Merkez", "sehir": "Ankara",
                 "vergi_dairesi": "Merkez", "vergi_no": "1234567890", "bakiye": D("2500.00")},
                {"ref": 11, "kod": "320.001", "ad": "Örnek Toptancı A.Ş.", "tur": 2, "tel1": None, "tel2": None,
                 "eposta": None, "adres1": None, "adres2": None, "ilce": None, "sehir": "İstanbul",
                 "vergi_dairesi": None, "vergi_no": None, "bakiye": D("-7300.25")},
            ]
        if "_ITEMS" in sql:
            return [
                {"ref": 100, "kod": "CAY-1", "ad": "Çay 1 kg", "grup": "GIDA", "ozel_kod": "", "uretici_kodu": "",
                 "kdv": D("10"), "set_ref": 5},
                {"ref": 101, "kod": "SU-05", "ad": "Su 0,5 L", "grup": "İÇECEK", "ozel_kod": "", "uretici_kodu": "",
                 "kdv": D("20"), "set_ref": 5},
            ]
        if "UNITSETL" in sql:
            return [
                {"ref": 51, "set_ref": 5, "kod": "ADET", "ana": 1, "c1": D("1"), "c2": D("1"), "sira": 1},
                {"ref": 52, "set_ref": 5, "kod": "PAKET", "ana": 0, "c1": D("1"), "c2": D("12"), "sira": 2},
                {"ref": 53, "set_ref": 5, "kod": "KOLI ", "ana": 0, "c1": D("1"), "c2": D("120"), "sira": 3},
            ]
        if "ITMUNITA" in sql:
            # suyun kolisi 24 adet (ürüne özel çevrim)
            return [{"urun": 101, "satir": 53, "c1": D("1"), "c2": D("24")}]
        if "UNITBARCODE" in sql:
            return [
                {"urun": 100, "satir": 51, "barkod": "8690000000011 "},
                {"urun": 100, "satir": 53, "barkod": "8690000000028"},
                {"urun": 101, "satir": 51, "barkod": "8690000000035"},
                {"urun": 101, "satir": 52, "barkod": "8690000000035"},
            ]
        if "PRCLIST" in sql:
            return [
                {"urun": 100, "tip": 2, "liste": "", "birim_ref": 51, "fiyat": D("210"), "kdv_dahil": 1},
                {"urun": 100, "tip": 1, "liste": None, "birim_ref": 51, "fiyat": D("150"), "kdv_dahil": 0},
                {"urun": 101, "tip": 2, "liste": "TOPTAN", "birim_ref": 53, "fiyat": D("110"), "kdv_dahil": 0},
            ]
        if "GNTOTST" in sql:
            return [
                {"urun": 100, "ambar": 0, "miktar": D("36")},
                {"urun": 101, "ambar": 1, "miktar": D("480")},
                {"urun": 999, "ambar": 0, "miktar": D("5")},  # pasif ürün: aktarılmaz
            ]
        raise AssertionError("Beklenmeyen sorgu: " + sql)
    return sorgu


def uret():
    return la.disa_aktar(sahte_logo(), 1, 1, bugun=datetime.date(2026, 12, 21))


def metin(sonuc):
    return json.dumps(sonuc, default=la.json_cevir, ensure_ascii=False, indent=1, sort_keys=True)


class LogoAktarimTesti(unittest.TestCase):
    def test_urun_birimleri_ve_carpanlar(self):
        u = {x["kod"]: x for x in uret()["urunler"]}
        self.assertEqual(u["CAY-1"]["ana_birim"], "ADET")
        self.assertEqual({b["birim"]: b["carpan"] for b in u["CAY-1"]["birimler"]}, {"PAKET": 12, "KOLI": 120})
        self.assertEqual({b["birim"]: b["carpan"] for b in u["SU-05"]["birimler"]}, {"PAKET": 12, "KOLI": 24})

    def test_barkod_ve_fiyatlar(self):
        u = {x["kod"]: x for x in uret()["urunler"]}
        self.assertIn({"birim": "KOLI", "barkod": "8690000000028"}, u["CAY-1"]["barkodlar"])
        self.assertIn({"birim": "ADET", "barkod": "8690000000011"}, u["CAY-1"]["barkodlar"])
        satis = next(f for f in u["CAY-1"]["fiyatlar"] if f["tur"] == "satis")
        self.assertEqual((satis["liste"], satis["birim"], satis["kdv_dahil"]), ("GENEL", "ADET", True))
        self.assertEqual(u["SU-05"]["fiyatlar"][0]["liste"], "TOPTAN")

    def test_stoklar_yalnizca_aktarilan_urunler(self):
        self.assertEqual([s["kod"] for s in uret()["stoklar"]], ["CAY-1", "SU-05"])

    def test_ambar_tablosu_yoksa_stoklardan_bulunur(self):
        s = la.disa_aktar(sahte_logo(ambar_tablosu=False), 1, 1)
        self.assertEqual(s["ambarlar"], [{"no": 0, "ad": "Ambar 0"}])

    def test_yanlis_firma_anlasilir_hata_verir(self):
        with self.assertRaises(SystemExit) as h:
            la.kontrol(sahte_logo(tablolar_var=False), 1, 1)
        self.assertIn("LG_002_ITEMS", str(h.exception))
        la.kontrol(sahte_logo(), 1, 1)

    def test_dosya_utf8_ve_adi(self):
        with tempfile.TemporaryDirectory() as k:
            yol = la.dosyaya_yaz(uret(), k)
            self.assertTrue(yol.endswith("siteye_aktarim_001_01_20261221.json"))
            with open(yol, "rb") as d:
                ham = d.read()
            self.assertFalse(ham.startswith(b"\xef\xbb\xbf"))
            veri = json.loads(ham.decode("utf-8"))
            self.assertEqual(veri["kasalar"][0]["bakiye"], 1500.5)
            self.assertEqual(veri["cariler"][1]["ad"], "Örnek Toptancı A.Ş.")

    def test_yalnizca_okuma_sorgulari(self):
        sorgular = []
        temel = sahte_logo()

        def kaydet(sql, *p):
            sorgular.append(sql)
            return temel(sql, *p)
        la.kontrol(kaydet, 1, 1)
        la.disa_aktar(kaydet, 1, 1)
        for s in sorgular:
            ilk = s.strip().split()[0].upper()
            self.assertEqual(ilk, "SELECT", s)
            for yasak in ("INSERT", "UPDATE", "DELETE", "DROP", "ALTER", "EXEC", "MERGE", "TRUNCATE"):
                self.assertNotIn(yasak + " ", s.upper())

    def test_kontrol_toplamlari_dosyada(self):
        k = uret()["kontrol"]
        self.assertEqual(set(k), {"urun", "cari", "kasa", "cari_bakiye", "kasa_bakiye", "stok_miktar", "barkod", "fiyat"})
        # sahte Logo'nun toplamları aktarılan satırlarla tutarlı olmalı (aksi halde örnek yanlış kurulmuş olur)
        s = uret()
        self.assertEqual(k["cari_bakiye"], sum(c["bakiye"] for c in s["cariler"]))
        self.assertEqual(k["stok_miktar"], sum(x["miktar"] for x in s["stoklar"]))

    def test_ornek_cikti_guncel(self):
        """Site ve veritabanı testlerinin kullandığı örnek dosya bu programın çıktısıyla aynı olmalı."""
        yeni = metin(uret())
        if os.environ.get("GUNCELLE"):
            with open(ORNEK, "w", encoding="utf-8") as d:
                d.write(yeni + "\n")
        with open(ORNEK, encoding="utf-8") as d:
            self.assertEqual(d.read().strip(), yeni)


if __name__ == "__main__":
    unittest.main()
