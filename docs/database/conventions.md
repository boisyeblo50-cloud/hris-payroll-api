# Database Conventions

Applies to the `HRIS` schema on Oracle AI Database 26ai Free (23ai feature set).
All schema changes go through Flyway migrations. Hibernate runs with `ddl-auto: validate`.

Status legend:

- **Decided**: final rule.
- **Provisional**: chosen, but must be proven by Hibernate schema validation with the first real entity (Phase 4). If validation fails, the fallback is documented next to the rule.

## 1. Ground rules

1. Flyway is the only tool that changes the schema. Never use Hibernate `create`/`update`, and never alter tables by hand in DBeaver.
2. One migration has one purpose. Never edit a migration that has been applied. Write a new one (fix-forward).
3. Write identifiers unquoted, in lower snake_case. Oracle stores them in upper case. Hibernate with the Spring naming strategy generates unquoted snake_case names, so both sides match.
4. Never use an Oracle reserved word as a table or column name (see section 3).
5. Oracle treats an empty string as NULL. A `NOT NULL` column can never hold `''`.

## 2. Naming

| Object | Rule | Example |
| --- | --- | --- |
| Table | plural noun, snake_case | `employees`, `leave_requests` |
| Join table | both names, second one plural | `user_roles`, `role_permissions` |
| Column | singular, snake_case | `first_name` |
| Foreign key column | `<referenced_table_singular>_id` | `department_id` |
| Boolean column | `is_` prefix | `is_active` |
| Business date | `_date` suffix | `hire_date` |
| System timestamp | `_at` suffix | `created_at` |
| Money | `_amount` suffix | `basic_salary_amount` |
| Primary key | `pk_<table>` | `pk_employees` |
| Foreign key | `fk_<table>_<referenced_table>` | `fk_employees_departments` |
| Unique | `uk_<table>_<columns>` | `uk_employees_employee_number` |
| Check | `ck_<table>_<rule>` | `ck_employees_status` |
| Index | `ix_<table>_<columns>` | `ix_employees_department_id` |

- Keep names under 40 characters. Oracle 23ai allows 128, but short names stay readable in logs and error messages.
- Two foreign keys to the same table, or a self reference, end with the column role: `fk_departments_parent`.

## 3. Reserved words

These cannot be used as identifiers. Use the replacement.

| Avoid | Use instead |
| --- | --- |
| `user` (table) | `users` |
| `level` | `job_level`, `grade_level` |
| `comment` | `remarks` |
| `date` | `attendance_date`, `request_date` |
| `number` | `employee_number` |
| `group` | `group_name` |
| `order` | `sort_order` |
| `start`, `end` | `start_date`, `end_date` |
| `size`, `mode`, `file`, `access` | `file_size`, `work_mode`, `file_name`, `access_scope` |

Oracle's official list is in the SQL Language Reference ("Oracle SQL Reserved Words and Keywords"). The view `V$RESERVED_WORDS` is incomplete and must not be used as the source of truth. In a live test on Oracle 23.26.4, `ACCESS`, `SESSION`, `UID`, `VALIDATE` and `ROW` are not flagged there, yet `CREATE TABLE` rejects them with `ORA-03050: invalid identifier ... is a reserved word`.

The only reliable check is to try the name. Test one word (replace `LEVEL` and the password):

```powershell
$w = 'LEVEL'; "BEGIN EXECUTE IMMEDIATE 'CREATE TABLE zz_t ($w NUMBER)'; EXECUTE IMMEDIATE 'DROP TABLE zz_t PURGE'; END;`n/`nEXIT;" | docker exec -i oracle-free sqlplus -s hris/<hris-password>@localhost:1521/FREEPDB1
```

`PL/SQL procedure successfully completed.` means the word is allowed. `ORA-03050` means it is reserved.

Live test result (Oracle 23.26.4, 2026-12-15):

| Result | Words |
| --- | --- |
| Rejected (`ORA-03050`) | `ACCESS`, `SESSION`, `UID`, `VALIDATE`, `ROW` |
| Allowed | `TYPE`, `STATUS`, `NAME`, `POSITION`, `CODE`, `REMARKS` |

## 4. Primary keys (Decided)

- Every table has `id NUMBER(19) GENERATED ALWAYS AS IDENTITY`, constraint named `pk_<table>`.
- Java mapping: `Long` with `@GeneratedValue(strategy = GenerationType.IDENTITY)`.
- One approach everywhere. No UUID and no per-table sequence.
- Business identifiers (for example employee number `EMP-0001`) are separate columns with a unique constraint. They are never the primary key.
- Seed and reference rows are found by a unique `code`, never by a hard-coded id.
- Ids are guessable numbers, so every endpoint must check authorization per record. Hiding ids is not a security measure.
- Trade-off: identity disables Hibernate JDBC batch inserts. Bulk writes (payroll details) will use JDBC batch. If measurements show a problem, record the change in an ADR.

## 5. Foreign keys (Decided)

- Every relationship is a real foreign key constraint. No "soft" references by convention only.
- No `ON DELETE CASCADE` on business tables. Payroll, attendance, salary, approval and audit history are never deleted.
- Every foreign key column gets an index. Oracle does not create it automatically. An unindexed foreign key slows joins and can cause heavy locking on the child table when a parent row is deleted or its key is updated.
- A foreign key column is `NOT NULL` unless the relationship is genuinely optional.
- Every relationship has a written business reason in `erd-overview.md`.

