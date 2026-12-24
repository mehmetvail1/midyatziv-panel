-- Ticari Mobil veritabanı testleri. Gerçek Supabase'de ÇALIŞTIRMAYIN: test verisi ekler.
-- calistir.sh boş bir test veritabanında çalıştırır. Uygulamadaki test/mantik_test.dart
-- aynı senaryoyu demo veritabanıyla dener; sonuçlar aynı olmalıdır.
\set ON_ERROR_STOP 1
\set QUIET 1

create or replace function public.test_esit(ad text, beklenen numeric, gercek numeric) returns void
language plpgsql as $$
begin
  if gercek is distinct from beklenen then
    raise exception 'TEST BAŞARISIZ: % — beklenen %, gelen %', ad, beklenen, gercek;
  end if;
  raise notice 'tamam: %', ad;
end $$;
create or replace function public.test_hata(ad text, sorgu text, beklenen_metin text) returns void
language plpgsql as $$
begin
  begin
    execute sorgu;
  exception when others then
    if sqlerrm not ilike '%' || beklenen_metin || '%' then
      raise exception 'TEST BAŞARISIZ: % — beklenmeyen hata: %', ad, sqlerrm;
    end if;
    raise notice 'tamam: % (%)', ad, sqlerrm;
    return;
  end;
  raise exception 'TEST BAŞARISIZ: % — hata bekleniyordu', ad;
end $$;
grant execute on function public.test_esit, public.test_hata to authenticated, anon;

-- Yönetici olarak çalış (06_yonetim.sql'den sonra eski yetkili hesap "kullanıcı" olur; aşağıda ayrıca denenir)
set role authenticated;
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false) \g /dev/null
select test_esit('sürüm', 2, api_surum());
select test_esit('yetkili_mi', 1, yetkili_mi()::int);

select urun_kaydet('{"kod":"U1","ad":"Ürün 1","kdv":20,"ana_birim":"adet",
 "birimler":[{"birim":"ADET","barkod":"111"},{"birim":"PAKET","carpan":12,"ic_birim":"ADET","ic_adet":12,"barkod":"222"},
             {"birim":"KOLI","carpan":120,"ic_birim":"PAKET","ic_adet":10,"barkod":"333"}],
 "fiyatlar":[{"tur":"satis","liste":"GENEL","birim":"ADET","fiyat":10}]}'::jsonb) as urun \gset
select cari_kaydet('{"kod":"C1","ad":"Müşteri 1","tur":1}') as musteri \gset
select cari_kaydet('{"kod":"T1","ad":"Tedarikçi 1","tur":2}') as tedarikci \gset
select kasa_ekle('K1', 'Merkez kasa') as kasa \gset

-- Alış 5 KOLI × 600
select fatura_kaydet(jsonb_build_object('tur',1,'tarih',current_date,'cari_id',:tedarikci,'satirlar',
  jsonb_build_array(jsonb_build_object('urun_id',:urun,'birim','KOLI','miktar',5,'fiyat',600)))) as alis \gset
select test_esit('alış sonrası stok (ADET)', 600, _stok(:urun));
select test_esit('tedarikçi bakiyesi', -3600, _cari_bakiye(:tedarikci));

-- Peşin satış: 2 PAKET × 120 %10 indirim + 3 ADET × 10
select fatura_kaydet(jsonb_build_object('tur',8,'tarih',current_date,'cari_id',:musteri,'nakit_kasa_id',:kasa,'satirlar',
  jsonb_build_array(jsonb_build_object('urun_id',:urun,'birim','PAKET','miktar',2,'fiyat',120,'indirim_orani',10),
                    jsonb_build_object('urun_id',:urun,'birim','ADET','miktar',3,'fiyat',10)))) as satis \gset
select test_esit('satış net', 295.20, (select net from fatura where id = :satis));
select test_esit('satış sonrası stok', 573, _stok(:urun));
select test_esit('peşin satışta müşteri bakiyesi', 0, _cari_bakiye(:musteri));
select test_esit('kasa', 295.20, (select sum(giris - cikis) from kasa_hareket where kasa_id = :kasa));

-- KDV dahil perakende: 5 ADET × 12
select fatura_kaydet(jsonb_build_object('tur',7,'tarih',current_date,'cari_id',:musteri,'kdv_dahil',true,'satirlar',
  jsonb_build_array(jsonb_build_object('urun_id',:urun,'birim','ADET','miktar',5,'fiyat',12)))) as perakende \gset
select test_esit('KDV dahil net', 60, (select net from fatura where id = :perakende));
select test_esit('KDV dahil kdv', 10, (select kdv from fatura where id = :perakende));
select fatura_sil(:perakende);
select test_esit('silinen fatura stoğu geri verir', 573, _stok(:urun));

-- Düzenleme: satış 1 KOLI
select fatura_kaydet(jsonb_build_object('id',:satis,'tur',8,'tarih',current_date,'cari_id',:musteri,'nakit_kasa_id',:kasa,'satirlar',
  jsonb_build_array(jsonb_build_object('urun_id',:urun,'birim','KOLI','miktar',1,'fiyat',1200)))) \g /dev/null
select test_esit('düzenleme sonrası stok', 480, _stok(:urun));
select test_esit('düzenleme sonrası kasa hareketi tek', 1, (select count(*) from kasa_hareket where fatura_id = :satis));

