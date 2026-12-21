# -*- coding: utf-8 -*-
"""
Midyatziv Panel - Logo Aktarım
Logo GO3 Start veritabanını SADECE OKUYARAK ürünleri, birimleri, barkodları, fiyatları,
carileri, kasaları, bakiyeleri ve stokları tek bir dosyaya yazar. Bu dosya web sitesinde
Ayarlar > Logo'dan veri aktar ekranından yüklenir. Logo'da hiçbir kayıt değiştirilmez.
"""
import configparser
import datetime
import decimal
import getpass
import json
import os
import sys

SURUM = "0.6.8"


def taban_klasor():
    if getattr(sys, "frozen", False):
        return os.path.dirname(sys.executable)
    return os.path.dirname(os.path.abspath(__file__))


AYAR_DOSYASI = os.path.join(taban_klasor(), "logo_aktarim.ini")


# ------------------------------------------------------------------ ayarlar --
def sor(soru, varsayilan=""):
    c = input(f"{soru}{f' [{varsayilan}]' if varsayilan else ''}: ").strip()
    return c or varsayilan


def ayarlari_al():
    """logo_aktarim.ini varsa okur; yoksa soruları sorar ve şifre hariç kaydeder."""
    cfg = configparser.ConfigParser()
    if os.path.exists(AYAR_DOSYASI):
        cfg.read(AYAR_DOSYASI, encoding="utf-8")
    else:
        print("İlk çalıştırma: Logo'nun veritabanı bilgileri soruluyor (Enter = köşeli parantezdeki değer).")
        cfg["veritabani"] = {
            "sunucu": sor("SQL sunucusu (ör. localhost, .\\SQLEXPRESS)", "localhost"),
            "veritabani": sor("Logo veritabanının adı", "GO3"),
            "surucu": "SQL Server",
        }
        windows = sor("Windows oturumuyla bağlanılsın mı? (E/H)", "E").upper().startswith("E")
        cfg["veritabani"]["windows_dogrulama"] = "yes" if windows else "no"
        if not windows:
            cfg["veritabani"]["kullanici"] = sor("SQL kullanıcı adı", "sa")
        cfg["logo"] = {"firma": sor("Logo firma numarası (001 için 1)", "1"),
                       "donem": sor("Logo dönem numarası (01 için 1)", "1")}
        with open(AYAR_DOSYASI, "w", encoding="utf-8") as d:
            cfg.write(d)
        print(f"Ayarlar kaydedildi: {AYAR_DOSYASI} (şifre kaydedilmez)\n")
    v = cfg["veritabani"]
    if not v.getboolean("windows_dogrulama", fallback=False) and not v.get("sifre", "").strip():
        v["sifre"] = getpass.getpass(f"SQL şifresi ({v.get('kullanici', 'sa')}): ")
    return cfg


def baglanti_metni(cfg):
    v = cfg["veritabani"]
    surucu = v.get("surucu", "SQL Server")
    parca = [f"DRIVER={{{surucu}}}", f"SERVER={v.get('sunucu', 'localhost')}", f"DATABASE={v.get('veritabani', 'GO3')}"]
    if v.getboolean("windows_dogrulama", fallback=False):
        parca.append("Trusted_Connection=yes")
    else:
        parca += [f"UID={v.get('kullanici', 'sa')}", f"PWD={v.get('sifre', '')}"]
    if "18" in surucu:
        parca.append("TrustServerCertificate=yes")
    return ";".join(parca)


def sorgu_olustur(baglanti):
    """Yalnızca okuma yapan sorgu fonksiyonu döndürür."""
    cur = baglanti.cursor()
    # Logo'yu kilitlememek için kirli okuma (NOLOCK ile aynı etki)
    cur.execute("SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED")

    def sorgu(sql, *params):
        cur.execute(sql, *params)
        if cur.description is None:
            return []
        adlar = [d[0] for d in cur.description]
        return [dict(zip(adlar, r)) for r in cur.fetchall()]

    return sorgu


# ------------------------------------------------------------------ aktarım --
BAKIYE_SQL = ("ISNULL((SELECT SUM(CASE WHEN L.SIGN=0 THEN L.AMOUNT ELSE -L.AMOUNT END) "
              "FROM {cl} L WHERE L.CLIENTREF=C.LOGICALREF AND L.CANCELLED=0),0)")


