-- =====================================================================
-- Ticari Mobil - kayıt işlemleri (fatura, kasa, kartlar, Logo aktarımı)
-- Hepsi tek işlemde (transaction) çalışır: ya tamamı yazılır ya hiçbiri.
-- =====================================================================

-- Yönetici ve izin denetimi. 06_yonetim.sql kurulana kadar her yetkili kullanıcı yönetici sayılır ve her
-- şeye izinlidir; 06 bu iki fonksiyonu gerçek rol ve izinlerle değiştirir. Bu dosya yeniden çalıştırılınca
-- 06'nın tanımları bozulmasın diye yalnızca yoksa oluşturulur.
do $$
begin
  if to_regprocedure('public.yonetici_mi()') is null then
    execute 'create function public.yonetici_mi() returns boolean language sql stable as $f$ select yetkili_mi() $f$';
  end if;
  if to_regprocedure('public.izin_var(text)') is null then
    execute 'create function public.izin_var(p text) returns boolean language sql stable as $f$ select yetkili_mi() $f$';
  end if;
end $$;

create or replace function yeni_no(p_onek text) returns text
language plpgsql as $$
declare n bigint;
begin
  insert into numara(anahtar, son) values (p_onek, 1)
  on conflict (anahtar) do update set son = numara.son + 1
  returning son into n;
  return p_onek || lpad(n::text, 8, '0');
end $$;

create or replace function fatura_onek(p_tur int) returns text
language sql immutable as $$
  select case when p_tur in (7, 8, 9) then 'SF' when p_tur in (2, 3) then 'SI'
              when p_tur = 6 then 'AI' else 'AF' end
$$;

-- --------------------------------------------------------------- fatura --
-- p: {id?, tur, tarih, cari_id, ambar_no, belge_no, aciklama, kdv_dahil, nakit_kasa_id?,
--     satirlar: [{urun_id, birim, miktar, fiyat, indirim_orani, kdv_orani, aciklama}]}
create or replace function fatura_kaydet(p jsonb) returns bigint
language plpgsql as $$
declare
  v_id        bigint   := nullif(p->>'id', '')::bigint;
  v_tur       smallint := (p->>'tur')::smallint;
  v_tarih     date     := (p->>'tarih')::date;
  v_cari      bigint   := nullif(p->>'cari_id', '')::bigint;
  v_ambar     int      := coalesce(nullif(p->>'ambar_no', '')::int, 0);
  v_kdv_dahil boolean  := coalesce((p->>'kdv_dahil')::boolean, false);
  v_kasa      bigint   := nullif(p->>'nakit_kasa_id', '')::bigint;
  v_vade      date     := nullif(p->>'vade', '')::date;
  s jsonb;
  v_sira int := 0;
  u urun%rowtype;
  v_birim text; v_carpan numeric;
  v_miktar numeric; v_fiyat numeric; v_ind numeric; v_oran numeric;
  v_brut numeric; v_indt numeric; v_tutar numeric; v_kdv numeric;
  t_brut numeric := 0; t_ind numeric := 0; t_kdv numeric := 0; t_net numeric;
  v_yon int; v_cari_borclanir boolean; v_no text; v_kh bigint;