## 6. Indexes (Decided)

- Primary key and unique constraints create their own index. Do not add a second one.
- Index every foreign key column: `ix_<table>_<fk_column>`.
- Add other indexes only for a known query: search and filter columns, report date ranges, status plus date.
- Composite index: equality columns first, range column last.
- Do not index a column with very few distinct values alone (for example `is_active`).
- Check the execution plan in DBeaver (Ctrl+Shift+E) before and after adding an index.
- A unique rule that must ignore soft-deleted rows uses a function-based unique index.

## 7. Data types

| Purpose | Oracle type | Java type | Status |
| --- | --- | --- | --- |
| Id, foreign key | `NUMBER(19)` | `Long` | Decided |
| Short text | `VARCHAR2(n CHAR)` | `String` | Decided |
| Long text | `CLOB` | `String` | Decided |
| Money | `NUMBER(19,2)` | `BigDecimal` | Decided |
| Rate, percentage | `NUMBER(9,6)` | `BigDecimal` | Decided |
| Hours, quantity | `NUMBER(9,2)` | `BigDecimal` | Decided |
| Counter, version | `NUMBER(10)` | `Integer` | Decided |
| Business date | `DATE` | `LocalDate` | Decided |
| Status, type | `VARCHAR2(30 CHAR)` + `CHECK` | enum with `@Enumerated(EnumType.STRING)` | Decided |
| System timestamp (UTC) | `TIMESTAMP(6) WITH TIME ZONE` | `Instant` | Provisional |
| Boolean | `BOOLEAN` (native in 23ai) | `boolean` | Provisional |

Notes:

- Always write `VARCHAR2(100 CHAR)`, never `VARCHAR2(100)`. The default counts bytes, so accented characters can overflow the column.
- Never use `FLOAT` or `DOUBLE` for money. The rounding policy is defined in the payroll phase, not in the column type.
- An Oracle `DATE` also holds a time part. Business dates are stored with time 00:00:00 (`LocalDate` guarantees it).
- All system time is an instant in UTC. Conversion to WIB, WITA or WIT happens only when displaying. `hibernate.jdbc.time_zone: UTC` is already set in `application.yaml`.
- Provisional fallbacks: if Hibernate validation rejects `TIMESTAMP WITH TIME ZONE` for `Instant`, switch to `TIMESTAMP(6)` with an explicit mapping. If it rejects `BOOLEAN`, or the schema must run on Oracle 19c, use `NUMBER(1)` with `CHECK (col IN (0,1))`. Decide once and apply to all tables.
- Status values are stored as text, never as the enum ordinal number.

## 8. Audit columns

Every mutable table (master data and transactions):

| Column | Definition |
| --- | --- |
| `created_at` | `TIMESTAMP(6) WITH TIME ZONE DEFAULT SYSTIMESTAMP NOT NULL` |
| `created_by` | `VARCHAR2(100 CHAR) NOT NULL` |
| `updated_at` | `TIMESTAMP(6) WITH TIME ZONE DEFAULT SYSTIMESTAMP NOT NULL` |
| `updated_by` | `VARCHAR2(100 CHAR) NOT NULL` |
| `version` | `NUMBER(10) DEFAULT 0 NOT NULL` (optimistic locking, only where concurrent updates matter: leave balance, payroll, approval) |

Rules:

- Spring Data JPA Auditing fills these columns (Phase 3). The database default is only a safety net for seed data.
- `created_by` and `updated_by` store the username as text, or `SYSTEM` for background jobs. They are not foreign keys, because jobs have no user and history must survive user deactivation.
- On insert, `updated_*` equals `created_*`.
- Append-only tables (audit log, login history, payroll snapshot) only have `created_at` and `created_by`. They are never updated.
- Soft delete is only for master data that must be hidden but not erased: `deleted_at` and `deleted_by` (NULL means active). Never delete or soft-delete payroll, attendance, salary, approval or audit data.

## 9. Migrations

- Location: `src/main/resources/db/migration`.
- File name: `V<number>__<verb>_<object>.sql` with two underscores, for example `V1__create_authentication_tables.sql`. Numbers increase by one.
- One purpose per file: the tables of one module, or one added column, or one seed list. Seed data lives in its own file.
- Every migration must run on an empty `HRIS` schema, from V1 upward.
- Never drop a table or column that holds data without an ADR and a data-preserving plan.
- Oracle syntax only. SQL statements end with `;`. A PL/SQL block ends with `/` on its own line. No `AUTO_INCREMENT`, `SERIAL` or `LIMIT`.
- After each module, run `docs/database/verify-conventions.sql`.

## 10. New table checklist

- [ ] Plural snake_case name, no reserved word
- [ ] `id` identity primary key named `pk_<table>`
- [ ] Foreign keys named and indexed
- [ ] Money `NUMBER(19,2)`, text with `CHAR`, statuses with `CHECK`
- [ ] Audit columns, or documented as append-only
- [ ] Unique constraints on business keys
- [ ] Migration runs on an empty schema and the verification script reports no violation
- [ ] ERD updated with the business reason of each relationship