-- =====================================================================
-- Ticari Mobil - okuma fonksiyonları (uygulamanın ekranlarına hazır JSON döner)
-- =====================================================================

create or replace function _tur_ad_fatura(t int) returns text language sql immutable as $$
  select case t when 1 then 'Satınalma Faturası' when 2 then 'Perakende Satış İade'
    when 3 then 'Toptan Satış İade' when 4 then 'Alınan Hizmet' when 6 then 'Satınalma İade'
    when 7 then 'Perakende Satış' when 8 then 'Toptan Satış' when 9 then 'Verilen Hizmet' else 'Fatura' end
$$;

create or replace function _tur_ad_hareket(t text) returns text language sql immutable as $$
  select case t when 'tahsilat' then 'Tahsilat' when 'odeme' then 'Ödeme' when 'acilis' then 'Açılış / Devir'
    when 'borc_dekont' then 'Borç Dekontu' when 'alacak_dekont' then 'Alacak Dekontu' when 'masraf' then 'Masraf'
    when 'gelir' then 'Gelir' when 'virman' then 'Virman' when 'sayim' then 'Sayım' when 'transfer' then 'Ambar Transferi'
    when 'fire' then 'Fire' when 'cek_giris' then 'Çek Girişi' when 'cek_cikis' then 'Çek Çıkışı (kendi çekimiz)'
    when 'cek_ciro' then 'Çek Cirosu' when 'cek_tahsil' then 'Çek Tahsili' when 'cek_odendi' then 'Çek Ödemesi'
    when 'cek_karsiliksiz' then 'Karşılıksız Çek' when 'cek_iade' then 'Çek İadesi'
    when 'cek_geri_geldi' then 'Cirodan Dönen Çek' else initcap(t) end
$$;

create or replace function _ilk_fiyat(p_urun bigint, p_tur text, p_birim text) returns numeric
language sql stable as $$
  select fiyat from fiyat where urun_id = p_urun and tur = p_tur
  order by (birim = p_birim) desc, (liste = 'GENEL') desc, id limit 1
$$;

create or replace function _stok(p_urun bigint) returns numeric language sql stable as $$
  select coalesce(sum(miktar), 0) from stok_hareket where urun_id = p_urun
$$;

create or replace function _cari_bakiye(p_cari bigint) returns numeric language sql stable as $$
  select coalesce(sum(borc - alacak), 0) from cari_hareket where cari_id = p_cari
$$;

-- --------------------------------------------------------------- stok --
create or replace function api_stok_liste(p_ara text default '', p_sayfa int default 0, p_sirala text default 'kod')
returns jsonb language sql stable as $$
  with x as (
    select u.id, u.kod, u.ad, u.grup, u.kdv, u.ana_birim, _stok(u.id) as miktar,
           _ilk_fiyat(u.id, 'satis', u.ana_birim) as satis, _ilk_fiyat(u.id, 'alis', u.ana_birim) as alis
      from urun u
     where u.aktif and (coalesce(p_ara, '') = '' or u.kod ilike '%' || p_ara || '%' or u.ad ilike '%' || p_ara || '%'
           or exists (select 1 from urun_birim b where b.urun_id = u.id and b.barkod = p_ara))
  ), s as (
    select * from x
     order by case when p_sirala = 'ad' then ad end, case when p_sirala = 'miktar' then miktar end desc nulls last, kod
     offset greatest(p_sayfa, 0) * 50 limit 51
  )
  select jsonb_build_object(
    'kayitlar', coalesce((select jsonb_agg(jsonb_build_object('ref', id, 'kod', kod, 'ad', ad, 'grup', grup,
        'kdv_orani', kdv, 'birim', ana_birim, 'miktar', miktar, 'satis_fiyati', satis, 'alis_fiyati', alis))
        from (select * from s limit 50) y), '[]'),
    'devami', (select count(*) from s) > 50)
$$;

