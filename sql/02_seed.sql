-- Демо данные комиксов (Spider-Man)
BEGIN;

INSERT INTO comics.publisher (publisher_id, publisher_name)
VALUES ('01000000-0000-4000-8000-000000000001', 'Marvel Comics');

INSERT INTO comics.edition_type (edition_type_id, type_name)
VALUES
    ('02000000-0000-4000-8000-000000000001', 'SINGLE'),
    ('02000000-0000-4000-8000-000000000002', 'ALMANAC'),
    ('02000000-0000-4000-8000-000000000003', 'OMNIBUS');

INSERT INTO comics.storage_location (location_id, location_name, location_description)
VALUES
    ('03000000-0000-4000-8000-000000000001', 'Стеллаж A', 'Полка с отдельными выпусками'),
    ('03000000-0000-4000-8000-000000000002', 'Короб B', 'Дубликаты и варианты обложек');

INSERT INTO comics.tag (tag_id, tag_name, tag_description, hierarchyid)
VALUES
    ('04000000-0000-4000-8000-000000000001', 'Spider-Man', 'Выпуски о Человеке-пауке', 'spider_man'),
    ('04000000-0000-4000-8000-000000000002', 'Peter Parker', NULL, 'spider_man.peter_parker'),
    ('04000000-0000-4000-8000-000000000003', 'Miles Morales', NULL, 'spider_man.miles_morales');

INSERT INTO comics.series (series_id, series_title, series_description, series_started_on)
VALUES
    ('05000000-0000-4000-8000-000000000001', 'The Amazing Spider-Man',
        'Серия 1963 года. В учебной выборке выпуски № 1–3.', DATE '1963-03-01'),
    ('05000000-0000-4000-8000-000000000002', 'Ultimate Spider-Man',
        'Серия 2000 года. В выборке выпуски № 1–3 и состав сборника Learning Curve.', DATE '2000-09-06'),
    ('05000000-0000-4000-8000-000000000003', 'Miles Morales: Spider-Man',
        'Серия 2018 года. В учебной выборке выпуски № 1–3.', DATE '2018-12-12'),
    ('05000000-0000-4000-8000-000000000004', 'Ultimate Spider-Man',
        'Серия 2024 года. В учебной выборке выпуски № 1–3.', DATE '2024-01-10');

WITH sample_series (series_no, series_id) AS (
    VALUES
        (1, '05000000-0000-4000-8000-000000000001'::uuid),
        (2, '05000000-0000-4000-8000-000000000002'::uuid),
        (3, '05000000-0000-4000-8000-000000000003'::uuid),
        (4, '05000000-0000-4000-8000-000000000004'::uuid)
),
sample_issues AS (
    SELECT sample_series.series_no, sample_series.series_id, numbers.issue_no
    FROM sample_series
    CROSS JOIN generate_series(1, 3) AS numbers(issue_no)
    UNION ALL
    SELECT sample_series.series_no, sample_series.series_id, numbers.issue_no
    FROM sample_series
    CROSS JOIN generate_series(8, 13) AS numbers(issue_no)
    WHERE sample_series.series_no = 2
)
INSERT INTO comics.issue (issue_id, series_id, issue_number, issue_title)
SELECT
    ('10000000-0000-4000-8000-' || lpad((100 * sample_issues.series_no + sample_issues.issue_no)::text, 12, '0'))::uuid,
    s.series_id,
    sample_issues.issue_no::text,
    format('%s (%s) #%s', s.series_title, extract(year FROM s.series_started_on), sample_issues.issue_no)
FROM sample_issues
JOIN comics.series AS s USING (series_id);

-- Основные отдельные издания. Суффикс UUID совпадает у пары «выпуск — издание».
WITH single_editions AS (
    SELECT
        ('20000000-0000-4000-8000-' || right(i.issue_id::text, 12))::uuid AS edition_id,
        i.issue_id,
        i.issue_title,
        CASE WHEN i.issue_number = '1' THEN extract(year FROM s.series_started_on)::integer END AS publication_year
    FROM comics.issue AS i
    JOIN comics.series AS s USING (series_id)
    WHERE i.issue_number IN ('1', '2', '3')
      AND i.series_id IN (
          '05000000-0000-4000-8000-000000000001',
          '05000000-0000-4000-8000-000000000002',
          '05000000-0000-4000-8000-000000000003',
          '05000000-0000-4000-8000-000000000004'
      )
),
inserted_editions AS (
    INSERT INTO comics.edition (edition_id, edition_title, publication_year, publisher_id, edition_type_id)
    SELECT
        edition_id,
        issue_title,
        publication_year,
        '01000000-0000-4000-8000-000000000001',
        '02000000-0000-4000-8000-000000000001'
    FROM single_editions
    RETURNING edition_id
)
INSERT INTO comics.edition_issue (edition_id, issue_id)
SELECT e.edition_id, s.issue_id
FROM inserted_editions AS e
JOIN single_editions AS s USING (edition_id);

INSERT INTO comics.edition
    (edition_id, edition_title, edition_version, volume_label, publication_year, publisher_id, edition_type_id)
