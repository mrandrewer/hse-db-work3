# Коллекция комиксов. Проектирование базы данных

## Предметная область

База данных предназначена для автоматизации учёта личной коллекции печатных комиксов. Пользователем системы является коллекционер. Он ведёт каталог, регистрирует поступление и выбытие экземпляров, указывает их сохранность и место хранения.

В системе ведётся раздельный учёт логических выпусков, печатных изданий и физических экземпляров. Логическим выпуском считается единица содержания, определяемая принадлежностью к серии и обозначением номера. Каждый перезапуск регистрируется как отдельная серия, поскольку нумерация может использоваться повторно, а обозначения выпусков могут образовывать непоследовательный ряд. Один выпуск может публиковаться самостоятельно и включаться в сборники, альманахи или омнибусы. Для каждой физической копии издания создаётся отдельная запись с собственным инвентарным номером.

По сведениям о составе изданий определяется наличие выпусков в коллекции, выявляются пропуски и повторяющееся содержимое. Полнота коллекции оценивается относительно зарегистрированного в каталоге перечня выпусков выбранной серии или тематической группы. Тематические группы используются для отбора выпусков, например по сюжетной арке или вселенной.

Количество экземпляров, содержащих выпуск, рассчитывается по различным экземплярам со статусом `active` во всех изданиях, в которые входит данный выпуск. По результатам расчёта определяется наличие выпуска. Нулевое количество соответствует пропуску, один экземпляр означает наличие выпуска, два и более экземпляра указывают на повторяющееся содержимое. При проверке предполагаемой покупки каждый выпуск приобретаемого издания сопоставляется с этим перечнем. В результате определяется, какие выпуски пополнят коллекцию.

## Нормализация

Исходные отношения содержат суррогатные ключи типа UUID. При приведении схемы к нормальным формам учитываются также естественные ключи, определяемые требованиями предметной области.

### Первая нормальная форма (1НФ)

В каждой строке исходных отношений содержатся сведения об одном объекте, одном факте связи или одном событии. Включение выпуска в издание и принадлежность выпуска тематической группе регистрируются отдельными записями. В записи истории указываются код экземпляра, момент начала действия и значение статуса.

| Исходное отношение | Первичный ключ | Остальные атрибуты |
|---|---|---|
| Издание | `edition_id` | `edition_title, edition_version, volume_label, isbn, publication_year, publisher_id, publisher_name, edition_type_id, type_name` |
| Экземпляр | `copy_id` | `inventory_number, edition_id, acquired_on, condition_grade, copy_note, location_id, location_name, location_description` |
| История статусов экземпляра | `(copy_id, effective_from)` | `status` |
| Выпуск | `issue_id` | `series_id, issue_number, issue_title, issue_description, series_title, series_description, series_started_on` |
| Тематическая группа | `tag_id` | `tag_name, hierarchyid, tag_description` |
| Состав издания | `(edition_id, issue_id)` | — |
| Выпуск — тег | `(issue_id, tag_id)` | — |

Для выпуска устанавливается уникальность номера в пределах серии. При этом у серий Marvel Ultimate Spider-Man 2000 и 2024 годов есть выпуск № 1. Они относятся к разным сериям и имеют разные значения кода серии `series_id`. В таблице 2 UUID представлены сокращёнными обозначениями.

| Код выпуска | Код серии | Номер | Название выпуска | Название серии | Дата начала серии |
|---|---|---|---|---|---|
| I1 | S1 | 1 | Ultimate Spider-Man (2000) #1 | Ultimate Spider-Man | 2000-09-06 |
| I2 | S1 | 3 | Ultimate Spider-Man (2000) #3 | Ultimate Spider-Man | 2000-09-06 |
| I3 | S2 | 1 | Ultimate Spider-Man (2024) #1 | Ultimate Spider-Man | 2024-01-10 |

### Вторая нормальная форма (2НФ)