create or replace function api_stok_detay(p_id bigint) returns jsonb language sql stable as $$
  select jsonb_build_object(
    'ref', u.id, 'kod', u.kod, 'ad', u.ad, 'grup', u.grup, 'ozel_kod', u.ozel_kod, 'uretici_kodu', u.uretici_kodu,
    'kdv_orani', u.kdv, 'birim', u.ana_birim, 'ana_birim', u.ana_birim, 'min_stok', u.min_stok,
    'aktif', u.aktif, 'aciklama', u.aciklama, 'miktar', _stok(u.id),
    'birimler', coalesce((select jsonb_agg(jsonb_build_object('birim', b.birim, 'carpan', b.carpan,
        'ic_birim', b.ic_birim, 'ic_adet', b.ic_adet, 'barkod', b.barkod) order by b.carpan, b.sira)
        from urun_birim b where b.urun_id = u.id), '[]'),
    'barkodlar', coalesce((select jsonb_agg(b.barkod || ' (' || b.birim || ')') from urun_birim b
        where b.urun_id = u.id and b.barkod is not null), '[]'),
    'fiyatlar', coalesce((select jsonb_agg(jsonb_build_object('tip', case f.tur when 'alis' then 1 else 2 end,
        'tur', f.tur, 'kod', f.liste || ' / ' || f.birim, 'liste', f.liste, 'birim', f.birim, 'fiyat', f.fiyat,
        'kdv_dahil', case when f.kdv_dahil then 1 else 0 end) order by f.tur desc, f.liste, f.birim)
        from fiyat f where f.urun_id = u.id), '[]'),
    'depolar', coalesce((select jsonb_agg(jsonb_build_object('no', a.no, 'ad', a.ad, 'miktar', m.miktar) order by a.no)
        from (select ambar_no, sum(miktar) miktar from stok_hareket where urun_id = u.id group by ambar_no) m
        join ambar a on a.no = m.ambar_no), '[]'),
    'hareketler', coalesce((select jsonb_agg(h order by h->>'tarih' desc, (h->>'id')::bigint desc) from (
        select jsonb_build_object('id', sh.id, 'tarih', sh.tarih, 'trcode', f.tur,
          'tur_ad', case when f.id is not null then _tur_ad_fatura(f.tur) else _tur_ad_hareket(sh.tur) end,
          'io', case when sh.miktar >= 0 then 1 else 4 end, 'miktar', abs(sh.miktar),
          'fiyat', fs.fiyat, 'tutar', sh.tutar, 'fisno', coalesce(f.no, sh.aciklama), 'cari', c.ad,
          'fatura_ref', f.id) as h
        from stok_hareket sh
        left join fatura f on f.id = sh.fatura_id
        left join cari c on c.id = f.cari_id
        left join lateral (select fiyat from fatura_satir where fatura_id = f.id and urun_id = sh.urun_id limit 1) fs on true
        where sh.urun_id = u.id
        order by sh.tarih desc, sh.id desc limit 40) z), '[]'))
  from urun u where u.id = p_id
$$;

-- ---------------------------------------------------------------- cari --
create or replace function api_cari_liste(p_ara text default '', p_sayfa int default 0, p_tur text default '',
                                          p_sirala text default 'kod')
returns jsonb language sql stable as $$
  with x as (
    select c.id, c.kod, c.ad, c.tur, c.sehir, c.tel1, _cari_bakiye(c.id) as bakiye
      from cari c
     where c.aktif
       and (coalesce(p_tur, '') = '' or (p_tur = 'alici' and c.tur in (1, 3)) or (p_tur = 'satici' and c.tur in (2, 3)))
       and (coalesce(p_ara, '') = '' or c.kod ilike '%' || p_ara || '%' or c.ad ilike '%' || p_ara || '%'
            or c.tel1 ilike '%' || p_ara || '%')
  ), s as (
    select * from x
     order by case when p_sirala = 'ad' then ad end,
              case when p_sirala = 'bakiye' then bakiye end desc nulls last,
              case when p_sirala = 'bakiye_az' then bakiye end asc nulls last, kod
     offset greatest(p_sayfa, 0) * 50 limit 51
  )
  select jsonb_build_object(
    'kayitlar', coalesce((select jsonb_agg(jsonb_build_object('ref', id, 'kod', kod, 'ad', ad, 'tur', tur,
        'sehir', sehir, 'tel', tel1, 'bakiye', bakiye)) from (select * from s limit 50) y), '[]'),
    'devami', (select count(*) from s) > 50)
$$;

create or replace function api_cari_detay(p_id bigint, p_bas date default null, p_bit date default null)
returns jsonb language plpgsql stable as $$
declare
  v_bas date := coalesce(p_bas, current_date - 90);
  v_bit date := coalesce(p_bit, current_date);
  v_devir numeric;
  v jsonb;
