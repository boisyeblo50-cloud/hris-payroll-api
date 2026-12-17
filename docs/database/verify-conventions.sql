 @'
-- verify-conventions.sql
-- Checks the HRIS schema against docs/database/conventions.md.
-- Run as user HRIS. Only USER_* views are used, so no extra privileges are needed.
-- Result: one FAIL row per violation, one PASS row per check without violations.
-- DBeaver: press Ctrl+A, then Ctrl+Enter, so the whole text runs as ONE statement.
-- Keep this file free of blank lines: DBeaver and SQL*Plus split statements on blank lines.
-- flyway_schema_history is excluded: Flyway creates it with a quoted lower case name.
-- Append-only tables (no updated_* columns) are listed in the append_only CTE. Edit it when you add one.
WITH checks AS (
  SELECT 'C01' AS id, 'Table has a primary key' AS name FROM dual
  UNION ALL SELECT 'C02', 'Primary key is named pk_<table>' FROM dual
  UNION ALL SELECT 'C03', 'Primary key is column ID, NUMBER(19), identity ALWAYS' FROM dual
  UNION ALL SELECT 'C04', 'Every foreign key has a supporting index' FROM dual
  UNION ALL SELECT 'C05', 'No ON DELETE action on foreign keys' FROM dual
  UNION ALL SELECT 'C06', 'Constraint and index names use the agreed prefixes' FROM dual
  UNION ALL SELECT 'C07', 'All constraints are enabled and validated' FROM dual
  UNION ALL SELECT 'C08', 'Audit columns exist' FROM dual
  UNION ALL SELECT 'C09', 'Audit columns have the agreed types and are NOT NULL' FROM dual
  UNION ALL SELECT 'C10', 'Text columns use CHAR length semantics' FROM dual
  UNION ALL SELECT 'C11', 'Columns ending in _amount are NUMBER(19,2)' FROM dual
  UNION ALL SELECT 'C12', 'No FLOAT and no NUMBER without precision' FROM dual
  UNION ALL SELECT 'C13', 'Table and column names are unquoted (upper case)' FROM dual
  UNION ALL SELECT 'C14', 'All schema objects are valid' FROM dual
),
app_tables AS (
  SELECT table_name FROM user_tables
  WHERE dropped = 'NO' AND LOWER(table_name) <> 'flyway_schema_history'
),
append_only AS (
  SELECT 'AUDIT_LOGS' AS table_name FROM dual
  UNION ALL SELECT 'LOGIN_HISTORIES' FROM dual
  UNION ALL SELECT 'APPROVAL_ACTIONS' FROM dual
  UNION ALL SELECT 'LEAVE_BALANCE_ADJUSTMENTS' FROM dual
  UNION ALL SELECT 'PAYROLL_ENTRY_DETAILS' FROM dual
),
audit_cols AS (
  SELECT 'CREATED_AT' AS column_name FROM dual
  UNION ALL SELECT 'CREATED_BY' FROM dual
  UNION ALL SELECT 'UPDATED_AT' FROM dual
  UNION ALL SELECT 'UPDATED_BY' FROM dual
),
fk AS (
  SELECT c.table_name, c.constraint_name, COUNT(*) AS col_count,
         LISTAGG(cc.column_name, ',') WITHIN GROUP (ORDER BY cc.position) AS cols
  FROM user_constraints c
  JOIN user_cons_columns cc ON cc.owner = c.owner AND cc.constraint_name = c.constraint_name
  WHERE c.constraint_type = 'R'
  GROUP BY c.table_name, c.constraint_name
),
ix_prefix AS (
  SELECT a.table_name, a.index_name, a.column_position AS n,
         (SELECT LISTAGG(b.column_name, ',') WITHIN GROUP (ORDER BY b.column_position)
            FROM user_ind_columns b
           WHERE b.index_name = a.index_name AND b.column_position <= a.column_position) AS cols
  FROM user_ind_columns a
),
violations AS (
  SELECT 'C01' AS id, t.table_name AS object_name, 'no primary key' AS detail
  FROM app_tables t
  WHERE NOT EXISTS (SELECT 1 FROM user_constraints c WHERE c.table_name = t.table_name AND c.constraint_type = 'P')
  UNION ALL
  SELECT 'C02', c.table_name, 'primary key is named ' || c.constraint_name
  FROM user_constraints c JOIN app_tables t ON t.table_name = c.table_name
  WHERE c.constraint_type = 'P' AND c.constraint_name <> 'PK_' || c.table_name
  UNION ALL
  SELECT 'C03', t.table_name, 'no identity column'
  FROM app_tables t
  WHERE NOT EXISTS (SELECT 1 FROM user_tab_identity_cols i WHERE i.table_name = t.table_name)
  UNION ALL
  SELECT 'C03', i.table_name, 'identity is ' || i.generation_type || ' on column ' || i.column_name
  FROM user_tab_identity_cols i JOIN app_tables t ON t.table_name = i.table_name
  WHERE i.generation_type <> 'ALWAYS' OR i.column_name <> 'ID'
  UNION ALL
  SELECT 'C03', c.table_name, 'ID column is ' || c.data_type || '(' || c.data_precision || ',' || c.data_scale || '), expected NUMBER(19,0)'
  FROM user_tab_columns c JOIN app_tables t ON t.table_name = c.table_name
  WHERE c.column_name = 'ID' AND (c.data_type <> 'NUMBER' OR NVL(c.data_precision, 0) <> 19 OR NVL(c.data_scale, 0) <> 0)
  UNION ALL
  SELECT 'C04', f.table_name, 'foreign key ' || f.constraint_name || ' (' || f.cols || ') has no index'
  FROM fk f
  WHERE NOT EXISTS (SELECT 1 FROM ix_prefix p WHERE p.table_name = f.table_name AND p.n = f.col_count AND p.cols = f.cols)
  UNION ALL
  SELECT 'C05', c.table_name, 'foreign key ' || c.constraint_name || ' has ON DELETE ' || c.delete_rule
  FROM user_constraints c
  WHERE c.constraint_type = 'R' AND c.delete_rule <> 'NO ACTION'
  UNION ALL
  SELECT 'C06', c.table_name, c.constraint_name || ' should start with ' || DECODE(c.constraint_type, 'R', 'FK_', 'U', 'UK_', 'CK_')
  FROM user_constraints c JOIN app_tables t ON t.table_name = c.table_name
  WHERE (c.constraint_type = 'R' AND c.constraint_name NOT LIKE 'FK\_%' ESCAPE '\')
     OR (c.constraint_type = 'U' AND c.constraint_name NOT LIKE 'UK\_%' ESCAPE '\')
     OR (c.constraint_type = 'C' AND NVL(c.search_condition_vc, 'x') NOT LIKE '%IS NOT NULL' AND c.constraint_name NOT LIKE 'CK\_%' ESCAPE '\')
  UNION ALL
  SELECT 'C06', i.table_name, 'index ' || i.index_name || ' should start with IX_'
  FROM user_indexes i JOIN app_tables t ON t.table_name = i.table_name
  WHERE i.index_type <> 'LOB' AND i.index_name NOT LIKE 'IX\_%' ESCAPE '\'
    AND NOT EXISTS (SELECT 1 FROM user_constraints c WHERE c.index_name = i.index_name AND c.table_name = i.table_name)
  UNION ALL
  SELECT 'C07', c.table_name, c.constraint_name || ' is ' || c.status || ' / ' || c.validated
  FROM user_constraints c JOIN app_tables t ON t.table_name = c.table_name
  WHERE c.status <> 'ENABLED' OR c.validated <> 'VALIDATED'
  UNION ALL
  SELECT 'C08', t.table_name, 'missing column ' || r.column_name
  FROM app_tables t CROSS JOIN audit_cols r
  WHERE NOT EXISTS (SELECT 1 FROM user_tab_columns c WHERE c.table_name = t.table_name AND c.column_name = r.column_name)
    AND NOT (r.column_name IN ('UPDATED_AT', 'UPDATED_BY') AND t.table_name IN (SELECT table_name FROM append_only))
  UNION ALL
  SELECT 'C09', c.table_name, c.column_name || ' is ' || c.data_type || ', expected TIMESTAMP(6) WITH TIME ZONE'
  FROM user_tab_columns c JOIN app_tables t ON t.table_name = c.table_name
  WHERE c.column_name IN ('CREATED_AT', 'UPDATED_AT') AND c.data_type <> 'TIMESTAMP(6) WITH TIME ZONE'
  UNION ALL
  SELECT 'C09', c.table_name, c.column_name || ' is ' || c.data_type || '(' || c.char_length || CASE c.char_used WHEN 'C' THEN ' CHAR' ELSE ' BYTE' END || '), expected VARCHAR2(100 CHAR)'
  FROM user_tab_columns c JOIN app_tables t ON t.table_name = c.table_name
  WHERE c.column_name IN ('CREATED_BY', 'UPDATED_BY') AND (c.data_type <> 'VARCHAR2' OR c.char_used <> 'C' OR c.char_length <> 100)
  UNION ALL
  SELECT 'C09', c.table_name, c.column_name || ' must be NOT NULL'
  FROM user_tab_columns c JOIN app_tables t ON t.table_name = c.table_name
  WHERE c.column_name IN (SELECT column_name FROM audit_cols) AND c.nullable = 'Y'
  UNION ALL
  SELECT 'C10', c.table_name, c.column_name || ' is ' || c.data_type || '(' || c.char_length || ' BYTE), use CHAR'
  FROM user_tab_columns c JOIN app_tables t ON t.table_name = c.table_name
  WHERE c.data_type IN ('VARCHAR2', 'CHAR') AND c.char_used = 'B'
  UNION ALL
  SELECT 'C11', c.table_name, c.column_name || ' is ' || c.data_type || '(' || c.data_precision || ',' || c.data_scale || '), expected NUMBER(19,2)'
  FROM user_tab_columns c JOIN app_tables t ON t.table_name = c.table_name
  WHERE c.column_name LIKE '%\_AMOUNT' ESCAPE '\'
    AND (c.data_type <> 'NUMBER' OR NVL(c.data_precision, 0) <> 19 OR NVL(c.data_scale, -1) <> 2)
  UNION ALL
  SELECT 'C12', c.table_name, c.column_name || ' is ' || c.data_type
  FROM user_tab_columns c JOIN app_tables t ON t.table_name = c.table_name
  WHERE c.data_type IN ('FLOAT', 'BINARY_FLOAT', 'BINARY_DOUBLE')
  UNION ALL
  SELECT 'C12', c.table_name, c.column_name || ' is NUMBER without precision'
  FROM user_tab_columns c JOIN app_tables t ON t.table_name = c.table_name
  WHERE c.data_type = 'NUMBER' AND c.data_precision IS NULL
  UNION ALL
  SELECT 'C13', t.table_name, 'table name has lower case letters'
  FROM app_tables t
  WHERE t.table_name <> UPPER(t.table_name)
  UNION ALL
  SELECT 'C13', c.table_name, 'column ' || c.column_name || ' has lower case letters'
  FROM user_tab_columns c JOIN app_tables t ON t.table_name = c.table_name
  WHERE c.column_name <> UPPER(c.column_name)
  UNION ALL
  SELECT 'C14', o.object_name, o.object_type || ' is ' || o.status
  FROM user_objects o
  WHERE o.status <> 'VALID'
)
SELECT c.id AS check_id, c.name AS check_name, v.object_name, v.detail, 'FAIL' AS result
FROM checks c JOIN violations v ON v.id = c.id
UNION ALL
SELECT c.id, c.name, NULL, 'no violations', 'PASS'
FROM checks c
WHERE NOT EXISTS (SELECT 1 FROM violations v WHERE v.id = c.id)
ORDER BY 1, 3;
