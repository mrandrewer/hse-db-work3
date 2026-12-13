-- 1. Полнота коллекции по сериям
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
GROUP BY s.series_id, s.series_title, s.series_started_on
ORDER BY s.series_title, s.series_started_on, s.series_id;

-- 2. Места хранения экземпляров выбранного выпуска
-- В WHERE указываются код серии и номер выпуска.
SELECT
    s.series_title,
    s.series_started_on,
    i.issue_number,
    i.issue_title,
    e.edition_title,
    e.edition_version,
    c.inventory_number,
    sl.location_name
FROM comics.series AS s
INNER JOIN comics.issue AS i ON i.series_id = s.series_id
INNER JOIN comics.edition_issue AS ei ON ei.issue_id = i.issue_id
INNER JOIN comics.edition AS e ON e.edition_id = ei.edition_id
INNER JOIN comics.copy AS c ON c.edition_id = e.edition_id
LEFT JOIN comics.storage_location AS sl ON sl.location_id = c.location_id
WHERE s.series_id = '05000000-0000-4000-8000-000000000002'::uuid
  AND i.issue_number = '8'
ORDER BY e.edition_title, e.edition_version, c.inventory_number;

-- 3. Хронология статусов экземпляров
SELECT
    c.inventory_number,
    ROW_NUMBER() OVER status_timeline AS event_number,
    LAG(h.status) OVER status_timeline AS previous_status,
    h.status,
    h.effective_from,
    LEAD(h.effective_from) OVER status_timeline AS effective_until
FROM comics.copy_status_history AS h
INNER JOIN comics.copy AS c ON c.copy_id = h.copy_id
WINDOW status_timeline AS (
    PARTITION BY h.copy_id
    ORDER BY h.effective_from
)
ORDER BY c.inventory_number, h.effective_from;