В отношении «Выпуск» запись однозначно определяется кодом `issue_id` или сочетанием кода серии и номера выпуска `(series_id, issue_number)`. При приведении отношения ко второй нормальной форме проверяются зависимости от всех потенциальных ключей. Название, описание и дата начала серии определяются кодом `series_id`, который составляет часть ключа `(series_id, issue_number)`. Следовательно, в исходном отношении имеется частичная функциональная зависимость.

Для устранения частичной зависимости выделяется отношение «Серия» с первичным ключом `series_id`. Оба выпуска Ultimate Spider-Man 2000 года из ссылаются на одну запись `S1`. Реквизиты серии для каждого выпуска определяются соединением отношений по коду серии.


| Отношение | Первичный ключ | Остальные атрибуты |
|---|---|---|
| Издание | `edition_id` | `edition_title, edition_version, volume_label, isbn, publication_year, publisher_id, publisher_name, edition_type_id, type_name` |
| Экземпляр | `copy_id` | `inventory_number, edition_id, acquired_on, condition_grade, copy_note, location_id, location_name, location_description` |
| История статусов экземпляра | `(copy_id, effective_from)` | `status` |
| Серия | `series_id` | `series_title, series_description, series_started_on` |
| Выпуск | `issue_id` | `series_id, issue_number, issue_title, issue_description` |
| Тематическая группа | `tag_id` | `tag_name, hierarchyid, tag_description` |
| Состав издания | `(edition_id, issue_id)` | — |
| Выпуск — тег | `(issue_id, tag_id)` | — |

### Третья нормальная форма (3НФ)

После приведения ко второй нормальной форме в отношении «Издание» сохраняются наименования издателей и типов изданий, а в отношении «Экземпляр» — наименования и описания мест хранения. Для указанных атрибутов установлены следующие транзитивные зависимости.

- `edition_id → publisher_id → publisher_name`.
- `edition_id → edition_type_id → type_name`.
- `copy_id → location_id → (location_name, location_description)` для экземпляров с указанным местом хранения.

Первые номера Ultimate Spider-Man 2000 и 2024 годов и сборник серии 2000 года иллюстрируют повторение реквизитов издателя и типа:

| Код издания | Название издания | Код издателя | Издатель | Код типа | Тип |
|---|---|---|---|---|---|
| E1 | Ultimate Spider-Man Vol. 2: Learning Curve | P1 | Marvel Comics | T1 | Сборник |
| E2 | Ultimate Spider-Man (2000) #1 | P1 | Marvel Comics | T2 | Отдельный выпуск |
| E3 | Ultimate Spider-Man (2024) #1 | P1 | Marvel Comics | T2 | Отдельный выпуск |

Для условных экземпляров `C1` издания `E2` и `C2` издания `E3` указано одно и то же место хранения. В обеих записях содержатся код места `L1`, наименование «Полка Spider-Man» и описание «Верхняя полка шкафа».

Для устранения транзитивных зависимостей выделяются отношения «Издатель», «Тип издания» и «Место хранения». В отношении «Издание» сохраняются ссылки на издателя и тип издания. В отношении «Экземпляр» сохраняется необязательная ссылка на место хранения.


| Отношение | Первичный ключ | Остальные атрибуты | Внешние ключи |
|---|---|---|---|
| Издатель | `publisher_id` | `publisher_name` | — |
| Тип издания | `edition_type_id` | `type_name` | — |
| Издание | `edition_id` | `edition_title, edition_version, volume_label, isbn, publication_year, publisher_id, edition_type_id` | `publisher_id` → Издатель, `edition_type_id` → Тип издания |
| Место хранения | `location_id` | `location_name, location_description` | — |
| Экземпляр | `copy_id` | `inventory_number, edition_id, location_id, acquired_on, condition_grade, copy_note` | `edition_id` → Издание, необязательный `location_id` → Место хранения |
| История статусов экземпляра | `(copy_id, effective_from)` | `status` | `copy_id` → Экземпляр |
| Серия | `series_id` | `series_title, series_description, series_started_on` | — |
| Выпуск | `issue_id` | `series_id, issue_number, issue_title, issue_description` | `series_id` → Серия |
| Тематическая группа | `tag_id` | `tag_name, hierarchyid, tag_description` | — |
| Состав издания | `(edition_id, issue_id)` | — | `edition_id` → Издание, `issue_id` → Выпуск |
| Выпуск — тег | `(issue_id, tag_id)` | — | `issue_id` → Выпуск, `tag_id` → Тематическая группа |

