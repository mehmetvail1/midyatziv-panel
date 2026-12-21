"""Supabase'de pg_safeupdate açıktır: WHERE'siz DELETE ve UPDATE hata verir ("DELETE requires a WHERE clause").
Yerel test veritabanında bu eklenti olmadığı için SQL dosyaları burada taranır."""
import pathlib
import re
import sys

kok = pathlib.Path(__file__).resolve().parent.parent
hatalar = []
for dosya in sorted(kok.glob("0*.sql")):
    metin = re.sub(r"--[^\n]*", "", dosya.read_text(encoding="utf-8"))
    for m in re.finditer(r"(?is)\b(delete\s+from|update\s+[a-z_%I]+\s+set)\b(.*?);", metin):
        onceki = metin[max(0, m.start() - 12):m.start()].lower()
        if "do " in onceki.split()[-1:] or onceki.rstrip().endswith("do"):
            continue  # insert ... on conflict do update set
        if not re.search(r"(?i)\bwhere\b", m.group(2)):
            satir = metin.count("\n", 0, m.start()) + 1
            hatalar.append(f"{dosya.name}:{satir}: WHERE'siz {m.group(1).split()[0].upper()}: {m.group(0)[:70]!r}")
if hatalar:
    print("\n".join(hatalar))
    sys.exit(1)
print("WHERE denetimi: bütün DELETE ve UPDATE komutlarında WHERE var")