def tablolar(firma, donem):
    return (lambda ad: f"LG_{firma:03d}_{ad}"), (lambda ad: f"LG_{firma:03d}_{donem:02d}_{ad}")


def kontrol(sorgu, firma, donem):
    """Firma ve dönem tabloları yoksa anlaşılır bir hata verir."""
    T, P = tablolar(firma, donem)
    t = sorgu("SELECT OBJECT_ID(?) AS items, OBJECT_ID(?) AS invoice", T("ITEMS"), P("INVOICE"))
    if t and t[0]["items"] and t[0]["invoice"]:
        return
    firmalar = [r["name"] for r in sorgu("SELECT name FROM sys.tables WHERE name LIKE 'LG[_]___[_]ITEMS' ORDER BY name")]
    raise SystemExit(f"Firma {firma:03d} / dönem {donem:02d} tabloları bulunamadı. logo_aktarim.ini'deki firma/donem "
                     f"değerlerini kontrol edin. Veritabanında bulunan firmalar: {', '.join(firmalar) or '-'}")


AKTIF_URUN = "I.CARDTYPE NOT IN (20,21,22) AND I.ACTIVE=0"
AKTIF_CARI = "C.CARDTYPE<>22 AND C.ACTIVE=0"
BORC_ALACAK = "ISNULL(SUM(CASE WHEN L.SIGN=0 THEN L.AMOUNT ELSE -L.AMOUNT END),0)"


def logo_toplamlari(sorgu, firma, donem):
    """Kontrol raporu için Logo'daki toplamlar. Aktarılan satırlardan değil, Logo'dan ayrı sorgularla
    okunur; site aktarımdan sonra kendi toplamlarını bunlarla karşılaştırır."""
    T, P = tablolar(firma, donem)
    r = sorgu(f"""SELECT
        (SELECT COUNT(*) FROM {T('ITEMS')} I WHERE {AKTIF_URUN}) AS urun,
        (SELECT COUNT(*) FROM {T('CLCARD')} C WHERE {AKTIF_CARI}) AS cari,
        (SELECT COUNT(*) FROM {T('KSCARD')} K WHERE K.ACTIVE=0) AS kasa,
        (SELECT {BORC_ALACAK} FROM {P('CLFLINE')} L JOIN {T('CLCARD')} C ON C.LOGICALREF=L.CLIENTREF
           WHERE L.CANCELLED=0 AND {AKTIF_CARI}) AS cari_bakiye,
        (SELECT {BORC_ALACAK} FROM {P('KSLINES')} L JOIN {T('KSCARD')} K ON K.LOGICALREF=L.CARDREF
           WHERE L.CANCELLED=0 AND K.ACTIVE=0) AS kasa_bakiye,
        (SELECT ISNULL(SUM(S.ONHAND),0) FROM {P('GNTOTST')} S JOIN {T('ITEMS')} I ON I.LOGICALREF=S.STOCKREF
           WHERE S.INVENNO>=0 AND {AKTIF_URUN}) AS stok_miktar,
        (SELECT COUNT(DISTINCT LTRIM(RTRIM(B.BARCODE))) FROM {T('UNITBARCODE')} B
           JOIN {T('ITEMS')} I ON I.LOGICALREF=B.ITEMREF WHERE LTRIM(RTRIM(B.BARCODE))<>'' AND {AKTIF_URUN}) AS barkod,
        (SELECT COUNT(*) FROM {T('PRCLIST')} F JOIN {T('ITEMS')} I ON I.LOGICALREF=F.CARDREF
           WHERE F.ACTIVE=0 AND F.PTYPE IN (1,2) AND {AKTIF_URUN}) AS fiyat /* kontrol */""")
    return r[0] if r else {}