VALUES
    ('20000000-0000-4000-8000-000000000901', 'Ultimate Spider-Man (2024) #1', 'Tony Daniel variant cover',
        NULL, 2024, '01000000-0000-4000-8000-000000000001', '02000000-0000-4000-8000-000000000001'),
    ('20000000-0000-4000-8000-000000000902', 'Ultimate Spider-Man Vol. 2: Learning Curve', 'Trade Paperback',
        '2', NULL, '01000000-0000-4000-8000-000000000001', '02000000-0000-4000-8000-000000000002');

-- Сборник Learning Curve включает № 8–13 серии 2000 года.
-- https://www.marvel.com/comics/collection/2979/ultimate_spider-man_vol_2_learning_curve_trade_paperback
INSERT INTO comics.edition_issue (edition_id, issue_id)
VALUES
    ('20000000-0000-4000-8000-000000000901', '10000000-0000-4000-8000-000000000401'),
    ('20000000-0000-4000-8000-000000000902', '10000000-0000-4000-8000-000000000208'),
    ('20000000-0000-4000-8000-000000000902', '10000000-0000-4000-8000-000000000209'),
    ('20000000-0000-4000-8000-000000000902', '10000000-0000-4000-8000-000000000210'),
    ('20000000-0000-4000-8000-000000000902', '10000000-0000-4000-8000-000000000211'),
    ('20000000-0000-4000-8000-000000000902', '10000000-0000-4000-8000-000000000212'),
    ('20000000-0000-4000-8000-000000000902', '10000000-0000-4000-8000-000000000213');

INSERT INTO comics.issue_tag (issue_id, tag_id)
SELECT i.issue_id, tag_ids.tag_id
FROM comics.issue AS i
CROSS JOIN LATERAL (
    VALUES
        ('04000000-0000-4000-8000-000000000001'::uuid),
        (CASE
            WHEN i.series_id = '05000000-0000-4000-8000-000000000003'
                THEN '04000000-0000-4000-8000-000000000003'::uuid
            ELSE '04000000-0000-4000-8000-000000000002'::uuid
        END)
) AS tag_ids(tag_id)
WHERE i.series_id IN (
    '05000000-0000-4000-8000-000000000001',
    '05000000-0000-4000-8000-000000000002',
    '05000000-0000-4000-8000-000000000003',
    '05000000-0000-4000-8000-000000000004'
);

WITH sample_copies (copy_no, edition_no, location_no, acquired_on, condition_grade) AS (
    VALUES
        ( 1, 101, 1, DATE '2025-01-15', 9.4),
        ( 2, 102, 1, DATE '2025-01-15', 9.4),
        ( 3, 201, 1, DATE '2025-01-15', 9.4),
        ( 4, 202, 1, DATE '2025-01-15', 9.4),
        ( 5, 301, 1, DATE '2025-01-15', 9.4),
        ( 6, 302, 1, DATE '2025-01-15', 9.4),
        ( 7, 401, 1, DATE '2025-01-15', 9.4),
        ( 8, 402, 1, DATE '2025-01-15', 9.4),
        ( 9, 101, 2, DATE '2025-01-16', 8.5),
        (10, 901, 2, DATE '2025-01-17', 9.8),
        (11, 902, NULL, DATE '2025-02-01', 9.0)
),
inserted_copies AS (
    INSERT INTO comics.copy (copy_id, inventory_number, edition_id, location_id, acquired_on, condition_grade)
    SELECT
        ('30000000-0000-4000-8000-' || lpad(copy_no::text, 12, '0'))::uuid,
        'SP' || lpad(copy_no::text, 4, '0'),
        ('20000000-0000-4000-8000-' || lpad(edition_no::text, 12, '0'))::uuid,
        ('03000000-0000-4000-8000-' || lpad(location_no::text, 12, '0'))::uuid,
        acquired_on,
        condition_grade
    FROM sample_copies
    RETURNING copy_id, acquired_on
)
INSERT INTO comics.copy_status_history (copy_id, effective_from, status)
SELECT copy_id, (acquired_on + time '12:00') AT TIME ZONE 'UTC', 'active'
FROM inserted_copies;

INSERT INTO comics.copy_status_history (copy_id, effective_from, status)
VALUES
    ('30000000-0000-4000-8000-000000000002', TIMESTAMPTZ '2025-01-25 12:00+00', 'sold'),
    ('30000000-0000-4000-8000-000000000004', TIMESTAMPTZ '2025-01-20 12:00+00', 'lost'),
    ('30000000-0000-4000-8000-000000000004', TIMESTAMPTZ '2025-01-23 12:00+00', 'active'),
    ('30000000-0000-4000-8000-000000000004', TIMESTAMPTZ '2025-02-04 12:00+00', 'sold'),
    ('30000000-0000-4000-8000-000000000004', TIMESTAMPTZ '2025-02-07 12:00+00', 'active'),
    ('30000000-0000-4000-8000-000000000006', TIMESTAMPTZ '2025-01-27 12:00+00', 'gifted'),
    ('30000000-0000-4000-8000-000000000008', TIMESTAMPTZ '2025-01-30 12:00+00', 'written_off');

COMMIT;