begin
  select coalesce(sum(borc - alacak), 0) into v_devir from cari_hareket where cari_id = p_id and tarih < v_bas;
  select jsonb_build_object('ref', c.id, 'kod', c.kod, 'ad', c.ad, 'tur', c.tur, 'adres1', c.adres1, 'adres2', c.adres2,
      'ilce', c.ilce, 'sehir', c.sehir, 'tel1', c.tel1, 'tel2', c.tel2, 'eposta', c.eposta, 'vergi_no', c.vergi_no,
      'vergi_dairesi', c.vergi_dairesi, 'risk_limiti', c.risk_limiti, 'aciklama', c.aciklama, 'aktif', c.aktif,
      'bakiye', _cari_bakiye(c.id),
      'ekstre', jsonb_build_object('devir', v_devir, 'bas', v_bas, 'bit', v_bit,
        'satirlar', coalesce((select jsonb_agg(jsonb_build_object(
            'id', h.id, 'tarih', h.tarih, 'trcode', h.tur,
            'tur_ad', case when h.tur = 'fatura' then _tur_ad_fatura(f.tur) else _tur_ad_hareket(h.tur) end,
            'isaret', case when h.borc > 0 then 0 else 1 end, 'tutar', h.borc + h.alacak,
            'borc', h.borc, 'alacak', h.alacak, 'fisno', h.no, 'aciklama', h.aciklama,
            'kaynak_ref', h.fatura_id, 'fatura_mi', h.fatura_id is not null and h.tur = 'fatura',
            'kasa_ref', h.kasa_hareket_id, 'cek_ref', ch.cek_id,
            'bakiye', v_devir + h.kum)
          order by h.tarih, h.id)
          from (select *, sum(borc - alacak) over (order by tarih, id) as kum from cari_hareket
                 where cari_id = c.id and tarih between v_bas and v_bit) h
          left join fatura f on f.id = h.fatura_id
          left join cek_hareket ch on ch.id = h.cek_hareket_id), '[]')))
    into v from cari c where c.id = p_id;
  return v;
end $$;

-- -------------------------------------------------------------- fatura --
create or replace function _fatura_turleri(p_tur text) returns int[] language sql immutable as $$
  select case p_tur when 'satis' then array[7, 8, 9, 2, 3] when 'alis' then array[1, 4, 6]
                    else array[1, 2, 3, 4, 6, 7, 8, 9] end
$$;

create or replace function api_fatura_liste(p_ara text default '', p_sayfa int default 0, p_tur text default '',
    p_cari bigint default null, p_bas date default null, p_bit date default null)