def disa_aktar(sorgu, firma, donem, bugun=None):
    """Logo'daki kartları, birimleri, fiyatları, bakiyeleri ve stokları tek sözlükte toplar."""
    T, P = tablolar(firma, donem)
    sonuc = {"kaynak": "Logo", "firma": firma, "donem": donem, "tarih": bugun or datetime.date.today()}
    try:
        amb = sorgu("SELECT NR AS no, NAME AS ad FROM L_CAPIWHOUSE WHERE FIRMNR=? ORDER BY NR", firma)
    except Exception:  # noqa: BLE001  (eski sürümlerde tablo olmayabilir)
        amb = []
    if not amb:
        amb = [{"no": r["no"], "ad": f"Ambar {r['no']}"} for r in sorgu(
            f"SELECT DISTINCT INVENNO AS no FROM {P('GNTOTST')} WHERE INVENNO>=0")]
    sonuc["ambarlar"] = amb or [{"no": 0, "ad": "Merkez"}]

    sonuc["kasalar"] = sorgu(
        f"""SELECT K.LOGICALREF AS ref, K.CODE AS kod, K.NAME AS ad,
              ISNULL((SELECT SUM(CASE WHEN L.SIGN=0 THEN L.AMOUNT ELSE -L.AMOUNT END)
                      FROM {P('KSLINES')} L WHERE L.CARDREF=K.LOGICALREF AND L.CANCELLED=0),0) AS bakiye
            FROM {T('KSCARD')} K WHERE K.ACTIVE=0""")

    sonuc["cariler"] = sorgu(
        f"""SELECT C.LOGICALREF AS ref, C.CODE AS kod, C.DEFINITION_ AS ad,
              CASE WHEN C.CARDTYPE IN (1,2,3) THEN C.CARDTYPE ELSE 3 END AS tur,
              C.TELNRS1 AS tel1, C.TELNRS2 AS tel2, C.EMAILADDR AS eposta, C.ADDR1 AS adres1, C.ADDR2 AS adres2,
              C.TOWN AS ilce, C.CITY AS sehir, C.TAXOFFICE AS vergi_dairesi, C.TAXNR AS vergi_no,
              {BAKIYE_SQL.format(cl=P('CLFLINE'))} AS bakiye
            FROM {T('CLCARD')} C WHERE C.CARDTYPE<>22 AND C.ACTIVE=0""")

    urunler = sorgu(
        f"""SELECT I.LOGICALREF AS ref, I.CODE AS kod, I.NAME AS ad, I.STGRPCODE AS grup, I.SPECODE AS ozel_kod,
              I.PRODUCERCODE AS uretici_kodu, I.VAT AS kdv, I.UNITSETREF AS set_ref
            FROM {T('ITEMS')} I WHERE I.CARDTYPE NOT IN (20,21,22) AND I.ACTIVE=0""")
    # birim setleri: 1 birim = CONVFACT2 / CONVFACT1 ana birim
    setler = {}
    for r in sorgu(f"""SELECT LOGICALREF AS ref, UNITSETREF AS set_ref, CODE AS kod, MAINUNIT AS ana,
                         CONVFACT1 AS c1, CONVFACT2 AS c2, LINENR AS sira FROM {T('UNITSETL')}"""):
        setler.setdefault(r["set_ref"], []).append(r)
    satir_kodu = {r["ref"]: r["kod"] for l in setler.values() for r in l}
    ozel = {}
    try:
        for r in sorgu(f"SELECT ITEMREF AS urun, UNITLINEREF AS satir, CONVFACT1 AS c1, CONVFACT2 AS c2 FROM {T('ITMUNITA')}"):
            ozel[(r["urun"], r["satir"])] = r
    except Exception:  # noqa: BLE001  (ürüne özel çevrim tablosu olmayabilir)
        pass
    barkod = {}
    for r in sorgu(f"SELECT ITEMREF AS urun, UNITLINEREF AS satir, BARCODE AS barkod FROM {T('UNITBARCODE')} WHERE BARCODE<>''"):
        barkod.setdefault(r["urun"], []).append({"birim": satir_kodu.get(r["satir"]), "barkod": r["barkod"].strip()})
    fiyat = {}
    for r in sorgu(f"""SELECT CARDREF AS urun, PTYPE AS tip, CODE AS liste, UOMREF AS birim_ref, PRICE AS fiyat,
                         INCVAT AS kdv_dahil FROM {T('PRCLIST')} WHERE ACTIVE=0 AND PTYPE IN (1,2)"""):
        fiyat.setdefault(r["urun"], []).append({
            "tur": "alis" if r["tip"] == 1 else "satis", "liste": (r["liste"] or "GENEL").strip() or "GENEL",
            "birim": satir_kodu.get(r["birim_ref"]), "fiyat": r["fiyat"], "kdv_dahil": bool(r["kdv_dahil"])})

    def f(v):
        return float(v or 0)

    for u in urunler:
        satirlar = sorted(setler.get(u.pop("set_ref"), []), key=lambda x: (x["sira"] or 0))
        ana = next((x for x in satirlar if x["ana"]), satirlar[0] if satirlar else None)
        u["ana_birim"] = (ana["kod"] if ana else "ADET").strip().upper()
        u["birimler"] = []
        for x in satirlar:
            o = ozel.get((u["ref"], x["ref"]))
            c1, c2 = (f(o["c1"]), f(o["c2"])) if o else (f(x["c1"]), f(x["c2"]))
            carpan = c2 / c1 if c1 else 1
            if x["kod"].strip().upper() != u["ana_birim"] and carpan > 0:
                u["birimler"].append({"birim": x["kod"].strip().upper(), "carpan": carpan,
                                      "ic_birim": u["ana_birim"], "ic_adet": carpan})
        u["barkodlar"] = [{"birim": (b["birim"] or u["ana_birim"]).strip().upper(), "barkod": b["barkod"]}
                          for b in barkod.get(u["ref"], [])]
        u["fiyatlar"] = [dict(p, birim=(p["birim"] or u["ana_birim"]).strip().upper()) for p in fiyat.get(u["ref"], [])]
    sonuc["urunler"] = urunler

    sonuc["kontrol"] = logo_toplamlari(sorgu, firma, donem)
    kodlar = {u["ref"]: u["kod"] for u in urunler}
    sonuc["stoklar"] = [{"kod": kodlar[r["urun"]], "ambar": r["ambar"], "miktar": r["miktar"]}
                        for r in sorgu(f"""SELECT STOCKREF AS urun, INVENNO AS ambar, ONHAND AS miktar
                                           FROM {P('GNTOTST')} WHERE INVENNO>=0 AND ONHAND<>0""")
                        if r["urun"] in kodlar]
    return sonuc


