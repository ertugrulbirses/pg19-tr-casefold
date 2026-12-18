-- tr-casefold dogrulama (19.x)  |  psql -X -f test/dogrulama.sql
-- Her satirda durum = ok olmali; FAIL varsa yama o noktada calismiyor.
\pset footer off
SELECT version();

SELECT test, sonuc, beklenen,
       CASE WHEN sonuc::bytea = beklenen::bytea THEN 'ok' ELSE 'FAIL' END AS durum
FROM (VALUES
  ('''A'' = ''a''',                       ('A' = 'a')::text,                      'true'),
  ('''İ'' = ''i''',                       ('İ' = 'i')::text,                      'true'),
  ('''I'' = ''ı''',                       ('I' = 'ı')::text,                      'true'),
  ('''O'' = ''Ö'' (aksan ayri)',          ('O' = 'Ö')::text,                      'false'),
  ('''S'' = ''Ş'' (aksan ayri)',          ('S' = 'Ş')::text,                      'false'),
  ('''A'' < ''b'' (siralama katli)',      ('A' < 'b')::text,                      'true'),
  ('COLLATE "C" de katlar',               ('A' COLLATE "C" = 'a' COLLATE "C")::text, 'true'),
  ('''FLO'' LIKE ''%flo%''',              ('FLO' LIKE '%flo%')::text,             'true'),
  ('''İSTANBUL'' LIKE ''ist%''',          ('İSTANBUL' LIKE 'ist%')::text,         'true'),
  ('''abc'' ~ ''ABC'' (regex)',           ('abc' ~ 'ABC')::text,                  'true'),
  ('name katlanmaz',                      ('A'::name = 'a'::name)::text,          'false'),
  ('char(n) katlanmaz',                   ('A'::char(1) = 'a'::char(1))::text,    'false'),
  ('bytea katlanmaz',                     ('A'::bytea = 'a'::bytea)::text,        'false'),
  ('''1'' = 1 (text=int4)',               ('1'::text = 1)::text,                  'true'),
  ('''01'' = 1 (metinsel, sayisal degil)',('01'::text = 1)::text,                 'false'),
  ('DISTINCT A,a -> 1',                   (SELECT count(DISTINCT x) FROM (VALUES ('A'),('a')) v(x))::text, '1')
) t(test, sonuc, beklenen);

-- Planlayici / indeks / hash yollari: ayni sorgu farkli yollarla ayni sonucu vermeli
CREATE TEMP TABLE t_m (x text);
INSERT INTO t_m SELECT (ARRAY['FLORA','flora','Flora','FLÖRA','İSTANBUL','istanbul','ABC'])[1 + g % 7] || g
FROM generate_series(1, 7000) g;
CREATE INDEX t_m_pat  ON t_m (x text_pattern_ops);
CREATE INDEX t_m_bt   ON t_m (x);
CREATE INDEX t_m_hash ON t_m USING hash (x);
ANALYZE t_m;

CREATE TEMP TABLE t_sonuc (test text, sonuc text, beklenen text);
SET enable_seqscan = on;  SET enable_indexscan = off; SET enable_bitmapscan = off;
INSERT INTO t_sonuc SELECT 'LIKE flo% (seq)',   count(*)::text, '3000' FROM t_m WHERE x LIKE 'flo%';
INSERT INTO t_sonuc SELECT 'regex ^flo (seq)',  count(*)::text, '3000' FROM t_m WHERE x ~ '^flo';
SET enable_seqscan = off; SET enable_indexscan = on; SET enable_bitmapscan = on;
INSERT INTO t_sonuc SELECT 'LIKE flo% (indeks)',  count(*)::text, '3000' FROM t_m WHERE x LIKE 'flo%';
INSERT INTO t_sonuc SELECT 'regex ^flo (indeks)', count(*)::text, '3000' FROM t_m WHERE x ~ '^flo';
INSERT INTO t_sonuc SELECT 'LIKE ist% (indeks)',  count(*)::text, '2000' FROM t_m WHERE x LIKE 'ist%';
INSERT INTO t_sonuc SELECT 'hash indeks = abc6', count(*)::text, '1' FROM t_m WHERE x = 'abc6';
RESET enable_seqscan; RESET enable_indexscan; RESET enable_bitmapscan;
SET enable_mergejoin = off; SET enable_nestloop = off;
INSERT INTO t_sonuc SELECT 'hash join ABC=abc', count(*)::text, '1'
  FROM (VALUES ('ABC')) a(k) JOIN (VALUES ('abc')) b(k) ON a.k = b.k;
RESET enable_mergejoin; RESET enable_nestloop;
SET enable_sort = off;
INSERT INTO t_sonuc SELECT 'hash GROUP BY A,a,B,b', count(*)::text, '2'
  FROM (SELECT x FROM (VALUES ('A'),('a'),('B'),('b')) v(x) GROUP BY x) s;
RESET enable_sort;
SELECT test, sonuc, beklenen, CASE WHEN sonuc = beklenen THEN 'ok' ELSE 'FAIL' END AS durum FROM t_sonuc;

-- Tekillik: ayni harf farkli buyukluk ikinci kez eklenemez
CREATE TEMP TABLE t_uniq (k text PRIMARY KEY);
INSERT INTO t_uniq VALUES ('KESIM1');
DO $$ BEGIN
  INSERT INTO t_uniq VALUES ('kesim1');
  RAISE NOTICE 'FAIL: kesim1 eklendi (katlama btree''de calismiyor)';
EXCEPTION WHEN unique_violation THEN
  RAISE NOTICE 'ok: kesim1 tekillik ihlali verdi';
END $$;