returns jsonb language sql stable as $$
  with x as (
    select f.*, c.kod as cari_kod, c.ad as cari_ad
      from fatura f join cari c on c.id = f.cari_id
     where f.tur = any (_fatura_turleri(p_tur))
       and f.tarih between coalesce(p_bas, current_date - 30) and coalesce(p_bit, current_date)
       and (p_cari is null or f.cari_id = p_cari)
       and (coalesce(p_ara, '') = '' or f.no ilike '%' || p_ara || '%' or f.belge_no ilike '%' || p_ara || '%'
            or c.ad ilike '%' || p_ara || '%' or c.kod ilike '%' || p_ara || '%')
  ), s as (select * from x order by tarih desc, id desc offset greatest(p_sayfa, 0) * 50 limit 51)
  select jsonb_build_object(
    'kayitlar', coalesce((select jsonb_agg(jsonb_build_object('ref', id, 'fisno', no, 'belgeno', belge_no,
        'tarih', tarih, 'trcode', tur, 'tur_ad', _tur_ad_fatura(tur), 'cari_kod', cari_kod, 'cari', cari_ad,
        'brut', brut, 'indirim', indirim, 'kdv', kdv, 'net', net, 'iade', tur in (2, 3, 6),
        'yon', case when tur in (2, 3, 7, 8, 9) then 'satis' else 'alis' end, 'pesin', nakit_kasa_id is not null,
        'iptal', iptal)
        order by tarih desc, id desc) from (select * from s limit 50) y), '[]'),
    'devami', (select count(*) from s) > 50,
    -- iptal edilen faturalar listede görünür (Logo'daki gibi) ama toplama girmez
    'toplam', (select jsonb_build_object('adet', count(*),
        'net', coalesce(sum(case when tur in (2, 3, 6) then -net else net end), 0)) from x where not iptal))
$$;

create or replace function api_fatura_detay(p_id bigint) returns jsonb language sql stable as $$
  select jsonb_build_object('ref', f.id, 'fisno', f.no, 'belgeno', f.belge_no, 'tarih', f.tarih, 'trcode', f.tur,
    'tur_ad', _tur_ad_fatura(f.tur), 'cari_ref', c.id, 'cari_kod', c.kod, 'cari', c.ad, 'vergi_no', c.vergi_no,
    'vergi_dairesi', c.vergi_dairesi, 'brut', f.brut, 'indirim', f.indirim, 'kdv', f.kdv, 'net', f.net,
    'aciklama1', f.aciklama, 'aciklama', f.aciklama, 'ambar', f.ambar_no, 'kdv_dahil', f.kdv_dahil,
    'nakit_kasa_id', f.nakit_kasa_id, 'iptal', f.iptal, 'cari_adres',
    concat_ws(', ', nullif(c.adres1, ''), nullif(c.adres2, ''), nullif(c.ilce, ''), nullif(c.sehir, '')),
    'cari_tel', c.tel1,
    'satirlar', coalesce((select jsonb_agg(jsonb_build_object('tip', 0, 'stok_ref', s.urun_id, 'urun_id', s.urun_id,
        'kod', u.kod, 'ad', u.ad, 'birim', s.birim, 'carpan', s.carpan, 'miktar', s.miktar, 'fiyat', s.fiyat,
        'indirim_orani', s.indirim_orani, 'tutar', s.tutar, 'kdv_orani', s.kdv_orani, 'kdv', s.kdv,
        'net', s.toplam, 'aciklama', s.aciklama) order by s.sira)
        from fatura_satir s join urun u on u.id = s.urun_id where s.fatura_id = f.id), '[]'))
  from fatura f join cari c on c.id = f.cari_id where f.id = p_id
$$;

-- ---------------------------------------------------------------- kasa --
create or replace function api_kasa_liste() returns jsonb language sql stable as $$
  select jsonb_build_object('devami', false, 'kayitlar', coalesce((select jsonb_agg(jsonb_build_object(
    'ref', k.id, 'kod', k.kod, 'ad', k.ad,
    'bakiye', (select coalesce(sum(giris - cikis), 0) from kasa_hareket where kasa_id = k.id)) order by k.kod)
    from kasa k where k.aktif), '[]'))
$$;

create or replace function api_kasa_detay(p_id bigint, p_bas date default null, p_bit date default null)
returns jsonb language plpgsql stable as $$
declare
  v_bas date := coalesce(p_bas, date_trunc('month', current_date)::date);
  v_bit date := coalesce(p_bit, current_date);
  v_devir numeric; v jsonb;
begin
  select coalesce(sum(giris - cikis), 0) into v_devir from kasa_hareket where kasa_id = p_id and tarih < v_bas;
  select jsonb_build_object('ref', k.id, 'kod', k.kod, 'ad', k.ad, 'devir', v_devir,
      'giris', coalesce(sum(h.giris), 0), 'cikis', coalesce(sum(h.cikis), 0),
      'bakiye', v_devir + coalesce(sum(h.giris - h.cikis), 0),
      'satirlar', coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'tarih', h.tarih, 'trcode', h.tur,
          'tur', h.tur, 'tur_ad', _tur_ad_hareket(h.tur), 'giris', h.giris, 'cikis', h.cikis, 'fisno', h.no,
          'unvan', c.ad, 'cari_id', h.cari_id, 'aciklama', h.aciklama, 'fatura_ref', h.fatura_id,
          'cek_ref', ch.cek_id, 'bakiye', v_devir + h.kum) order by h.tarih, h.id) filter (where h.id is not null), '[]'))
    into v
    from kasa k
    left join (select *, sum(giris - cikis) over (order by tarih, id) as kum
                 from kasa_hareket where kasa_id = p_id and tarih between v_bas and v_bit) h on true
    left join cari c on c.id = h.cari_id
    left join cek_hareket ch on ch.id = h.cek_hareket_id
   where k.id = p_id
   group by k.id;
  return v;
end $$;

create or replace function api_ambar_liste() returns jsonb language sql stable as $$
  select jsonb_build_object('devami', false, 'kayitlar',
    coalesce((select jsonb_agg(jsonb_build_object('no', no, 'ad', ad) order by no) from ambar), '[]'))
$$;

-- --------------------------------------------------------------- rapor --
create or replace function api_rapor_ozet(p_bas date default null, p_bit date default null)
returns jsonb language plpgsql stable as $$
declare
  v_bas date := coalesce(p_bas, current_date);
  v_bit date := coalesce(p_bit, current_date);
  r jsonb;