-- İptal: listede kalır, toplama girmez
select test_esit('iptal öncesi liste toplamı', 1, (api_fatura_liste('',0,'satis')->'toplam'->>'adet')::numeric);
select fatura_iptal(:satis);
select test_esit('iptal sonrası stok', 600, _stok(:urun));
select test_esit('iptal sonrası kasa', 0, (select coalesce(sum(giris - cikis), 0) from kasa_hareket where kasa_id = :kasa));
select test_esit('iptal listede görünür', 1, jsonb_array_length(jsonb_path_query_array(api_fatura_liste('',0,'satis'), '$.kayitlar[*] ? (@.iptal == true)')));
select test_esit('iptal toplama girmez', 0, (api_fatura_liste('',0,'satis')->'toplam'->>'adet')::numeric);
select test_hata('iptal fatura düzenlenemez', format('select fatura_kaydet(%L)', jsonb_build_object('id',:satis,'tur',8,'tarih',current_date,'cari_id',:musteri,'satirlar',jsonb_build_array(jsonb_build_object('urun_id',:urun,'miktar',1)))), 'iptal');

-- Tahsilat: düzeltme tek hareket bırakır, silme geri alır
select kasa_islem_kaydet(jsonb_build_object('tur','tahsilat','kasa_id',:kasa,'cari_id',:musteri,'tarih',current_date,'tutar',100)) as kh \gset
select kasa_islem_kaydet(jsonb_build_object('id',:kh,'tur','tahsilat','kasa_id',:kasa,'cari_id',:musteri,'tarih',current_date,'tutar',150)) as kh2 \gset
select test_esit('tahsilat düzeltme bakiyesi', -150, _cari_bakiye(:musteri));
select test_esit('tahsilat tek cari hareketi', 1, (select count(*) from cari_hareket where cari_id = :musteri and tur = 'tahsilat'));
select kasa_islem_sil(:kh2);
select test_esit('tahsilat silinince bakiye', 0, _cari_bakiye(:musteri));

-- Okuma fonksiyonları
select test_esit('barkodla arama', 1, jsonb_array_length(api_stok_liste('333')->'kayitlar'));
select test_esit('stok detay birim sayısı', 3, jsonb_array_length(api_stok_detay(:urun)->'birimler'));
select test_esit('rapor özeti çalışır', 1, (api_rapor_ozet(current_date, current_date) ? 'kasa')::int);

-- Hatalı girişler
select test_hata('aynı ürün kodu', $q$select urun_kaydet('{"kod":"U1","ad":"tekrar"}')$q$, 'kod');
select test_hata('aynı birim iki kez', $q$select urun_kaydet('{"kod":"U2","ad":"x","birimler":[{"birim":"KOLI","carpan":5},{"birim":"KOLI","carpan":6}]}')$q$, 'iki kez');
select test_hata('başka üründeki barkod', $q$select urun_kaydet('{"kod":"U3","ad":"x","birimler":[{"birim":"PAKET","barkod":"111","carpan":3}]}')$q$, 'barkod');
select test_hata('carisiz tahsilat', format('select kasa_islem_kaydet(%L)', jsonb_build_object('tur','tahsilat','kasa_id',:kasa,'tarih',current_date,'tutar',5)), 'cari');
select test_hata('satırsız fatura', format('select fatura_kaydet(%L)', jsonb_build_object('tur',8,'tarih',current_date,'cari_id',:musteri,'satirlar','[]'::jsonb)), 'satır');

-- Logo aktarımı parça parça: temizle yalnızca ilk parçada
select logo_aktar('{"tarih":"2026-01-01","temizle":true,"kasalar":[{"kod":"L1","ad":"Logo kasa","bakiye":500}]}');
select logo_aktar('{"tarih":"2026-01-01","temizle":false,"cariler":[{"kod":"LC1","ad":"Logo cari","bakiye":250}]}');
select logo_aktar('{"tarih":"2026-01-01","temizle":false,"urunler":[{"kod":"LU1","ad":"Logo ürün","ana_birim":"ADET",
  "birimler":[{"birim":"PAKET","carpan":6}],"barkodlar":[{"birim":"ADET","barkod":"999"},{"birim":"PAKET","barkod":"999"},{"birim":"PAKET","barkod":""}]}]}');
select logo_aktar('{"tarih":"2026-01-01","temizle":false,"stoklar":[{"kod":"LU1","ambar":0,"miktar":42}]}');
select test_esit('ikinci parça kasa açılışını silmez', 500, (select sum(giris - cikis) from kasa_hareket where tur = 'acilis'));
select test_esit('cari açılışı', 250, _cari_bakiye((select id from cari where kod = 'LC1')));
select test_esit('açılış stoğu', 42, _stok((select id from urun where kod = 'LU1')));
select test_esit('aynı ürünün tekrar eden barkodu atlanır', 1, (select count(*) from urun_birim where barkod = '999'));
select logo_aktar('{"tarih":"2026-01-01","temizle":true}');
select test_esit('yeni aktarım eski açılışları temizler', 0, (select count(*) from kasa_hareket where tur = 'acilis'));

-- Logo Aktarım programının ürettiği örnek dosya (logo_aktarim/test/ornek_cikti.json) tek parçada aktarılır
select logo_aktar(:'ornek'::jsonb) \g /dev/null
select test_esit('örnek: ürün sayısı', 2, (select count(*) from urun where kod in ('CAY-1', 'SU-05')));
select test_esit('örnek: çay kolisi 120 adet', 120, (select carpan from urun_birim b join urun u on u.id = b.urun_id where u.kod = 'CAY-1' and b.birim = 'KOLI'));
select test_esit('örnek: su kolisi 24 adet (ürüne özel)', 24, (select carpan from urun_birim b join urun u on u.id = b.urun_id where u.kod = 'SU-05' and b.birim = 'KOLI'));
select test_esit('örnek: aynı barkod tek kez', 1, (select count(*) from urun_birim where barkod = '8690000000035'));
select test_esit('örnek: çay stoğu', 36, _stok((select id from urun where kod = 'CAY-1')));
select test_esit('örnek: su stoğu', 480, _stok((select id from urun where kod = 'SU-05')));
select test_esit('örnek: müşteri açılış bakiyesi', 2500, _cari_bakiye((select id from cari where kod = '120.001')));
select test_esit('örnek: tedarikçi açılış bakiyesi', -7300.25, _cari_bakiye((select id from cari where kod = '320.001')));
select test_esit('örnek: kasa açılışı', 1500.50, (select sum(giris - cikis) from kasa_hareket where tur = 'acilis'));
select test_esit('örnek: KDV dahil fiyat korunur', 1, (select count(*) from fiyat f join urun u on u.id = f.urun_id where u.kod = 'CAY-1' and f.kdv_dahil));