## ER-диаграмма

Схема базы данных включает 11 сущностей. Сведения о содержании хранятся в сущности «Выпуск», сведения о его публикации — в сущности «Издание», данные об отдельной физической копии — в сущности «Экземпляр». Состав издания может быть зарегистрирован до поступления экземпляра. Один выпуск может входить в несколько изданий, например в отдельный номер и в сборник.

```mermaid
erDiagram
    direction LR

    PUBLISHER["Издатель"] {
        uuid publisher_id PK "Код издателя"
        text publisher_name "Наименование"
    }
    EDITION_TYPE["Тип издания"] {
        uuid edition_type_id PK "Код типа"
        text type_name "Тип издания"
    }
    EDITION["Издание"] {
        uuid edition_id PK "Код издания"
        uuid publisher_id FK "Издатель"
        uuid edition_type_id FK "Тип издания"
        text edition_title "Название"
        text edition_version "Версия, необяз."
        text volume_label "Обозначение тома, необяз."
        text isbn "ISBN, необяз."
        integer publication_year "Год публикации, необяз."
    }
    STORAGE_LOCATION["Место хранения"] {
        uuid location_id PK "Код места"
        text location_name "Наименование"
        text location_description "Описание, необяз."
    }
    COPY["Экземпляр"] {
        uuid copy_id PK "Код экземпляра"
        text inventory_number "Инвентарный номер"
        uuid edition_id FK "Издание"
        uuid location_id FK "Место хранения, необяз."
        date acquired_on "Дата поступления, необяз."
        decimal condition_grade "Оценка сохранности, необяз."
        text copy_note "Примечание, необяз."
    }
    COPY_STATUS_HISTORY["История статусов экземпляра"] {
        uuid copy_id PK, FK "Экземпляр"
        datetime effective_from PK "Начало действия"
        text status "Статус"
    }
    SERIES["Серия"] {
        uuid series_id PK "Код серии"
        text series_title "Название"
        text series_description "Описание, необяз."
        date series_started_on "Дата начала, необяз."
    }
    ISSUE["Выпуск"] {
        uuid issue_id PK "Код выпуска"
        uuid series_id FK "Серия"
        text issue_number "Номер выпуска"
        text issue_title "Наименование"
        text issue_description "Описание, необяз."
    }
    TAG["Тематическая группа"] {
        uuid tag_id PK "Код группы"
        text tag_name "Наименование"
        text tag_description "Описание, необяз."
        ltree hierarchyid "Путь в иерархии"
    }
    EDITION_ISSUE["Состав издания"] {
        uuid edition_id PK, FK "Издание"
        uuid issue_id PK, FK "Выпуск"
    }
    ISSUE_TAG["Выпуск — тег"] {
        uuid issue_id PK, FK "Выпуск"
        uuid tag_id PK, FK "Тематическая группа"
    }

    PUBLISHER ||..o{ EDITION : "публикует"
    EDITION_TYPE ||..o{ EDITION : "классифицирует"
    EDITION ||..o{ COPY : "представлено экземплярами"
    STORAGE_LOCATION |o..o{ COPY : "вмещает"
    COPY ||--o{ COPY_STATUS_HISTORY : "имеет записи статуса"
    SERIES ||..o{ ISSUE : "объединяет"
    EDITION ||--o{ EDITION_ISSUE : "имеет состав"
    ISSUE ||--o{ EDITION_ISSUE : "входит в издания"
    ISSUE ||--o{ ISSUE_TAG : "получает теги"
    TAG ||--o{ ISSUE_TAG : "помечает выпуски"
```