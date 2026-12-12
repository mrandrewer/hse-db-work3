BEGIN;

CREATE EXTENSION IF NOT EXISTS ltree WITH SCHEMA public;

CREATE SCHEMA comics;

SET LOCAL search_path = comics, public;

CREATE FUNCTION comics.is_valid_isbn13(p_isbn text)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
STRICT
SET search_path = pg_catalog
AS $$
    WITH normalized AS (
        SELECT translate(p_isbn, ' -', '') AS digits
    )
    SELECT CASE
        WHEN digits ~ '^[0-9]{13}$' THEN (
            SELECT sum(substring(digits, i, 1)::integer * (1 + 2 * ((i - 1) % 2))) % 10 = 0
            FROM generate_series(1, 13) AS positions(i)
        )
        ELSE false
    END
    FROM normalized;
$$;

CREATE TABLE comics.publisher (
    publisher_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    publisher_name text NOT NULL CHECK (publisher_name ~ '[^[:space:]]')
);

CREATE TABLE comics.edition_type (
    edition_type_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    type_name varchar(50) NOT NULL CHECK (type_name ~ '[^[:space:]]')
);

CREATE UNIQUE INDEX edition_type_name_ci_uq ON comics.edition_type (lower(type_name));

CREATE TABLE comics.edition (
    edition_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    edition_title text NOT NULL CHECK (edition_title ~ '[^[:space:]]'),
    edition_version varchar(50) CHECK (edition_version ~ '[^[:space:]]'),
    volume_label varchar(50) CHECK (volume_label ~ '[^[:space:]]'),
    isbn varchar(17) CONSTRAINT edition_isbn_chk CHECK (comics.is_valid_isbn13(isbn)),
    publication_year integer CHECK (publication_year BETWEEN 1900 AND 9999),
    publisher_id uuid NOT NULL REFERENCES comics.publisher (publisher_id),
    edition_type_id uuid NOT NULL REFERENCES comics.edition_type (edition_type_id)
);

CREATE TABLE comics.storage_location (
    location_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    location_name text NOT NULL CHECK (location_name ~ '[^[:space:]]'),
    location_description text CHECK (location_description ~ '[^[:space:]]')
);

CREATE TABLE comics.copy (
    copy_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    inventory_number varchar(50) NOT NULL UNIQUE,
    edition_id uuid NOT NULL REFERENCES comics.edition (edition_id),
    location_id uuid REFERENCES comics.storage_location (location_id),
    acquired_on date CONSTRAINT copy_acquired_on_chk CHECK (acquired_on <= CURRENT_DATE),
    condition_grade numeric CONSTRAINT copy_condition_grade_chk CHECK (condition_grade IN (
        0.5, 1.0, 1.5, 1.8, 2.0, 2.5, 3.0, 3.5, 4.0, 4.5, 5.0, 5.5,
        6.0, 6.5, 7.0, 7.5, 8.0, 8.5, 9.0, 9.2, 9.4, 9.6, 9.8, 9.9, 10.0
    )),
    copy_note text CHECK (copy_note ~ '[^[:space:]]'),
    CONSTRAINT copy_inventory_number_chk CHECK (
        inventory_number ~ '^[ABCDEFGHIJKLMNOPQRSTUVWXYZАБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ0123456789_]+$'
    )
);

CREATE TABLE comics.copy_status_history (
    copy_id uuid REFERENCES comics.copy (copy_id),
    -- Моменты времени сравниваются с учётом часового пояса.
    effective_from timestamptz,
    status varchar(11) NOT NULL CONSTRAINT copy_status_chk CHECK (
        status IN ('active', 'sold', 'gifted', 'lost', 'written_off')
    ),
    PRIMARY KEY (copy_id, effective_from)
);

CREATE TABLE comics.series (
    series_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    series_title text NOT NULL CHECK (series_title ~ '[^[:space:]]'),
    series_description text CHECK (series_description ~ '[^[:space:]]'),
    series_started_on date
);