-- Logo kontrol raporu: örnek dosyadaki Logo toplamları sitedekilerle aynı olmalı
select logo_kontrol() as site \gset site_
create temp table kontrol_k as select key, value from jsonb_each(:'ornek'::jsonb->'kontrol');
select test_esit('kontrol: örnek dosyada Logo toplamları var', 8, (select count(*) from kontrol_k));
select test_esit('kontrol: ' || key, value::text::numeric, (logo_kontrol()->>key)::numeric) from kontrol_k;

-- Bilgisayara yedek: al -> verileri boz -> geri yükle -> her şey aynı
create temp table once as
  select 'urun' t, count(*) n from urun union all select 'cari', count(*) from cari
  union all select 'fatura', count(*) from fatura union all select 'stok_hareket', count(*) from stok_hareket
  union all select 'kasa_hareket', count(*) from kasa_hareket union all select 'cari_hareket', count(*) from cari_hareket
  union all select 'fiyat', count(*) from fiyat union all select 'urun_birim', count(*) from urun_birim;
create temp table once_bakiye as select id, _cari_bakiye(id) b from cari;
create temp table once_stok as select id, _stok(id) s from urun;
create temp table yedek as select yedek_al() j;
select test_esit('yedek: ürün sayısı yedekte', (select n from once where t = 'urun'), (select (j->'sayilar'->>'urun')::int from yedek));
select test_esit('yedek: biçim', 1, (select (j->>'bicim' = 'midyatziv-yedek')::int from yedek));
select yedek_indirildi() \g /dev/null
select test_esit('yedek: son yerel yedek kaydedildi', 1, ((yedek_durum()->>'son_yerel_yedek') is not null)::int);
select test_esit('yedek: gece yedeği henüz yok', 1, ((yedek_durum()->>'son_gece_yedek') is null)::int);
insert into ayar (anahtar, deger) values ('son_gece_yedek', to_jsonb('2026-12-23T03:54:42Z'::text));
select test_esit('yedek: son gece yedeği görünür', 1, ((yedek_durum()->>'son_gece_yedek') = '2026-12-23T03:54:42Z')::int);
select cari_kaydet('{"kod":"YENI","ad":"Yedekten sonra açılan"}') \g /dev/null
delete from fiyat;
update urun set ad = 'BOZULDU';
select max(id) as iptal_edilen from fatura where not iptal \gset
select fatura_iptal(:iptal_edilen) \g /dev/null
select test_esit('yedekten sonra fatura iptal edildi', 1, (select iptal::int from fatura where id = :iptal_edilen));
select yedek_geri_yukle((select j from yedek)) \g /dev/null
select test_esit('geri yükleme: ' || t, n, case t when 'urun' then (select count(*) from urun) when 'cari' then (select count(*) from cari)
  when 'fatura' then (select count(*) from fatura) when 'stok_hareket' then (select count(*) from stok_hareket)
  when 'kasa_hareket' then (select count(*) from kasa_hareket) when 'cari_hareket' then (select count(*) from cari_hareket)
  when 'fiyat' then (select count(*) from fiyat) else (select count(*) from urun_birim) end) from once;
select test_esit('geri yükleme: sonradan açılan cari gitti', 0, (select count(*) from cari where kod = 'YENI'));
select test_esit('geri yükleme: ürün adları eski haline döndü', 0, (select count(*) from urun where ad = 'BOZULDU'));
select test_esit('geri yükleme: iptal edilen fatura geri geldi', 0, (select iptal::int from fatura where id = :iptal_edilen));
select test_esit('geri yükleme: cari bakiyeleri aynı', 0, (select count(*) from once_bakiye o where _cari_bakiye(o.id) <> o.b));
select test_esit('geri yükleme: stoklar aynı', 0, (select count(*) from once_stok o where _stok(o.id) <> o.s));
select test_esit('geri yükleme: yedek tekrar alınınca aynı', 1, (select ((yedek_al()->'tablolar') = (j->'tablolar'))::int from yedek));
select cari_kaydet('{"kod":"SONRA","ad":"Geri yüklemeden sonra yeni kayıt"}') as sonra \gset
select test_esit('geri yükleme: yeni kayıt numarası çakışmaz', 1, (:sonra > (select max(id) from cari where kod <> 'SONRA'))::int);
select test_hata('geri yükleme: yedek olmayan dosya reddedilir', $q$select yedek_geri_yukle('{"a":1}')$q$, 'yedeği değil');
select test_hata('geri yükleme: eksik tablo reddedilir',
  $q$select yedek_geri_yukle('{"bicim":"midyatziv-yedek","surum":1,"tablolar":{"urun":[]}}')$q$, 'eksik');
select test_esit('geri yükleme: reddedilen dosya hiçbir şeyi silmez', 1, ((select count(*) from urun) > 0)::int);
select test_hata('geri yükleme: hatalı satır olursa hiçbir şey değişmez',
  $q$select yedek_geri_yukle(jsonb_set((select j from yedek), '{tablolar,fatura_satir}', '[{"id":1}]'))$q$, 'null value');