def json_cevir(o):
    if isinstance(o, decimal.Decimal):
        return float(o)
    if isinstance(o, (datetime.datetime, datetime.date)):
        return o.isoformat()
    if isinstance(o, bytes):
        return o.hex()
    return str(o)


def dosyaya_yaz(sonuc, klasor):
    ad = f"siteye_aktarim_{sonuc['firma']:03d}_{sonuc['donem']:02d}_{json_cevir(sonuc['tarih']).replace('-', '')}.json"
    yol = os.path.join(klasor, ad)
    with open(yol, "w", encoding="utf-8") as d:
        json.dump(sonuc, d, default=json_cevir, ensure_ascii=False)
    return yol


# ------------------------------------------------------------------- başlat --
def main():
    print("=" * 60)
    print(f" Midyatziv Panel - Logo Aktarım {SURUM}")
    print(" Logo veritabanı yalnızca okunur, hiçbir kayıt değiştirilmez.")
    print("=" * 60)
    try:
        import pyodbc

        cfg = ayarlari_al()
        firma, donem = cfg.getint("logo", "firma", fallback=1), cfg.getint("logo", "donem", fallback=1)
        print(f"Logo'ya bağlanılıyor (firma {firma:03d}, dönem {donem:02d})...")
        with pyodbc.connect(baglanti_metni(cfg), timeout=15, autocommit=True) as baglanti:
            sorgu = sorgu_olustur(baglanti)
            kontrol(sorgu, firma, donem)
            print("Veriler okunuyor...")
            sonuc = disa_aktar(sorgu, firma, donem)
        yol = dosyaya_yaz(sonuc, taban_klasor())
        print()
        print(f"  {len(sonuc['urunler'])} ürün, {len(sonuc['cariler'])} cari, {len(sonuc['kasalar'])} kasa, "
              f"{len(sonuc['stoklar'])} stok kaydı")
        print(f"  Dosya: {yol}")
        print()
        print("Şimdi web sitesinde Ayarlar > Logo'dan veri aktar ekranında bu dosyayı seçip")
        print("\"Buluta aktar\" düğmesine basın.")
        if os.name == "nt":
            os.startfile(os.path.dirname(yol))  # dosyanın olduğu klasörü açar
    except SystemExit as e:
        print("\nHATA:", e)
    except Exception as e:  # noqa: BLE001
        print("\nHATA:", e)
        print("Sunucu adı, veritabanı adı, kullanıcı ve şifreyi kontrol edin. Ayarları değiştirmek için")
        print(f"{AYAR_DOSYASI} dosyasını silip programı yeniden çalıştırabilirsiniz.")
    input("\nKapatmak için Enter'a basın...")


if __name__ == "__main__":
    main()