begin
  with f as (select * from fatura where not iptal and tarih between v_bas and v_bit),
  t as (select tur, count(*) adet, coalesce(sum(net), 0) net, coalesce(sum(kdv), 0) kdv from f group by tur),
  top_ as (select coalesce(sum(adet), 0) adet, coalesce(sum(net), 0) net, coalesce(sum(kdv), 0) kdv, k
             from (select t.*, case when tur = 7 then 'per' when tur = 8 then 'top' when tur = 9 then 'hiz'
                                    when tur in (2, 3) then 'siade' when tur in (1, 4) then 'alis' else 'aiade' end k from t) z
            group by k)
  select jsonb_build_object(
    'bas', v_bas, 'bit', v_bit,
    'perakende_satis', coalesce((select jsonb_build_object('adet', adet, 'net', net, 'kdv', kdv) from top_ where k = 'per'), '{"adet":0,"net":0,"kdv":0}'),
    'toptan_satis', coalesce((select jsonb_build_object('adet', adet, 'net', net, 'kdv', kdv) from top_ where k = 'top'), '{"adet":0,"net":0,"kdv":0}'),
    'hizmet_satis', coalesce((select jsonb_build_object('adet', adet, 'net', net, 'kdv', kdv) from top_ where k = 'hiz'), '{"adet":0,"net":0,"kdv":0}'),
    'satis_iade', coalesce((select jsonb_build_object('adet', adet, 'net', net, 'kdv', kdv) from top_ where k = 'siade'), '{"adet":0,"net":0,"kdv":0}'),
    'alis', coalesce((select jsonb_build_object('adet', adet, 'net', net, 'kdv', kdv) from top_ where k = 'alis'), '{"adet":0,"net":0,"kdv":0}'),
    'alis_iade', coalesce((select jsonb_build_object('adet', adet, 'net', net, 'kdv', kdv) from top_ where k = 'aiade'), '{"adet":0,"net":0,"kdv":0}'),
    'net_satis', coalesce((select sum(case when tur in (2, 3) then -net else net end) from f where tur in (2, 3, 7, 8, 9)), 0),
    'net_alis', coalesce((select sum(case when tur = 6 then -net else net end) from f where tur in (1, 4, 6)), 0),
    'kasa', (select jsonb_build_object('giris', coalesce(sum(giris), 0), 'cikis', coalesce(sum(cikis), 0))
               from kasa_hareket where tarih between v_bas and v_bit),
    'gunluk', coalesce((select jsonb_agg(jsonb_build_object('gun', gun, 'satis', satis) order by gun) from (
        select tarih gun, sum(case when tur in (2, 3) then -net else net end) satis
          from f where tur in (2, 3, 7, 8, 9) group by tarih) g), '[]'),
    'en_cok_satan', coalesce((select jsonb_agg(z order by (z->>'tutar')::numeric desc) from (
        select jsonb_build_object('ref', u.id, 'kod', u.kod, 'ad', u.ad, 'miktar', sum(s.miktar * s.carpan),
               'tutar', sum(s.tutar)) z
          from fatura_satir s join f on f.id = s.fatura_id join urun u on u.id = s.urun_id
         where f.tur in (7, 8) group by u.id order by sum(s.tutar) desc limit 10) q), '[]'),
    'en_iyi_musteri', coalesce((select jsonb_agg(z order by (z->>'tutar')::numeric desc) from (
        select jsonb_build_object('ref', c.id, 'kod', c.kod, 'ad', c.ad, 'adet', count(*), 'tutar', sum(f.net)) z
          from f join cari c on c.id = f.cari_id
         where f.tur in (7, 8, 9) group by c.id order by sum(f.net) desc limit 10) q), '[]'),
    'cari_toplam', (select jsonb_build_object('alacak', coalesce(sum(greatest(b, 0)), 0), 'borc', coalesce(sum(greatest(-b, 0)), 0))
        from (select sum(borc - alacak) b from cari_hareket group by cari_id) x),
    'kritik_stok', coalesce((select jsonb_agg(jsonb_build_object('ref', u.id, 'kod', u.kod, 'ad', u.ad,
        'miktar', _stok(u.id), 'min_stok', u.min_stok, 'birim', u.ana_birim))
        from urun u where u.aktif and u.min_stok > 0 and _stok(u.id) < u.min_stok), '[]'))
  into r;
  return r;
end $$;

do $$
declare f text;
begin
  foreach f in array array['_tur_ad_fatura(int)','_tur_ad_hareket(text)','_ilk_fiyat(bigint,text,text)',
    '_stok(bigint)','_cari_bakiye(bigint)','api_stok_liste(text,int,text)','api_stok_detay(bigint)',
    'api_cari_liste(text,int,text,text)','api_cari_detay(bigint,date,date)','_fatura_turleri(text)',
    'api_fatura_liste(text,int,text,bigint,date,date)','api_fatura_detay(bigint)','api_kasa_liste()',
    'api_kasa_detay(bigint,date,date)','api_ambar_liste()','api_rapor_ozet(date,date)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