select test_esit('geri yükleme: hatadan sonra veriler yerinde', (select n from once where t = 'fatura'), (select count(*) from fatura));

-- ------------------------------------------------------------ firma bilgileri ve belge alanları
select test_esit('fatura detayında cari adresi ve telefonu', 1, ((api_fatura_detay((select max(id) from fatura))) ? 'cari_adres'
  and (api_fatura_detay((select max(id) from fatura))) ? 'cari_tel')::int);
select firma_kaydet('{"unvan":"Midyatziv Gıda","telefon":"0482 000 00 00","bilinmeyen":"x","vergi_no":123}') \g /dev/null
select test_esit('firma bilgileri kaydedilir, yalnızca bilinen metinler', 1, (firma_oku() = '{"unvan":"Midyatziv Gıda","telefon":"0482 000 00 00"}'::jsonb)::int);

-- ------------------------------------------------------------ yönetici paneli ve izinler
select test_esit('yönetici rolü', 1, (benim_rolum()->>'rol' = 'admin')::int);
select test_esit('yönetici kullanıcıları görür', 2, (select jsonb_array_length(yonetim_kullanicilar())));
select x->>'user_id' as kullanici from jsonb_array_elements(yonetim_kullanicilar()) x where x->>'rol' = 'kullanici' \gset
select fatura_kaydet(jsonb_build_object('tur',8,'tarih',current_date,'cari_id',:musteri,'satirlar',
  jsonb_build_array(jsonb_build_object('urun_id',:urun,'birim','ADET','miktar',2,'fiyat',10)))) as yf \gset
select test_esit('yeni faturada günlüğe tek satır, son toplamla', 1, (select count(*) from islem_gunlugu g
  where g.tablo = 'fatura' and g.kayit_id = :yf and g.islem = 'ekle' and (g.yeni->>'net')::numeric > 0));
select test_esit('yeni faturada günlükte başka satır yok', 1, (select count(*) from islem_gunlugu where tablo = 'fatura' and kayit_id = :yf));
select test_esit('logo aktarımı günlüğe kart kart yazılmaz', 0, (select count(*) from islem_gunlugu where ozet like 'CAY-1%' and islem = 'ekle'));

-- kullanıcı olarak
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false) \g /dev/null
select test_esit('kullanıcı rolü', 1, (benim_rolum()->>'rol' = 'kullanici')::int);
select test_esit('kullanıcı verilere erişir', 1, ((select count(*) from cari) > 0)::int);
select test_hata('kullanıcı yedek alamaz', 'select yedek_al()', 'yetkiniz yok');
select test_hata('kullanıcı geri yükleyemez', $q$select yedek_geri_yukle('{"bicim":"midyatziv-yedek"}')$q$, 'yetkiniz yok');
select test_hata('kullanıcı Logo aktaramaz (izin verilmedi)', $q$select logo_aktar('{"temizle":false}')$q$, 'Logo aktarımı yetkiniz yok');
select test_hata('kullanıcı yönetim panelini açamaz', 'select yonetim_kullanicilar()', 'yalnızca yönetici');
select test_hata('kullanıcı firma bilgisini değiştiremez', $q$select firma_kaydet('{"unvan":"x"}')$q$, 'yalnızca yönetici');
select test_esit('kullanıcı firma bilgisini okur', 1, ((firma_oku()->>'unvan') = 'Midyatziv Gıda')::int);
select test_hata('kullanıcı başkasının şifresini değiştiremez', $q$select yonetim_sifre('11111111-1111-1111-1111-111111111111', 'abcdefgh1')$q$, 'yalnızca yönetici');
select test_esit('kullanıcı işlem günlüğünü göremez', 0, (select count(*) from islem_gunlugu));
select test_hata('kullanıcı günlüğe yazamaz', $q$insert into islem_gunlugu (tablo, islem) values ('x', 'y')$q$, 'permission denied');
select test_esit('kullanıcı yerel yedek zamanını göremez', 1, ((yedek_durum()->'son_yerel_yedek') = 'null'::jsonb)::int);
select test_esit('kullanıcı gece yedeği zamanını görür (varsayılan açık)', 1, ((yedek_durum()->>'son_gece_yedek') is not null)::int);
select test_esit('kullanıcı logo kontrolünü göremez', 1, (logo_kontrol() is null)::int);
-- izinler açıkken kullanıcı her şeyi yapar
select fatura_kaydet(jsonb_build_object('tur',8,'tarih',current_date,'cari_id',:musteri,'satirlar',
  jsonb_build_array(jsonb_build_object('urun_id',:urun,'birim','ADET','miktar',1,'fiyat',10)))) as kf1 \gset
select fatura_iptal(:kf1) \g /dev/null
select test_esit('izin açıkken kullanıcı iptal eder', 1, (select iptal::int from fatura where id = :kf1));

-- yönetici izinleri kapatır
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false) \g /dev/null
select yonetim_kullanici_ayarla(:'kullanici', true,
  '{"fiyat_degistir":false,"fatura_iptal":false,"fatura_sil":false,"kasa_sil":false,"baska":true}') \g /dev/null
select test_esit('bilinmeyen izin kaydedilmez', 4, (select count(*) from jsonb_array_elements(yonetim_kullanicilar()) x, jsonb_object_keys(x->'izinler') where x->>'user_id' = :'kullanici'));
select test_hata('yönetici hesabı panelden kapatılamaz',
  $q$select yonetim_kullanici_ayarla('33333333-3333-3333-3333-333333333333', false, '{}')$q$, 'yönetici hesabı');
