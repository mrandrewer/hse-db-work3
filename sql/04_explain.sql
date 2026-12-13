-- Обновляю статистику после загрузки данных и проверяю объём выборки.
ANALYZE comics.series;
ANALYZE comics.issue;
ANALYZE comics.edition_issue;
ANALYZE comics.copy;
ANALYZE comics.copy_status_history;

-- A. Исходный запрос по одной серии.
-- Для сверки выдачи выполняю запрос со строки WITH.
EXPLAIN (ANALYZE, BUFFERS)
WITH current_copy_status AS (
    SELECT DISTINCT ON (copy_id)
        copy_id,
        status
    FROM comics.copy_status_history
    WHERE effective_from <= CURRENT_TIMESTAMP
    ORDER BY copy_id, effective_from DESC
),
active_copies_by_issue AS (
    SELECT
        ei.issue_id,
        COUNT(DISTINCT c.copy_id) AS active_copy_count
    FROM comics.edition_issue AS ei
    INNER JOIN comics.copy AS c ON c.edition_id = ei.edition_id
    INNER JOIN current_copy_status AS cs ON cs.copy_id = c.copy_id
    WHERE cs.status = 'active'
    GROUP BY ei.issue_id
)
SELECT
    s.series_id,
    s.series_title,
    s.series_started_on,
    COUNT(i.issue_id) AS catalogued_issues,
    COUNT(ac.issue_id) AS available_issues,
    COUNT(i.issue_id) - COUNT(ac.issue_id) AS missing_issues,
    COUNT(*) FILTER (WHERE ac.active_copy_count > 1) AS issues_with_duplicates,
    ROUND(100.0 * COUNT(ac.issue_id) / NULLIF(COUNT(i.issue_id), 0), 2) AS completeness_pct
FROM comics.series AS s
LEFT JOIN comics.issue AS i ON i.series_id = s.series_id
LEFT JOIN active_copies_by_issue AS ac ON ac.issue_id = i.issue_id
WHERE s.series_id = md5('work3-bench-series-1')::uuid
GROUP BY s.series_id, s.series_title, s.series_started_on
ORDER BY s.series_title, s.series_started_on, s.series_id;

-- B. Отбираю экземпляры серии до обращения к истории статусов.
EXPLAIN (ANALYZE, BUFFERS)
WITH selected_issues AS (
    SELECT series_id, issue_id
    FROM comics.issue
    WHERE series_id = md5('work3-bench-series-1')::uuid
),
copies_by_issue AS (
    SELECT i.issue_id, c.copy_id
    FROM selected_issues AS i
    INNER JOIN comics.edition_issue AS ei ON ei.issue_id = i.issue_id
    INNER JOIN comics.copy AS c ON c.edition_id = ei.edition_id
),
current_copy_status AS (
    SELECT scope.copy_id, latest.status
    FROM (SELECT DISTINCT copy_id FROM copies_by_issue) AS scope
    CROSS JOIN LATERAL (
        SELECT h.status
        FROM comics.copy_status_history AS h
        WHERE h.copy_id = scope.copy_id
          AND h.effective_from <= CURRENT_TIMESTAMP
        ORDER BY h.effective_from DESC
        LIMIT 1
    ) AS latest
),
active_counts_by_issue AS (
    SELECT ci.issue_id, COUNT(DISTINCT ci.copy_id) AS active_copy_count
    FROM copies_by_issue AS ci
    INNER JOIN current_copy_status AS cs ON cs.copy_id = ci.copy_id
    WHERE cs.status = 'active'
    GROUP BY ci.issue_id
)
SELECT
    s.series_id,
    s.series_title,
    s.series_started_on,
    COUNT(i.issue_id) AS catalogued_issues,
    COUNT(ac.issue_id) AS available_issues,
    COUNT(i.issue_id) - COUNT(ac.issue_id) AS missing_issues,
    COUNT(*) FILTER (WHERE ac.active_copy_count > 1) AS issues_with_duplicates,
    ROUND(100.0 * COUNT(ac.issue_id) / NULLIF(COUNT(i.issue_id), 0), 2) AS completeness_pct
FROM comics.series AS s
LEFT JOIN selected_issues AS i ON i.series_id = s.series_id
LEFT JOIN active_counts_by_issue AS ac ON ac.issue_id = i.issue_id
WHERE s.series_id = md5('work3-bench-series-1')::uuid
GROUP BY s.series_id, s.series_title, s.series_started_on
ORDER BY s.series_title, s.series_started_on, s.series_id;

-- C. Добавляю индекс
CREATE INDEX copy_benchmark_edition_id_idx ON comics.copy (edition_id);
ANALYZE comics.copy;

-- Повторяю запрос B с новым индексом.
EXPLAIN (ANALYZE, BUFFERS)
WITH selected_issues AS (
    SELECT series_id, issue_id
    FROM comics.issue
    WHERE series_id = md5('work3-bench-series-1')::uuid
),
copies_by_issue AS (
    SELECT i.issue_id, c.copy_id
    FROM selected_issues AS i
    INNER JOIN comics.edition_issue AS ei ON ei.issue_id = i.issue_id
    INNER JOIN comics.copy AS c ON c.edition_id = ei.edition_id
),
current_copy_status AS (
    SELECT scope.copy_id, latest.status
    FROM (SELECT DISTINCT copy_id FROM copies_by_issue) AS scope
    CROSS JOIN LATERAL (
        SELECT h.status
        FROM comics.copy_status_history AS h
        WHERE h.copy_id = scope.copy_id
          AND h.effective_from <= CURRENT_TIMESTAMP
        ORDER BY h.effective_from DESC
        LIMIT 1
    ) AS latest
),
active_counts_by_issue AS (
    SELECT ci.issue_id, COUNT(DISTINCT ci.copy_id) AS active_copy_count
    FROM copies_by_issue AS ci
    INNER JOIN current_copy_status AS cs ON cs.copy_id = ci.copy_id
    WHERE cs.status = 'active'
    GROUP BY ci.issue_id
)
SELECT
    s.series_id,
    s.series_title,
    s.series_started_on,
    COUNT(i.issue_id) AS catalogued_issues,
    COUNT(ac.issue_id) AS available_issues,
    COUNT(i.issue_id) - COUNT(ac.issue_id) AS missing_issues,
    COUNT(*) FILTER (WHERE ac.active_copy_count > 1) AS issues_with_duplicates,
    ROUND(100.0 * COUNT(ac.issue_id) / NULLIF(COUNT(i.issue_id), 0), 2) AS completeness_pct
FROM comics.series AS s
LEFT JOIN selected_issues AS i ON i.series_id = s.series_id
LEFT JOIN active_counts_by_issue AS ac ON ac.issue_id = i.issue_id
WHERE s.series_id = md5('work3-bench-series-1')::uuid
GROUP BY s.series_id, s.series_title, s.series_started_on
ORDER BY s.series_title, s.series_started_on, s.series_id;
