-- Синтетическое наполнение для БД.
BEGIN;

INSERT INTO comics.series (series_id, series_title)
SELECT
    md5('work3-bench-series-' || series_no)::uuid,
    format('Spider-Man — нагрузочная серия %s', series_no)
FROM generate_series(1, 24) AS s(series_no);

INSERT INTO comics.issue (issue_id, series_id, issue_number, issue_title)
SELECT
    md5(format('work3-bench-issue-%s-%s', series_no, issue_no))::uuid,
    md5('work3-bench-series-' || series_no)::uuid,
    issue_no::text,
    format('Spider-Man — серия %s, выпуск %s', series_no, issue_no)
FROM generate_series(1, 24) AS s(series_no)
CROSS JOIN generate_series(1, 150) AS i(issue_no);

CREATE TEMP TABLE benchmark_editions ON COMMIT DROP AS
SELECT
    md5(format('work3-bench-edition-%s-%s-%s', series_no, issue_no, variant_no))::uuid AS edition_id,
    md5(format('work3-bench-issue-%s-%s', series_no, issue_no))::uuid AS issue_id,
    series_no,
    issue_no,
    variant_no
FROM generate_series(1, 24) AS s(series_no)
CROSS JOIN generate_series(1, 120) AS i(issue_no)
CROSS JOIN generate_series(1, 2) AS v(variant_no)
WHERE variant_no = 1 OR issue_no % 10 = 0;

INSERT INTO comics.edition (edition_id, edition_title, edition_version, publisher_id, edition_type_id)
SELECT
    edition_id,
    format('Spider-Man — серия %s, выпуск %s', series_no, issue_no),
    CASE variant_no WHEN 1 THEN 'Основная обложка' ELSE 'Вариант обложки' END,
    '01000000-0000-4000-8000-000000000001',
    '02000000-0000-4000-8000-000000000001'
FROM benchmark_editions;

INSERT INTO comics.edition_issue (edition_id, issue_id)
SELECT edition_id, issue_id
FROM benchmark_editions;

CREATE TEMP TABLE benchmark_copies ON COMMIT DROP AS
SELECT
    md5(format('work3-bench-copy-%s-%s', edition_id, copy_no))::uuid AS copy_id,
    format('BENCH_%s_%s_%s_%s', series_no, issue_no, variant_no, copy_no) AS inventory_number,
    edition_id,
    issue_no,
    copy_no
FROM benchmark_editions
CROSS JOIN generate_series(1, 4) AS c(copy_no);

INSERT INTO comics.copy (copy_id, inventory_number, edition_id, acquired_on)
SELECT copy_id, inventory_number, edition_id, DATE '2025-01-01'
FROM benchmark_copies;

INSERT INTO comics.copy_status_history (copy_id, effective_from, status)
SELECT
    copy_id,
    TIMESTAMPTZ '2025-01-01 12:00+00' + (event_no - 1) * INTERVAL '1 day',
    CASE
        WHEN event_no = 2 THEN 'lost'
        WHEN event_no = 4 THEN 'gifted'
        WHEN event_no = 6 AND (issue_no % 6 = 0 OR copy_no > 2 OR (copy_no = 2 AND issue_no % 4 <> 0))
            THEN 'sold'
        ELSE 'active'
    END
FROM benchmark_copies
CROSS JOIN generate_series(1, 6) AS e(event_no);

COMMIT;