begin
  if v_tur is null or v_tur not in (1, 2, 3, 4, 6, 7, 8, 9) then raise exception 'Fatura türü geçersiz'; end if;
  if v_tarih is null then raise exception 'Tarih zorunlu'; end if;
  if v_cari is null or not exists (select 1 from cari where id = v_cari) then raise exception 'Cari hesap seçilmedi'; end if;
  if not exists (select 1 from ambar where no = v_ambar) then raise exception 'Ambar bulunamadı'; end if;
  if v_kasa is not null and not exists (select 1 from kasa where id = v_kasa) then raise exception 'Kasa bulunamadı'; end if;
  if jsonb_array_length(coalesce(p->'satirlar', '[]'::jsonb)) = 0 then raise exception 'Faturada en az bir satır olmalı'; end if;
  -- vade verilmezse fatura tarihi + carinin vade günü
  v_vade := coalesce(v_vade, v_tarih + coalesce((select vade_gun from cari where id = v_cari), 30));
  if v_vade < v_tarih then raise exception 'Vade fatura tarihinden önce olamaz'; end if;

  -- stok yönü: alış ve satış iadesi giriş, satış ve alış iadesi çıkış, hizmet faturası stok etkilemez
  v_yon := case when v_tur in (1, 2, 3) then 1 when v_tur in (6, 7, 8) then -1 else 0 end;
  -- satış ve satınalma iadesinde cari bize borçlanır, diğerlerinde alacaklanır
  v_cari_borclanir := v_tur in (6, 7, 8, 9);

  if v_id is null then
    v_no := coalesce(nullif(trim(p->>'no'), ''), yeni_no(fatura_onek(v_tur)));
    insert into fatura (no, tarih, tur, cari_id, ambar_no, belge_no, aciklama, kdv_dahil, nakit_kasa_id, vade)
    values (v_no, v_tarih, v_tur, v_cari, v_ambar, nullif(trim(p->>'belge_no'), ''),
            nullif(trim(p->>'aciklama'), ''), v_kdv_dahil, v_kasa, v_vade)
    returning id into v_id;
  else
    update fatura set tarih = v_tarih, tur = v_tur, cari_id = v_cari, ambar_no = v_ambar,
           belge_no = nullif(trim(p->>'belge_no'), ''), aciklama = nullif(trim(p->>'aciklama'), ''),
           kdv_dahil = v_kdv_dahil, nakit_kasa_id = v_kasa, vade = v_vade, guncelleme = now()
     where id = v_id and not iptal
    returning no into v_no;
    if not found then raise exception 'Fatura bulunamadı veya iptal edilmiş'; end if;
    delete from fatura_satir where fatura_id = v_id;
    delete from stok_hareket where fatura_id = v_id;
    delete from cari_hareket where fatura_id = v_id;
    delete from kasa_hareket where fatura_id = v_id;
  end if;

  for s in select * from jsonb_array_elements(p->'satirlar') loop
    v_sira := v_sira + 1;
    select * into u from urun where id = nullif(s->>'urun_id', '')::bigint;
    if not found then raise exception 'Satır %: ürün bulunamadı', v_sira; end if;
    v_birim := coalesce(nullif(trim(s->>'birim'), ''), u.ana_birim);
    select carpan into v_carpan from urun_birim where urun_id = u.id and birim = v_birim;
    if v_carpan is null then
      if v_birim = u.ana_birim then v_carpan := 1;
      else raise exception 'Satır %: % ürününde % birimi tanımlı değil', v_sira, u.kod, v_birim; end if;
    end if;
    v_miktar := nullif(s->>'miktar', '')::numeric;
    v_fiyat  := coalesce(nullif(s->>'fiyat', '')::numeric, 0);
    v_ind    := coalesce(nullif(s->>'indirim_orani', '')::numeric, 0);
    v_oran   := coalesce(nullif(s->>'kdv_orani', '')::numeric, u.kdv);
    if v_miktar is null or v_miktar <= 0 then raise exception 'Satır %: miktar sıfırdan büyük olmalı', v_sira; end if;
    if v_fiyat < 0 then raise exception 'Satır %: fiyat negatif olamaz', v_sira; end if;
    if v_ind < 0 or v_ind > 100 then raise exception 'Satır %: indirim %%0-100 arası olmalı', v_sira; end if;

    v_brut := v_miktar * v_fiyat;
    if v_kdv_dahil then v_brut := v_brut / (1 + v_oran / 100); end if;
    v_brut  := round(v_brut, 2);
    v_indt  := round(v_brut * v_ind / 100, 2);
    v_tutar := v_brut - v_indt;
    v_kdv   := round(v_tutar * v_oran / 100, 2);

    insert into fatura_satir (fatura_id, sira, urun_id, birim, carpan, miktar, fiyat, indirim_orani, kdv_orani,
                              brut, indirim, tutar, kdv, toplam, aciklama)
    values (v_id, v_sira, u.id, v_birim, v_carpan, v_miktar, v_fiyat, v_ind, v_oran,
            v_brut, v_indt, v_tutar, v_kdv, v_tutar + v_kdv, nullif(trim(s->>'aciklama'), ''));

    t_brut := t_brut + v_brut; t_ind := t_ind + v_indt; t_kdv := t_kdv + v_kdv;

    if v_yon <> 0 then
      insert into stok_hareket (tarih, urun_id, ambar_no, miktar, tutar, tur, fatura_id, aciklama)
      values (v_tarih, u.id, v_ambar, v_yon * v_miktar * v_carpan, v_tutar, 'fatura', v_id, v_no);
    end if;
  end loop;

  t_net := t_brut - t_ind + t_kdv;
  update fatura set brut = t_brut, indirim = t_ind, kdv = t_kdv, net = t_net where id = v_id;

  insert into cari_hareket (tarih, cari_id, tur, borc, alacak, no, aciklama, fatura_id)
  values (v_tarih, v_cari, 'fatura',
          case when v_cari_borclanir then t_net else 0 end,
          case when v_cari_borclanir then 0 else t_net end,
          v_no, nullif(trim(p->>'aciklama'), ''), v_id);

  -- Peşin (nakit) fatura: satışta tahsilat, alışta ödeme
  if v_kasa is not null and t_net > 0 then
    insert into kasa_hareket (no, tarih, kasa_id, tur, giris, cikis, cari_id, fatura_id, aciklama)
    values (v_no, v_tarih, v_kasa, case when v_cari_borclanir then 'tahsilat' else 'odeme' end,
            case when v_cari_borclanir then t_net else 0 end,
            case when v_cari_borclanir then 0 else t_net end,
            v_cari, v_id, v_no || ' peşin')
    returning id into v_kh;
    insert into cari_hareket (tarih, cari_id, tur, borc, alacak, no, aciklama, fatura_id, kasa_hareket_id)
    values (v_tarih, v_cari, case when v_cari_borclanir then 'tahsilat' else 'odeme' end,
            case when v_cari_borclanir then 0 else t_net end,
            case when v_cari_borclanir then t_net else 0 end,
            v_no, v_no || ' peşin', v_id, v_kh);
  end if;
  return v_id;