select kasa_islem_kaydet(jsonb_build_object('kasa_id',:kasa,'tur','gelir','tarih',current_date,'tutar',5)) as kh \gset

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false) \g /dev/null
select fatura_kaydet(jsonb_build_object('tur',8,'tarih',current_date,'cari_id',:musteri,'satirlar',
  jsonb_build_array(jsonb_build_object('urun_id',:urun,'birim','ADET','miktar',1,'fiyat',10)))) as kf2 \gset
select test_esit('izin kapalıyken de satış yapılır', 1, (select count(*) from fatura where id = :kf2));
select test_hata('fatura iptal izni yok', format('select fatura_iptal(%s)', :kf2), 'iptal etme yetkiniz yok');
select test_hata('fatura silme izni yok', format('select fatura_sil(%s)', :kf2), 'silme yetkiniz yok');
select test_hata('tabloya doğrudan iptal yazılamaz', format('update fatura set iptal = true where id = %s', :kf2), 'iptal etme yetkiniz yok');
select test_hata('tablodan doğrudan fatura silinemez', format('delete from fatura where id = %s', :kf2), 'silme yetkiniz yok');
select test_hata('kasa işlemi silme izni yok', format('select kasa_islem_sil(%s)', :kh), 'silme yetkiniz yok');
select kasa_islem_kaydet(jsonb_build_object('id',:kh,'kasa_id',:kasa,'tur','gelir','tarih',current_date,'tutar',7)) as kh2 \gset
select test_esit('kasa işlemi düzeltmek silme sayılmaz', 7, (select giris from kasa_hareket where id = :kh2));
select test_hata('fiyat değiştirme izni yok', format($q$select urun_kaydet(%L)$q$, (
  select jsonb_build_object('id',:urun,'kod','U1','ad','Ürün 1','ana_birim','ADET',
         'fiyatlar', jsonb_build_array(jsonb_build_object('tur','satis','liste','GENEL','birim','ADET','fiyat',99))))), 'Fiyat değiştirme');
select test_esit('fiyat aynıysa ürün kartı kaydedilir', 1, (select urun_kaydet(
  jsonb_build_object('id',:urun,'kod','U1','ad','Ürün 1 yeni ad','ana_birim','ADET',
    'birimler', (select jsonb_agg(jsonb_build_object('birim',birim,'carpan',carpan,'ic_birim',ic_birim,'ic_adet',ic_adet,'barkod',barkod)) from urun_birim where urun_id = :urun),
    'fiyatlar', (select jsonb_agg(jsonb_build_object('tur',tur,'liste',liste,'birim',birim,'fiyat',fiyat,'kdv_dahil',kdv_dahil)) from fiyat where urun_id = :urun)))
  = :urun)::int);
select test_hata('tabloya doğrudan fiyat yazılamaz', format('update fiyat set fiyat = 1 where urun_id = %s', :urun), 'Fiyat değiştirme');
select urun_kaydet('{"kod":"KULLANICI-1","ad":"Kullanıcının ürünü","fiyatlar":[{"tur":"satis","liste":"GENEL","birim":"ADET","fiyat":5}]}') as kurun \gset
select test_esit('yeni ürünün ilk fiyatı girilir', 1, (select count(*) from fiyat where urun_id = :kurun));

-- yönetici günlüğü ve hesabı kapatma / şifre
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false) \g /dev/null
select test_esit('günlükte kullanıcının faturası', 1, (select count(*) from islem_gunlugu where tablo = 'fatura' and kayit_id = :kf2 and eposta = 'mehmet@ticari.app'));
select test_esit('günlükte iptal', 1, (select count(*) from islem_gunlugu where tablo = 'fatura' and kayit_id = :kf1 and islem = 'iptal'));
select test_esit('günlükte ad değişikliği', 1, (select count(*) from islem_gunlugu where tablo = 'urun' and kayit_id = :urun and ozet like 'U1 Ürün 1 yeni ad (değişen: ad)'));
select urun_kaydet(jsonb_build_object('id',:urun,'kod','U1','ad','Ürün 1 yeni ad','ana_birim','ADET',
    'fiyatlar', jsonb_build_array(jsonb_build_object('tur','satis','liste','GENEL','birim','ADET','fiyat',12)))) \g /dev/null
select test_esit('yönetici fiyat değiştirir, günlüğe tek satır', 1, (select count(*) from islem_gunlugu
  where tablo = 'fiyat' and kayit_id = :urun and ozet like '%+satış GENEL ADET 12%' and ozet like '%-satış GENEL ADET 10%'));
select test_esit('günlük sayfası', 1, ((yonetim_gunluk(0, 'mehmet')->'kayitlar'->0->>'eposta') = 'mehmet@ticari.app')::int);
select yonetim_sifre(:'kullanici', 'YeniSifre123') \g /dev/null
reset role;
select test_esit('şifre bcrypt ile yazıldı', 1, (select (extensions.crypt('YeniSifre123', encrypted_password) = encrypted_password)::int from auth.users where id = :'kullanici'));
select test_esit('şifre değişince oturumlar kapanır', 0, (select count(*) from auth.sessions where user_id = :'kullanici'));
set role authenticated;
select test_hata('kısa şifre', format($q$select yonetim_sifre(%L, 'kisa')$q$, :'kullanici'), 'en az 8');
select test_hata('yönetici kendi şifresini buradan değiştiremez', $q$select yonetim_sifre('33333333-3333-3333-3333-333333333333', 'YeniSifre123')$q$, 'Kullanıcı bulunamadı');
select test_esit('günlükte şifre değişikliği var, şifrenin kendisi yok', 0, (select count(*) from islem_gunlugu where ozet like '%YeniSifre123%' or eski::text like '%YeniSifre123%' or yeni::text like '%YeniSifre123%'));
select yonetim_kullanici_ayarla(:'kullanici', false, '{}') \g /dev/null

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false) \g /dev/null
select test_esit('kapatılan hesap verileri göremez', 0, (select count(*) from cari));
select test_esit('kapatılan hesap durumunu öğrenir', 1, ((benim_rolum()->>'aktif')::boolean = false)::int);
select test_hata('kapatılan hesap kayıt yapamaz', $q$select cari_kaydet('{"kod":"KAPALI","ad":"x"}')$q$, 'row-level security');
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false) \g /dev/null
select yonetim_kullanici_ayarla(:'kullanici', true, '{}') \g /dev/null
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false) \g /dev/null
select test_esit('yeniden açılan hesap izinleri varsayılan (açık)', 1, izin_var('fatura_iptal')::int);
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false) \g /dev/null