CREATE TABLE comics.issue (
    issue_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    series_id uuid NOT NULL REFERENCES comics.series (series_id),
    issue_number varchar(10) NOT NULL CHECK (issue_number ~ '[^[:space:]]'),
    issue_title text NOT NULL CHECK (issue_title ~ '[^[:space:]]'),
    issue_description text CHECK (issue_description ~ '[^[:space:]]'),
    UNIQUE (series_id, issue_number)
);

CREATE TABLE comics.tag (
    tag_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tag_name text NOT NULL CHECK (tag_name ~ '[^[:space:]]'),
    tag_description text CHECK (tag_description ~ '[^[:space:]]'),
    hierarchyid ltree NOT NULL UNIQUE,
    CONSTRAINT tag_path_nonempty_chk CHECK (nlevel(hierarchyid) > 0)
);

CREATE UNIQUE INDEX tag_name_ci_uq ON comics.tag (lower(tag_name));

CREATE TABLE comics.edition_issue (
    edition_id uuid REFERENCES comics.edition (edition_id),
    issue_id uuid REFERENCES comics.issue (issue_id),
    PRIMARY KEY (edition_id, issue_id)
);

CREATE TABLE comics.issue_tag (
    issue_id uuid REFERENCES comics.issue (issue_id),
    tag_id uuid REFERENCES comics.tag (tag_id),
    PRIMARY KEY (issue_id, tag_id)
);

-- Проверка при сохранении и изменении позволяет перенести ветвь тэгов
CREATE FUNCTION comics.check_tag_paths()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = comics, public
AS $$
DECLARE
    parent_path ltree;
BEGIN
    IF TG_OP <> 'DELETE' THEN
        IF nlevel(NEW.hierarchyid) > 1 AND EXISTS (
            SELECT 1 FROM comics.tag WHERE hierarchyid = NEW.hierarchyid
        ) THEN
            parent_path := subpath(NEW.hierarchyid, 0, -1);

            -- Запись версии строки родителя согласует параллельное добавление
            -- дочернего пути с удалением или перемещением родителя.
            UPDATE comics.tag SET tag_id = tag_id WHERE hierarchyid = parent_path;
            IF NOT FOUND THEN
                RAISE EXCEPTION 'Для пути % отсутствует родитель %', NEW.hierarchyid, parent_path
                    USING ERRCODE = '23503';
            END IF;
        END IF;
    END IF;

    IF TG_OP <> 'INSERT' THEN
        IF NOT EXISTS (
            SELECT 1 FROM comics.tag WHERE hierarchyid = OLD.hierarchyid
        ) AND EXISTS (
            SELECT 1 FROM comics.tag WHERE hierarchyid <@ OLD.hierarchyid
        ) THEN
            RAISE EXCEPTION 'У пути % остались дочерние группы', OLD.hierarchyid
                USING ERRCODE = '23503';
        END IF;
    END IF;

    RETURN NULL;
END;
$$;

CREATE CONSTRAINT TRIGGER tag_paths_guard
AFTER INSERT OR UPDATE OF hierarchyid OR DELETE ON comics.tag
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION comics.check_tag_paths();

-- Регистрация нового экземпляра и его первого статуса в одной операции.
CREATE FUNCTION comics.register_copy(
    p_edition_id uuid,
    p_inventory_number text,
    p_location_id uuid DEFAULT NULL,
    p_acquired_on date DEFAULT NULL,
    p_condition_grade numeric DEFAULT NULL,
    p_copy_note text DEFAULT NULL,
    p_effective_from timestamptz DEFAULT transaction_timestamp()
)
RETURNS uuid
LANGUAGE plpgsql
AS $$
DECLARE
    new_copy_id uuid;
BEGIN
    INSERT INTO comics.copy (edition_id, inventory_number, location_id, acquired_on, condition_grade, copy_note)
    VALUES (p_edition_id, p_inventory_number, p_location_id, p_acquired_on, p_condition_grade, p_copy_note)
    RETURNING copy_id INTO new_copy_id;

    INSERT INTO comics.copy_status_history (copy_id, effective_from, status)
    VALUES (new_copy_id, p_effective_from, 'active');

    RETURN new_copy_id;
END;
$$;

COMMIT;