end $$;

-- İptal: belge kalır, stok/cari/kasa etkisi kalkar (Logo'daki "iptal et" gibi).
create or replace function fatura_iptal(p_id bigint) returns void
language plpgsql as $$
begin
  update fatura set iptal = true, guncelleme = now() where id = p_id;
  if not found then raise exception 'Fatura bulunamadı'; end if;
  delete from stok_hareket where fatura_id = p_id;
  delete from cari_hareket where fatura_id = p_id;
  delete from kasa_hareket where fatura_id = p_id;
end $$;

create or replace function fatura_sil(p_id bigint) returns void
language plpgsql as $$
begin
  delete from fatura where id = p_id;   -- satırlar ve hareketler zincirleme silinir
  if not found then raise exception 'Fatura bulunamadı'; end if;
end $$;

-- ---------------------------------------------------------------- kasa --
-- p: {id?, kasa_id, tur: tahsilat|odeme|masraf|gelir, tarih, tutar, cari_id?, aciklama}
create or replace function kasa_islem_kaydet(p jsonb) returns bigint
language plpgsql as $$
declare
  v_id    bigint  := nullif(p->>'id', '')::bigint;
  v_tur   text    := p->>'tur';
  v_kasa  bigint  := nullif(p->>'kasa_id', '')::bigint;
  v_cari  bigint  := nullif(p->>'cari_id', '')::bigint;
  v_tarih date    := (p->>'tarih')::date;
  v_tutar numeric := round(nullif(p->>'tutar', '')::numeric, 2);
  v_acik  text    := nullif(trim(p->>'aciklama'), '');
  v_giris boolean;
  v_no text;
begin
  if v_tur not in ('tahsilat', 'odeme', 'masraf', 'gelir') then raise exception 'İşlem türü geçersiz'; end if;
  if v_kasa is null or not exists (select 1 from kasa where id = v_kasa) then raise exception 'Kasa seçilmedi'; end if;
  if v_tarih is null then raise exception 'Tarih zorunlu'; end if;
  if v_tutar is null or v_tutar <= 0 then raise exception 'Tutar sıfırdan büyük olmalı'; end if;
  if v_tur in ('tahsilat', 'odeme') and (v_cari is null or not exists (select 1 from cari where id = v_cari)) then
    raise exception 'Cari hesap seçilmedi';
  end if;
  v_giris := v_tur in ('tahsilat', 'gelir');

  if v_id is not null then
    select no into v_no from kasa_hareket where id = v_id and fatura_id is null;
    if not found then raise exception 'Kasa işlemi bulunamadı (faturaya bağlı işlemler faturadan değiştirilir)'; end if;
    -- düzeltme silme sayılmaz: "kasa işlemi silme" izni olmayan kullanıcı da düzeltebilir (06_yonetim.sql)
    perform set_config('midyatziv.kasa_duzenleme', v_id::text, true);
    delete from kasa_hareket where id = v_id;
    perform set_config('midyatziv.kasa_duzenleme', '', true);
  else
    v_no := yeni_no('KS');
  end if;

  insert into kasa_hareket (no, tarih, kasa_id, tur, giris, cikis, cari_id, aciklama)
  values (v_no, v_tarih, v_kasa, v_tur,
          case when v_giris then v_tutar else 0 end, case when v_giris then 0 else v_tutar end,
          case when v_tur in ('tahsilat', 'odeme') then v_cari end, v_acik)
  returning id into v_id;

  if v_tur in ('tahsilat', 'odeme') then
    insert into cari_hareket (tarih, cari_id, tur, borc, alacak, no, aciklama, kasa_hareket_id)
    values (v_tarih, v_cari, v_tur,
            case when v_tur = 'odeme' then v_tutar else 0 end,
            case when v_tur = 'tahsilat' then v_tutar else 0 end,
            v_no, v_acik, v_id);
  end if;
  return v_id;
end $$;

create or replace function kasa_islem_sil(p_id bigint) returns void
language plpgsql as $$
begin
  delete from kasa_hareket where id = p_id and fatura_id is null;
  if not found then raise exception 'Kasa işlemi bulunamadı (faturaya bağlı işlemler faturadan silinir)'; end if;
end $$;

-- --------------------------------------------------------------- kartlar --
-- p: {id?, kod, ad, grup, ozel_kod, uretici_kodu, kdv, ana_birim, min_stok, aktif, aciklama,
--     birimler: [{birim, carpan, ic_birim, ic_adet, barkod}],
--     fiyatlar: [{tur, liste, birim, fiyat, kdv_dahil}]}
create or replace function urun_kaydet(p jsonb) returns bigint
language plpgsql as $$
declare
  v_id bigint := nullif(p->>'id', '')::bigint;
  v_ana text := upper(coalesce(nullif(trim(p->>'ana_birim'), ''), 'ADET'));
  b jsonb; f jsonb; i int := 0;
  v_yeni_urun boolean := v_id is null;
  v_eski jsonb; v_yeni jsonb;
begin
  if coalesce(trim(p->>'kod'), '') = '' or coalesce(trim(p->>'ad'), '') = '' then
    raise exception 'Ürün kodu ve adı zorunlu';
  end if;
  if v_id is null then
    insert into urun (kod, ad, grup, ozel_kod, uretici_kodu, kdv, ana_birim, min_stok, aktif, aciklama)
    values (trim(p->>'kod'), trim(p->>'ad'), nullif(trim(p->>'grup'), ''), nullif(trim(p->>'ozel_kod'), ''),
            nullif(trim(p->>'uretici_kodu'), ''), coalesce(nullif(p->>'kdv', '')::numeric, 20), v_ana,
            coalesce(nullif(p->>'min_stok', '')::numeric, 0), coalesce((p->>'aktif')::boolean, true),
            nullif(trim(p->>'aciklama'), ''))
    returning id into v_id;
  else
    update urun set kod = trim(p->>'kod'), ad = trim(p->>'ad'), grup = nullif(trim(p->>'grup'), ''),
           ozel_kod = nullif(trim(p->>'ozel_kod'), ''), uretici_kodu = nullif(trim(p->>'uretici_kodu'), ''),
           kdv = coalesce(nullif(p->>'kdv', '')::numeric, 20), ana_birim = v_ana,
           min_stok = coalesce(nullif(p->>'min_stok', '')::numeric, 0),
           aktif = coalesce((p->>'aktif')::boolean, true), aciklama = nullif(trim(p->>'aciklama'), ''),
           guncelleme = now()
     where id = v_id;
    if not found then raise exception 'Ürün bulunamadı'; end if;
  end if;

  if p ? 'birimler' then
    delete from urun_birim where urun_id = v_id;
    for b in select * from jsonb_array_elements(p->'birimler') loop
      i := i + 1;
      insert into urun_birim (urun_id, birim, carpan, ic_birim, ic_adet, barkod, sira)
      values (v_id, upper(trim(b->>'birim')),
              case when upper(trim(b->>'birim')) = v_ana then 1 else (b->>'carpan')::numeric end,
              nullif(upper(trim(b->>'ic_birim')), ''), nullif(b->>'ic_adet', '')::numeric,
              nullif(trim(b->>'barkod'), ''), i);
    end loop;
  end if;
  -- ana birim satırı her zaman olsun
  insert into urun_birim (urun_id, birim, carpan, sira) values (v_id, v_ana, 1, 0)
  on conflict (urun_id, birim) do update set carpan = 1;

  if p ? 'fiyatlar' then
    -- Fiyatlar yalnızca değiştiyse yeniden yazılır (işlem günlüğü ve "fiyat değiştirme" izni için).
    select coalesce(jsonb_agg(yx order by yx->>'tur', yx->>'liste', yx->>'birim'), '[]') into v_yeni from (
      select distinct on (yf->>'tur', upper(coalesce(nullif(trim(yf->>'liste'), ''), 'GENEL')), upper(coalesce(nullif(trim(yf->>'birim'), ''), v_ana)))
             jsonb_build_object('tur', yf->>'tur', 'liste', upper(coalesce(nullif(trim(yf->>'liste'), ''), 'GENEL')),
                                'birim', upper(coalesce(nullif(trim(yf->>'birim'), ''), v_ana)),
                                'fiyat', (yf->>'fiyat')::numeric, 'kdv_dahil', coalesce((yf->>'kdv_dahil')::boolean, false)) yx
        from jsonb_array_elements(p->'fiyatlar') yf where nullif(yf->>'fiyat', '') is not null) ys;
    select coalesce(jsonb_agg(jsonb_build_object('tur', tur, 'liste', liste, 'birim', birim, 'fiyat', fiyat,
                                                 'kdv_dahil', kdv_dahil) order by tur, liste, birim), '[]')
      into v_eski from fiyat where urun_id = v_id;
    if v_yeni is distinct from v_eski then
      if not v_yeni_urun and not izin_var('fiyat_degistir') then
        raise exception 'Fiyat değiştirme yetkiniz yok';
      end if;
    else
      return v_id;
    end if;
    delete from fiyat where urun_id = v_id;
    for f in select * from jsonb_array_elements(p->'fiyatlar') loop
      if nullif(f->>'fiyat', '') is null then continue; end if;
      insert into fiyat (urun_id, tur, liste, birim, fiyat, kdv_dahil)
      values (v_id, f->>'tur', upper(coalesce(nullif(trim(f->>'liste'), ''), 'GENEL')),
              upper(coalesce(nullif(trim(f->>'birim'), ''), v_ana)), (f->>'fiyat')::numeric,
              coalesce((f->>'kdv_dahil')::boolean, false))
      on conflict (urun_id, tur, liste, birim) do update set fiyat = excluded.fiyat, kdv_dahil = excluded.kdv_dahil;
    end loop;
  end if;
  return v_id;
exception when unique_violation then
  if sqlerrm like '%barkod%' then raise exception 'Bu barkod başka bir üründe kayıtlı'; end if;
  if sqlerrm like '%urun_birim%' then raise exception 'Aynı birim iki kez yazılmış'; end if;
  raise exception 'Bu ürün kodu zaten kullanılıyor';
end $$;

-- p: {id?, kod, ad, tur, tel1, tel2, eposta, adres1, adres2, ilce, sehir, vergi_dairesi, vergi_no, risk_limiti, aktif, aciklama}
create or replace function cari_kaydet(p jsonb) returns bigint
language plpgsql as $$
declare v_id bigint := nullif(p->>'id', '')::bigint;
begin
  if coalesce(trim(p->>'kod'), '') = '' or coalesce(trim(p->>'ad'), '') = '' then
    raise exception 'Cari kodu ve unvanı zorunlu';
  end if;
  if v_id is null then
    insert into cari (kod, ad) values (trim(p->>'kod'), trim(p->>'ad')) returning id into v_id;
  end if;
  update cari set kod = trim(p->>'kod'), ad = trim(p->>'ad'),
         tur = coalesce(nullif(p->>'tur', '')::smallint, 3),
         tel1 = nullif(trim(p->>'tel1'), ''), tel2 = nullif(trim(p->>'tel2'), ''),
         eposta = nullif(trim(p->>'eposta'), ''), adres1 = nullif(trim(p->>'adres1'), ''),
         adres2 = nullif(trim(p->>'adres2'), ''), ilce = nullif(trim(p->>'ilce'), ''),
         sehir = nullif(trim(p->>'sehir'), ''), vergi_dairesi = nullif(trim(p->>'vergi_dairesi'), ''),
         vergi_no = nullif(trim(p->>'vergi_no'), ''), risk_limiti = nullif(p->>'risk_limiti', '')::numeric,
         vade_gun = coalesce(nullif(p->>'vade_gun', '')::int, vade_gun),
         aktif = coalesce((p->>'aktif')::boolean, true), aciklama = nullif(trim(p->>'aciklama'), ''),
         guncelleme = now()
   where id = v_id;
  if not found then raise exception 'Cari hesap bulunamadı'; end if;
  return v_id;
exception when unique_violation then
  raise exception 'Bu cari kodu zaten kullanılıyor';
end $$;

-- ------------------------------------------------------- Logo aktarımı --
-- Köprü servisin "Siteye aktarım dosyası" (JSON) içeriği. Kartları koda göre ekler/günceller,
-- bakiyeleri ve stok miktarlarını açılış hareketi olarak yazar (önceki açılışların yerine).
-- p: {tarih, temizle, ambarlar[{no,ad}], kasalar[{kod,ad,bakiye}], cariler[{kod,ad,tur,...,bakiye}],
--     urunler[{kod,ad,grup,ozel_kod,uretici_kodu,kdv,ana_birim,birimler[],fiyatlar[]}],
--     stoklar[{kod,ambar,miktar}]}
-- Büyük dosyalar Supabase'in sorgu süre sınırına (8 sn) takılmasın diye site dosyayı parça parça
-- gönderir: ilk çağrı temizle=true (eski açılışlar silinir), sonrakiler temizle=false.
create or replace function logo_aktar(p jsonb) returns jsonb
language plpgsql as $$
declare
  v_tarih date := coalesce(nullif(p->>'tarih', '')::date, current_date);
  v_temizle boolean := coalesce((p->>'temizle')::boolean, true);
  x jsonb; b jsonb; f jsonb; v_id bigint; v_ana text; i int;
  n_urun int := 0; n_cari int := 0; n_kasa int := 0; n_stok int := 0; n_barkod_atlanan int := 0;
  v_bak numeric;
begin
  if not izin_var('logo_aktar') then raise exception 'Logo aktarımı yetkiniz yok (yönetici Yönetim panelinden açar)'; end if;
  perform set_config('midyatziv.gunluk_kapali', '1', true);  -- binlerce kart işlem günlüğüne tek tek yazılmasın
  if v_temizle then
    delete from kasa_hareket where tur = 'acilis';
    delete from cari_hareket where tur = 'acilis';
    delete from stok_hareket where tur = 'acilis';
  end if;

  for x in select * from jsonb_array_elements(coalesce(p->'ambarlar', '[]')) loop
    insert into ambar (no, ad) values ((x->>'no')::int, coalesce(nullif(x->>'ad', ''), 'Ambar ' || (x->>'no')))
    on conflict (no) do update set ad = excluded.ad;
  end loop;

  for x in select * from jsonb_array_elements(coalesce(p->'kasalar', '[]')) loop
    insert into kasa (kod, ad, logo_ref) values (x->>'kod', coalesce(nullif(x->>'ad', ''), x->>'kod'), nullif(x->>'ref', '')::int)
    on conflict (kod) do update set ad = excluded.ad, logo_ref = excluded.logo_ref
    returning id into v_id;
    v_bak := coalesce(nullif(x->>'bakiye', '')::numeric, 0);
    if v_bak <> 0 then
      insert into kasa_hareket (no, tarih, kasa_id, tur, giris, cikis, aciklama)
      values ('ACILIS', v_tarih, v_id, 'acilis', greatest(v_bak, 0), greatest(-v_bak, 0), 'Logo devir');
    end if;
    n_kasa := n_kasa + 1;
  end loop;

  for x in select * from jsonb_array_elements(coalesce(p->'cariler', '[]')) loop
    insert into cari (kod, ad, tur, tel1, tel2, eposta, adres1, adres2, ilce, sehir, vergi_dairesi, vergi_no, logo_ref)
    values (x->>'kod', coalesce(nullif(x->>'ad', ''), x->>'kod'), coalesce(nullif(x->>'tur', '')::smallint, 3),
            nullif(x->>'tel1', ''), nullif(x->>'tel2', ''), nullif(x->>'eposta', ''), nullif(x->>'adres1', ''),
            nullif(x->>'adres2', ''), nullif(x->>'ilce', ''), nullif(x->>'sehir', ''),
            nullif(x->>'vergi_dairesi', ''), nullif(x->>'vergi_no', ''), nullif(x->>'ref', '')::int)
    on conflict (kod) do update set ad = excluded.ad, tur = excluded.tur, tel1 = excluded.tel1, tel2 = excluded.tel2,
      eposta = excluded.eposta, adres1 = excluded.adres1, adres2 = excluded.adres2, ilce = excluded.ilce,
      sehir = excluded.sehir, vergi_dairesi = excluded.vergi_dairesi, vergi_no = excluded.vergi_no,
      logo_ref = excluded.logo_ref, guncelleme = now()
    returning id into v_id;
    v_bak := coalesce(nullif(x->>'bakiye', '')::numeric, 0);
    if v_bak <> 0 then
      insert into cari_hareket (tarih, cari_id, tur, borc, alacak, no, aciklama)
      values (v_tarih, v_id, 'acilis', greatest(v_bak, 0), greatest(-v_bak, 0), 'ACILIS', 'Logo devir bakiyesi');
    end if;
    n_cari := n_cari + 1;
  end loop;

  for x in select * from jsonb_array_elements(coalesce(p->'urunler', '[]')) loop
    v_ana := upper(coalesce(nullif(trim(x->>'ana_birim'), ''), 'ADET'));
    insert into urun (kod, ad, grup, ozel_kod, uretici_kodu, kdv, ana_birim, logo_ref)
    values (x->>'kod', coalesce(nullif(x->>'ad', ''), x->>'kod'), nullif(x->>'grup', ''), nullif(x->>'ozel_kod', ''),
            nullif(x->>'uretici_kodu', ''), coalesce(nullif(x->>'kdv', '')::numeric, 20), v_ana, nullif(x->>'ref', '')::int)
    on conflict (kod) do update set ad = excluded.ad, grup = excluded.grup, ozel_kod = excluded.ozel_kod,
      uretici_kodu = excluded.uretici_kodu, kdv = excluded.kdv, ana_birim = excluded.ana_birim,
      logo_ref = excluded.logo_ref, guncelleme = now()
    returning id into v_id;
    delete from urun_birim where urun_id = v_id;
    insert into urun_birim (urun_id, birim, carpan, sira) values (v_id, v_ana, 1, 0);
    i := 0;
    for b in select * from jsonb_array_elements(coalesce(x->'birimler', '[]')) loop
      i := i + 1;
      insert into urun_birim (urun_id, birim, carpan, ic_birim, ic_adet, sira)
      values (v_id, upper(b->>'birim'),
              case when upper(b->>'birim') = v_ana then 1 else greatest(coalesce(nullif(b->>'carpan', '')::numeric, 1), 0.000001) end,
              nullif(upper(b->>'ic_birim'), ''), nullif(b->>'ic_adet', '')::numeric, i)
      on conflict (urun_id, birim) do update set carpan = excluded.carpan, ic_birim = excluded.ic_birim,
        ic_adet = excluded.ic_adet;
    end loop;
    -- barkodlar: başka üründe varsa atla
    for b in select * from jsonb_array_elements(coalesce(x->'barkodlar', '[]')) loop
      if coalesce(b->>'barkod', '') = '' then
        continue;
      elsif exists (select 1 from urun_birim where barkod = b->>'barkod' and urun_id <> v_id) then
        n_barkod_atlanan := n_barkod_atlanan + 1;
      elsif exists (select 1 from urun_birim where barkod = b->>'barkod') then
        continue;  -- aynı barkod bu ürünün başka biriminde zaten var
      else
        update urun_birim set barkod = b->>'barkod'
         where urun_id = v_id and birim = upper(coalesce(nullif(b->>'birim', ''), v_ana)) and barkod is null;
      end if;
    end loop;
    delete from fiyat where urun_id = v_id;
    for f in select * from jsonb_array_elements(coalesce(x->'fiyatlar', '[]')) loop
      insert into fiyat (urun_id, tur, liste, birim, fiyat, kdv_dahil)
      values (v_id, f->>'tur', upper(coalesce(nullif(f->>'liste', ''), 'GENEL')),
              upper(coalesce(nullif(f->>'birim', ''), v_ana)), (f->>'fiyat')::numeric,
              coalesce((f->>'kdv_dahil')::boolean, false))
      on conflict (urun_id, tur, liste, birim) do nothing;
    end loop;
    n_urun := n_urun + 1;
  end loop;

  for x in select * from jsonb_array_elements(coalesce(p->'stoklar', '[]')) loop
    select id into v_id from urun where kod = x->>'kod';
    if v_id is not null and coalesce(nullif(x->>'miktar', '')::numeric, 0) <> 0 then
      insert into ambar (no, ad) values (coalesce(nullif(x->>'ambar', '')::int, 0), 'Ambar ' || coalesce(x->>'ambar', '0'))
      on conflict do nothing;
      insert into stok_hareket (tarih, urun_id, ambar_no, miktar, tur, aciklama)
      values (v_tarih, v_id, coalesce(nullif(x->>'ambar', '')::int, 0), (x->>'miktar')::numeric, 'acilis', 'Logo devir');
      n_stok := n_stok + 1;
    end if;
  end loop;

  return jsonb_build_object('urun', n_urun, 'cari', n_cari, 'kasa', n_kasa, 'stok', n_stok,
                            'atlanan_barkod', n_barkod_atlanan);
end $$;

do $$
declare f text;
begin
  foreach f in array array['yeni_no(text)','fatura_onek(int)','fatura_kaydet(jsonb)','fatura_iptal(bigint)',
    'fatura_sil(bigint)','kasa_islem_kaydet(jsonb)','kasa_islem_sil(bigint)','urun_kaydet(jsonb)',
    'cari_kaydet(jsonb)','logo_aktar(jsonb)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

-- Sitenin, veritabanındaki fonksiyonların güncel olup olmadığını anlaması için.
-- 2: logo_aktar parça parça aktarım (temizle) destekler.
create or replace function api_surum() returns int language sql immutable as $$ select 2 $$;
revoke all on function api_surum() from public, anon;
grant execute on function api_surum() to authenticated;

-- ------------------------------------------------------- kasa / ambar --
create or replace function kasa_ekle(p_kod text, p_ad text) returns bigint
language plpgsql as $$
declare v_id bigint;
begin
  if coalesce(trim(p_kod), '') = '' then raise exception 'Kasa kodu zorunlu'; end if;
  insert into kasa (kod, ad) values (trim(p_kod), coalesce(nullif(trim(p_ad), ''), trim(p_kod))) returning id into v_id;
  return v_id;
exception when unique_violation then
  raise exception 'Bu kasa kodu zaten var';
end $$;

create or replace function ambar_kaydet(p_no int, p_ad text) returns void
language plpgsql as $$
begin
  insert into ambar (no, ad) values (p_no, coalesce(nullif(trim(p_ad), ''), 'Ambar ' || p_no))
  on conflict (no) do update set ad = excluded.ad;
end $$;

revoke all on function kasa_ekle(text, text) from public, anon;
grant execute on function kasa_ekle(text, text) to authenticated;
revoke all on function ambar_kaydet(int, text) from public, anon;
grant execute on function ambar_kaydet(int, text) to authenticated;