-- yönetici son yedeği görme iznini kapatır ve açar
select yonetim_kullanici_ayarla(:'kullanici', true, '{"yedek_gor":false}') \g /dev/null
select test_esit('yedek görme izni kaydedilir', 1, (select (x->'izinler'->>'yedek_gor') = 'false' from jsonb_array_elements(yonetim_kullanicilar()) x where x->>'user_id' = :'kullanici')::int);
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false) \g /dev/null
select test_esit('görme izni kapalı kullanıcı yedek durumunu göremez', 1, (yedek_durum() is null)::int);
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false) \g /dev/null
select yonetim_kullanici_ayarla(:'kullanici', true, '{"yedek_gor":true}') \g /dev/null
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false) \g /dev/null
select test_esit('görme izni açık kullanıcı gece yedeğini görür', 1, ((yedek_durum()->>'son_gece_yedek') is not null)::int);
select test_esit('görme izni yerel yedeği göstermez', 1, ((yedek_durum()->'son_yerel_yedek') = 'null'::jsonb)::int);
select test_hata('görme izni yedek almayı açmaz', 'select yedek_al()', 'yetkiniz yok');
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false) \g /dev/null

-- yönetici kullanıcıya yedek ve Logo izni verir
select yonetim_kullanici_ayarla(:'kullanici', true, '{"yedek_al":true}') \g /dev/null
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false) \g /dev/null
select test_esit('izin verilince kullanıcı yedek alır', 1, ((yedek_al()->>'bicim') = 'midyatziv-yedek')::int);
select test_esit('izin verilince yedek durumu görünür', 1, (yedek_durum() is not null)::int);
select test_hata('yedek izni geri yüklemeyi açmaz', $q$select yedek_geri_yukle('{"bicim":"midyatziv-yedek"}')$q$, 'yetkiniz yok');
select test_hata('yedek izni Logo aktarımını açmaz', $q$select logo_aktar('{"temizle":false}')$q$, 'Logo aktarımı yetkiniz yok');
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false) \g /dev/null
select yonetim_kullanici_ayarla(:'kullanici', true, '{"yedek_al":true,"logo_aktar":true}') \g /dev/null
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false) \g /dev/null
select test_esit('izin verilince logo kontrolü görünür', 1, (logo_kontrol() is not null)::int);
select test_esit('izin verilince kullanıcı Logo aktarır', 1, (logo_aktar('{"temizle":false}') is not null)::int);
select test_hata('kullanıcı yeni kullanıcı ekleyemez', $q$select yonetim_kullanici_ekle('veli', 'Sifre12345')$q$, 'yalnızca yönetici');
select test_hata('kullanıcı kullanıcı silemez', $q$select yonetim_kullanici_sil('33333333-3333-3333-3333-333333333333')$q$, 'yalnızca yönetici');
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false) \g /dev/null
select yonetim_kullanici_ayarla(:'kullanici', true, '{}') \g /dev/null

-- yönetici yeni kullanıcı ekler ve siler
select yonetim_kullanici_ekle(' Ali ', 'Sifre12345', '{"yedek_al":true,"baska":true}') as ali \gset
select test_esit('eklenen kullanıcı listede', 3, (select jsonb_array_length(yonetim_kullanicilar())));
select test_esit('eklenen kullanıcı ali@ticari.app, kullanıcı rolünde, yalnızca bilinen izinle', 1, (select count(*)
  from jsonb_array_elements(yonetim_kullanicilar()) x where x->>'eposta' = 'ali@ticari.app' and x->>'rol' = 'kullanici'
   and x->'izinler' = '{"yedek_al": true}'::jsonb and (x->>'aktif')::boolean));
select test_hata('aynı kullanıcı adı ikinci kez eklenmez', $q$select yonetim_kullanici_ekle('ALI', 'Sifre12345')$q$, 'zaten var');
select test_hata('boşluklu kullanıcı adı', $q$select yonetim_kullanici_ekle('ali veli', 'Sifre12345')$q$, 'Kullanıcı adı');
select test_hata('Türkçe harfli kullanıcı adı', $q$select yonetim_kullanici_ekle('şükrü', 'Sifre12345')$q$, 'Kullanıcı adı');
select test_hata('yeni kullanıcıda kısa şifre', $q$select yonetim_kullanici_ekle('veli', 'kisa')$q$, 'en az 8');
select test_esit('başarısız eklemeler hesap açmaz', 0, (select count(*) from jsonb_array_elements(yonetim_kullanicilar()) x where x->>'eposta' like 'veli%'));
reset role;
select test_esit('giriş hesabı onaylı ve şifresi bcrypt', 1, (select (email_confirmed_at is not null
  and extensions.crypt('Sifre12345', encrypted_password) = encrypted_password and aud = 'authenticated' and role = 'authenticated'
  and confirmation_token = '' and recovery_token = '' and email_change = '' and raw_app_meta_data->>'provider' = 'email')::int
  from auth.users where id = :'ali'));
select test_esit('giriş kimliği (identity) açıldı', 1, (select count(*) from auth.identities
  where user_id = :'ali' and provider = 'email' and provider_id = :'ali' and identity_data->>'email' = 'ali@ticari.app'));
select test_esit('günlükte şifre yok', 0, (select count(*) from islem_gunlugu where ozet like '%Sifre12345%'));
insert into auth.sessions(user_id) values (:'ali');
set role authenticated;
select set_config('request.jwt.claim.sub', :'ali', false) \g /dev/null
select test_esit('eklenen kullanıcı verilere erişir', 1, ((select count(*) from cari) > 0)::int);
select test_esit('eklenen kullanıcı izinli olduğu için yedek alır', 1, ((yedek_al()->>'bicim') = 'midyatziv-yedek')::int);
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false) \g /dev/null
select test_hata('yönetici hesabı silinmez', $q$select yonetim_kullanici_sil('33333333-3333-3333-3333-333333333333')$q$, 'Kendi hesabınızı');
select yonetim_kullanici_sil(:'ali') \g /dev/null
select test_esit('silinen kullanıcı listede yok', 2, (select jsonb_array_length(yonetim_kullanicilar())));
select test_esit('günlükte silme', 1, (select count(*) from islem_gunlugu where ozet = 'ali@ticari.app: kullanıcı silindi'));
reset role;
select test_esit('giriş hesabı, kimliği ve oturumu silindi', 0, (select count(*) from auth.users where id = :'ali')
  + (select count(*) from auth.identities where user_id = :'ali') + (select count(*) from auth.sessions where user_id = :'ali'));
set role authenticated;
select set_config('request.jwt.claim.sub', :'ali', false) \g /dev/null
select test_esit('silinen kullanıcı verilere erişemez', 0, (select count(*) from cari));
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false) \g /dev/null
select test_hata('silinen kullanıcı ikinci kez silinmez', format('select yonetim_kullanici_sil(%L)', :'ali'), 'Kullanıcı bulunamadı');

-- Çek giriş ve çıkışı (08_cek.sql)
select cari_kaydet('{"kod":"CEK-M","ad":"Çek müşterisi","tur":1}') as cm \gset
select cari_kaydet('{"kod":"CEK-T","ad":"Çek tedarikçisi","tur":2}') as ct \gset
select kasa_ekle('CEK-K', 'Çek kasası') as ck \gset
select cek_ekle(jsonb_build_object('cari_id',:cm,'cek_no','A-1','banka','Ziraat','kesideci','Ali','vade',current_date+30,'tutar',1000)) as cek1 \gset
select test_esit('çek girişi müşteriyi alacaklandırır', -1000, _cari_bakiye(:cm));
select test_esit('çek portföyde', 1, ((select durum from cek where id = :cek1) = 'portfoy')::int);
select cek_islem(jsonb_build_object('cek_id',:cek1,'islem','ciro','cari_id',:ct)) \g /dev/null
select test_esit('ciro tedarikçiyi borçlandırır', 1000, _cari_bakiye(:ct));
select test_hata('ciro edilen çek tahsil edilmez', format('select cek_islem(%L)', jsonb_build_object('cek_id',:cek1,'islem','tahsil','kasa_id',:ck)), 'yapılamaz');
select cek_islem(jsonb_build_object('cek_id',:cek1,'islem','geri_geldi')) \g /dev/null
select test_esit('cirodan dönen çek tedarikçi borcunu geri alır', 0, _cari_bakiye(:ct));
select test_esit('dönen çek portföyde', 1, ((select durum from cek where id = :cek1) = 'portfoy' and (select ciro_cari_id from cek where id = :cek1) is null)::int);
select cek_islem(jsonb_build_object('cek_id',:cek1,'islem','karsiliksiz')) \g /dev/null
select test_esit('karşılıksız çek müşteriyi tekrar borçlandırır', 0, _cari_bakiye(:cm));
select test_hata('karşılıksız çek ciro edilmez', format('select cek_islem(%L)', jsonb_build_object('cek_id',:cek1,'islem','ciro','cari_id',:ct)), 'Karşılıksız');
select cek_geri_al(:cek1) \g /dev/null
select test_esit('geri alma: çek portföye döner, müşteri alacağı geri gelir', -1000, _cari_bakiye(:cm)
  + case when (select durum from cek where id = :cek1) = 'portfoy' then 0 else 99999 end);
select test_hata('tahsilde kasa zorunlu', format('select cek_islem(%L)', jsonb_build_object('cek_id',:cek1,'islem','tahsil')), 'Kasa seçilmedi');
select cek_islem(jsonb_build_object('cek_id',:cek1,'islem','tahsil','kasa_id',:ck)) \g /dev/null
select test_esit('tahsil edilen çek kasaya girer', 1000, (select sum(giris - cikis) from kasa_hareket where kasa_id = :ck));
select id as cek_kh from kasa_hareket where kasa_id = :ck and cek_hareket_id is not null \gset
select test_hata('çekten gelen kasa işlemi kasadan silinmez', format('select kasa_islem_sil(%s)', :cek_kh), 'Çekler ekranından');
select test_hata('çekten gelen kasa işlemi kasadan değişmez', format('select kasa_islem_kaydet(%L)',
  jsonb_build_object('id',:cek_kh,'tur','gelir','kasa_id',:ck,'tarih',current_date,'tutar',5)), 'Çekler ekranından');
select test_esit('kasa ekranında çek bağlantısı', :cek1, (select (x->>'cek_ref')::bigint from jsonb_array_elements(api_kasa_detay(:ck)->'satirlar') x limit 1));
select test_esit('cari ekstresinde çek bağlantısı', 1, (select count(*) from jsonb_array_elements(api_cari_detay(:cm)->'ekstre'->'satirlar') x
  where (x->>'cek_ref')::bigint = :cek1));
select test_esit('ekstrede çek adı', 1, (select count(*) from jsonb_array_elements(api_cari_detay(:cm)->'ekstre'->'satirlar') x
  where x->>'tur_ad' = 'Çek Girişi'));
select cek_ekle(jsonb_build_object('tur',2,'cari_id',:ct,'cek_no','K-1','banka','Halk','vade',current_date+60,'tutar',500)) as cek2 \gset
select test_esit('kendi çekimiz tedarikçiyi borçlandırır', 500, _cari_bakiye(:ct));
select test_hata('kendi çekimiz ciro edilmez', format('select cek_islem(%L)', jsonb_build_object('cek_id',:cek2,'islem','ciro','cari_id',:cm)), 'yapılamaz');
select cek_islem(jsonb_build_object('cek_id',:cek2,'islem','odendi','kasa_id',:ck)) \g /dev/null
select test_esit('ödenen kendi çekimiz kasadan çıkar', 500, (select sum(giris - cikis) from kasa_hareket where kasa_id = :ck));
select test_esit('portföyde çek kalmadı', 0, (api_cek_liste('portfoy')->'toplam'->>'adet')::int);
select test_esit('kapanan çekler', 2, (api_cek_liste('kapanan')->'toplam'->>'adet')::int);
select test_esit('çek aramada cari adı', 1, (api_cek_liste('', 'tedarikçi')->'toplam'->>'adet')::int);
select test_esit('çek detayında hareketler', 4, jsonb_array_length(api_cek_detay(:cek1)->'hareketler'));
select test_hata('sıfır tutarlı çek', format('select cek_ekle(%L)', jsonb_build_object('cari_id',:cm,'vade',current_date,'tutar',0)), 'sıfırdan büyük');
select test_hata('vadesiz çek', format('select cek_ekle(%L)', jsonb_build_object('cari_id',:cm,'tutar',10)), 'Vade');
select yedek_al() as cekli_yedek \gset
select test_esit('yedekte çekler', 2, jsonb_array_length((:'cekli_yedek'::jsonb)->'tablolar'->'cek'));
select test_esit('çekler yedekten geri gelir', 2, (yedek_geri_yukle(:'cekli_yedek'::jsonb)->'sayilar'->>'cek')::int);
select test_esit('geri yüklemeden sonra bakiye aynı', 500, (select sum(giris - cikis) from kasa_hareket where kasa_id = :ck));
-- çeklerden önce alınmış yedek: çek tabloları ve çek sütunu yok
select jsonb_set(jsonb_set((:'cekli_yedek'::jsonb) #- '{tablolar,cek}' #- '{tablolar,cek_hareket}',
  '{tablolar,kasa_hareket}', (select coalesce(jsonb_agg(x - 'cek_hareket_id'), '[]') from jsonb_array_elements((:'cekli_yedek'::jsonb)->'tablolar'->'kasa_hareket') x where x->>'cek_hareket_id' is null)),
  '{tablolar,cari_hareket}', (select coalesce(jsonb_agg(x - 'cek_hareket_id'), '[]') from jsonb_array_elements((:'cekli_yedek'::jsonb)->'tablolar'->'cari_hareket') x where x->>'cek_hareket_id' is null)) as eski_yedek \gset
select test_esit('çeklerden önceki yedek de geri yüklenir', 0, (yedek_geri_yukle(:'eski_yedek'::jsonb)->'sayilar'->>'cek')::int);
select test_esit('çeksiz yedekte çeklerin kasa karşılığı da yok', 0, (select count(*) from kasa_hareket where cek_hareket_id is not null));
select yedek_geri_yukle(:'cekli_yedek'::jsonb) \g /dev/null
select cek_geri_al(:cek2) \g /dev/null
select cek_geri_al(:cek2) \g /dev/null
select test_esit('ilk işlem geri alınınca çek silinir', 0, (select count(*) from cek where id = :cek2));
select test_esit('silinen çekin cari ve kasa kayıtları da silinir', 0, _cari_bakiye(:ct)
  + (select count(*) from kasa_hareket where kasa_id = :ck and cikis > 0));

-- Güvenlik: yetkisiz kullanıcı ve anonim erişim
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false) \g /dev/null
select test_esit('yabancı yetkili değil', 0, yetkili_mi()::int);
select test_esit('yabancı cari göremez', 0, (select count(*) from cari));
select test_esit('yabancı firma bilgisini göremez', 1, (firma_oku() is null)::int);
select test_hata('yabancı yedek alamaz', 'select yedek_al()', 'yetkiniz yok');
select test_hata('yabancı geri yükleyemez', $q$select yedek_geri_yukle('{"bicim":"midyatziv-yedek"}')$q$, 'yetkiniz yok');
select test_esit('yabancı yedek durumunu göremez', 1, (yedek_durum() is null)::int);
select test_hata('yabancı kayıt yapamaz', $q$select cari_kaydet('{"kod":"HACK","ad":"x"}')$q$, 'row-level security');
select test_esit('yabancı çek göremez', 0, (select count(*) from cek));
select test_hata('yabancı çek giremez', format('select cek_ekle(%L)', jsonb_build_object('cari_id',1,'vade',current_date,'tutar',5)), 'Cari hesap seçilmedi');
reset role;
set role anon;
select test_hata('anonim okuyamaz', 'select count(*) from cari', 'permission denied');
select test_hata('anonim yedek alamaz', 'select yedek_al()', 'permission denied');
reset role;
drop function public.test_esit, public.test_hata;
\echo 'TÜM VERİTABANI TESTLERİ GEÇTİ'
