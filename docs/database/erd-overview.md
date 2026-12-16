 @'
# Initial ERD Overview

Status: initial design from Phase 2. Columns are refined by the migration of each module. Update this file in the same commit as the migration that changes a relationship.

Scope: identity, organization, employee and employment, time (attendance, leave, overtime), approval, compensation and payroll, audit.

Not modeled yet: recruitment, onboarding and offboarding checklists, performance, reimbursement, loan, THR, tax and BPJS configuration, reporting. They are added when their phase starts.

## How to read the diagrams

- Cardinality: `||` exactly one, `|o` zero or one, `o{` zero or many, `|{` one or many.
- Only key columns are shown. Every mutable table also has the audit columns from `conventions.md`.
- Column types are logical (number, string, date, timestamp, boolean). Real Oracle types follow `conventions.md`.
- Mermaid diagrams render on GitHub. In an editor, use a Mermaid preview extension.

## Design principles

1. A person is not a job. `employees` holds the person once. `employments` holds the work relationship, so a rehire creates a new employment and never overwrites history. Attendance, leave, overtime and payroll attach to `employments`.
2. History is effective-dated. Contracts, assignments and compensation have effective dates. A change adds a row and closes the previous one. Nothing is overwritten.
3. Approval is a real relationship. Each request table holds `approval_request_id` as a foreign key. A generic "type plus id" reference is not used, because the database cannot protect it.
4. Payroll results are snapshots. `payroll_entry_details` copies component code, name and amount at calculation time. Later configuration changes never change an old payslip.
5. Accounts and HR records are separate. A login account can exist without an employee (super admin), and an employee can exist without an account.
6. Tax and BPJS configuration has no foreign key to people. It is effective-dated and selected by date. It is designed in Phase 14, after the rules are verified from official sources.

## 1. Identity and access (Phase 4)

```mermaid
erDiagram
    users ||--o{ user_roles : has
    roles ||--o{ user_roles : assigned
    roles ||--o{ role_permissions : bundles
    permissions ||--o{ role_permissions : granted
    users ||--o{ refresh_tokens : owns
    users ||--o{ password_reset_tokens : requests
    users |o--o{ login_histories : attempts
    users |o--o| employees : account

    users {
        number id PK
        string username UK
        string email UK
        string password_hash
        string status
        number failed_login_count
        timestamp locked_until
    }
    roles {
        number id PK
        string code UK
        string name
    }
    permissions {
        number id PK
        string code UK
        string name
    }
    user_roles {
        number id PK
        number user_id FK
        number role_id FK
    }
    role_permissions {
        number id PK
        number role_id FK
        number permission_id FK
    }
    refresh_tokens {
        number id PK
        number user_id FK
        string token_hash UK
        string family_id
        timestamp expires_at
        timestamp revoked_at
    }
    password_reset_tokens {
        number id PK
        number user_id FK
        string token_hash UK
        timestamp expires_at
        timestamp used_at
    }
    login_histories {
        number id PK
        number user_id FK
        string username
        boolean is_success
        timestamp occurred_at
    }
```

| Relationship | Cardinality | Business reason |
| --- | --- | --- |
| users to user_roles | 1:N | One account can hold several roles, for example HR_MANAGER and EMPLOYEE. |
| roles to user_roles | 1:N | One role is assigned to many accounts. A unique pair keeps each assignment once. |
| roles and permissions via role_permissions | N:M | A role is a bundle of fine-grained permissions (for example PAYROLL_FINALIZE). Access is decided by permission, not by role name alone. |
| users to refresh_tokens | 1:N | Every login creates a refresh token. Rotation revokes the old token and issues a new one in the same family, so reuse of a stolen token can be detected. Only a hash is stored. |
| users to password_reset_tokens | 1:N | A reset link is single use and expires. Only a hash is stored. |
| users to login_histories | 1:N, optional | Attempts are recorded even for unknown usernames, so `user_id` is nullable and the typed username is kept as text. |
| users to employees | 0..1 : 0..1 | Login account and HR record are separate. The super admin has no employee record. A staff member may have no account. `employees.user_id` is nullable and unique. |

## 2. Organization (Phase 5)

```mermaid
erDiagram
    companies ||--o{ branches : has
    companies ||--o{ divisions : has
    companies ||--o{ departments : has
    companies ||--o{ positions : defines
    divisions |o--o{ departments : groups
    departments |o--o{ departments : parent
    job_levels ||--o{ positions : classifies

    companies {
        number id PK
        string code UK
        string legal_name
        string tax_id
    }
    branches {
        number id PK
        number company_id FK
        string code
        string name
    }
    divisions {
        number id PK
        number company_id FK
        string code
        string name
    }
    departments {
        number id PK
        number company_id FK
        number division_id FK
        number parent_department_id FK
        string code
        string name
    }
    job_levels {
        number id PK
        string code UK
        string name
        number rank_order
    }
    positions {
        number id PK
        number company_id FK
        number job_level_id FK
        string code
        string title
    }
```

| Relationship | Cardinality | Business reason |
| --- | --- | --- |
| companies to branches | 1:N | One legal entity operates several offices. Branch code is unique per company. |
| companies to divisions | 1:N | Divisions group departments inside one company. |
| companies to departments | 1:N | Every department belongs to one company, so reports and payroll can be filtered by company. |
| divisions to departments | 1:N, optional | A department may sit under a division, but small companies can skip divisions. |
| departments to departments (parent) | self, optional | Departments form a tree (organization hierarchy). The top department has no parent. |
| companies to positions | 1:N | Job titles are defined per company. |
| job_levels to positions | 1:N | Every position has a seniority level used for grading and reporting. |

## 3. Employee and employment (Phase 6 and 7)

```mermaid
erDiagram
    employees ||--o{ employee_addresses : has
    employees ||--o{ employee_emergency_contacts : has
    employees ||--o{ employee_educations : has
    employees ||--o{ employee_documents : has
    employees ||--o{ employments : works
    companies ||--o{ employments : employs
    employments ||--o{ employment_contracts : covered
    salary_grades |o--o{ employment_contracts : applies
    employments ||--o{ employment_assignments : placed
    branches ||--o{ employment_assignments : hosts
    departments ||--o{ employment_assignments : staffs
    positions ||--o{ employment_assignments : filled
    employees |o--o{ employment_assignments : supervises
    departments ||--o{ department_managers : led
    employees ||--o{ department_managers : leads

    employees {
        number id PK
        string employee_number UK
        number user_id FK, UK
        string full_name
        string nik UK
        date birth_date
        string status
    }
    employee_addresses {
        number id PK
        number employee_id FK
        string address_type
        string address_line
        string city
    }
    employee_emergency_contacts {
        number id PK
        number employee_id FK
        string contact_name
        string phone_number
        string relationship_type
    }
    employee_educations {
        number id PK
        number employee_id FK
        string education_level
        string institution_name
        number graduation_year
    }
    employee_documents {
        number id PK
        number employee_id FK
        string document_type
        string file_name
        string storage_path
    }
    employments {
        number id PK
        number employee_id FK
        number company_id FK
        date hire_date
        date end_date
        string employment_status
    }
    salary_grades {
        number id PK
        string code UK
        string name
        number min_amount
        number max_amount
    }
    employment_contracts {
        number id PK
        number employment_id FK
        number salary_grade_id FK
        string contract_type
        date start_date
        date end_date
    }
    employment_assignments {
        number id PK
        number employment_id FK
        number branch_id FK
        number department_id FK
        number position_id FK
        number manager_employee_id FK
        date effective_from
        date effective_to
    }
    department_managers {
        number id PK
        number department_id FK
        number employee_id FK
        date effective_from
        date effective_to
    }
```

| Relationship | Cardinality | Business reason |
| --- | --- | --- |
| employees to detail tables (address, emergency contact, education, document metadata) | 1:N each | A person has several addresses, contacts, education records and documents. Personal data is split so access can be limited per table. |
| employees to employments | 1:N | One person can be hired again after leaving. Each stay is a separate employment, so old attendance and payroll stay with the old stay. |
| companies to employments | 1:N | The legal employer is needed for tax and BPJS reporting. |
| employments to employment_contracts | 1:N | Contracts are renewed (probation, contract 1, contract 2, permanent). Every contract is kept as history. |
| salary_grades to employment_contracts | 1:N, optional | The contract sets the salary band. Optional because probation may not have a grade yet. |
| employments to employment_assignments | 1:N | Transfers and promotions add a row. The current placement is the row without an end date. |
| branches, departments, positions to employment_assignments | 1:N each | A placement answers three questions: which office, which team, which job. |
| employees to employment_assignments (supervisor) | 1:N, optional | The reporting line, used to route approvals. Empty for the top of the hierarchy. |
| departments to department_managers | 1:N | A department changes manager over time. History is needed to know who could approve at a given date. |
| employees to department_managers | 1:N | The manager is an employee. A separate table keeps departments (Phase 5) independent from employees (Phase 6). |

## 4. Attendance, leave and overtime (Phase 8 to 10)

```mermaid
erDiagram
    employments ||--o{ employee_schedules : scheduled
    work_shifts ||--o{ employee_schedules : defines
    employments ||--o{ attendances : records
    attendances ||--o{ attendance_corrections : corrected
    employments ||--o{ leave_balances : holds
    leave_types ||--o{ leave_balances : typed
    leave_balances ||--o{ leave_balance_adjustments : adjusted
    employments ||--o{ leave_requests : submits
    leave_types ||--o{ leave_requests : typed
    employments ||--o{ overtime_requests : submits
    approval_requests ||--o| attendance_corrections : decides
    approval_requests ||--o| leave_requests : decides
    approval_requests ||--o| overtime_requests : decides

    work_shifts {
        number id PK
        string code UK
        string start_time
        string end_time
        number break_minutes
    }
    employee_schedules {
        number id PK
        number employment_id FK
        number work_shift_id FK
        date work_date
    }
    attendances {
        number id PK
        number employment_id FK
        date attendance_date
        timestamp check_in_at
        timestamp check_out_at
        number work_minutes
        string status
    }
    attendance_corrections {
        number id PK
        number attendance_id FK
        number approval_request_id FK, UK
        timestamp requested_check_in_at
        timestamp requested_check_out_at
        string reason
    }
    leave_types {
        number id PK
        string code UK
        string name
        boolean is_paid
    }
    leave_balances {
        number id PK
        number employment_id FK
        number leave_type_id FK
        number balance_year
        number entitled_days
        number used_days
    }
    leave_balance_adjustments {
        number id PK
        number leave_balance_id FK
        number adjusted_days
        string reason
    }
    leave_requests {
        number id PK
        number employment_id FK
        number leave_type_id FK
        number approval_request_id FK, UK
        date start_date
        date end_date
        number total_days
        string status
    }
    overtime_requests {
        number id PK
        number employment_id FK
        number approval_request_id FK, UK
        date overtime_date
        number requested_hours
        number approved_hours
        string status
    }
```

| Relationship | Cardinality | Business reason |
| --- | --- | --- |
| employments to employee_schedules | 1:N | The planned shift per work date. Unique per employment and date. |
| work_shifts to employee_schedules | 1:N | One shift definition is used by many employees. |
| employments to attendances | 1:N | Actual check-in and check-out per work date. Unique per employment and date, which blocks duplicate check-in. |
| attendances to attendance_corrections | 1:N | A record can be corrected more than once. The original stays, and corrections are separate rows for audit. |
| employments to leave_balances | 1:N | A balance per leave type per year. Tied to the employment, so a rehire starts fresh. |
| leave_types to leave_balances and leave_requests | 1:N each | Annual, sick, unpaid and special leave follow different rules. |
| leave_balances to leave_balance_adjustments | 1:N | Manual HR corrections are separate rows with a reason, so every balance change can be explained. |
| employments to leave_requests | 1:N | A rejected request never reduces the balance. The service enforces this by status. |
| employments to overtime_requests | 1:N | Approved overtime hours become an income component in payroll. |
| approval_requests to attendance_corrections, leave_requests, overtime_requests | 1:0..1 each | Each request has exactly one approval request. The unique foreign key means one approval cannot decide two requests. |

## 5. Approval workflow (Phase 11)

```mermaid
erDiagram
    approval_flows ||--o{ approval_flow_steps : has
    roles ||--o{ approval_flow_steps : approves
    approval_flows ||--o{ approval_requests : followed
    users ||--o{ approval_requests : submits
    approval_requests ||--o{ approval_actions : history
    users ||--o{ approval_actions : acts
    users ||--o{ approval_delegations : delegator
    users ||--o{ approval_delegations : delegate

    approval_flows {
        number id PK
        string code UK
        string request_type
        boolean is_active
    }
    approval_flow_steps {
        number id PK
        number approval_flow_id FK
        number approver_role_id FK
        number step_order
    }
    approval_requests {
        number id PK
        number approval_flow_id FK
        number requested_by_user_id FK
        string status
        number current_step_order
    }
    approval_actions {
        number id PK
        number approval_request_id FK
        number actor_user_id FK
        number step_order
        string action
        string remarks
        timestamp acted_at
    }
    approval_delegations {
        number id PK
        number delegator_user_id FK
        number delegate_user_id FK
        date start_date
        date end_date
    }
```

| Relationship | Cardinality | Business reason |
| --- | --- | --- |
| approval_flows to approval_flow_steps | 1:N | A flow defines ordered steps, which gives multi-level approval. |
| roles to approval_flow_steps | 1:N | Each step names the role allowed to approve. The service also checks scope, for example that the approver manages the requester's department. |
| approval_flows to approval_requests | 1:N | Each request follows one flow and walks through its steps. |
| users to approval_requests | 1:N | Records who submitted the request. |
| approval_requests to approval_actions | 1:N | Every approve, reject or revision request is a row. Append-only history. |
| users to approval_actions | 1:N | Records who acted. The service blocks actions outside the user's authority. |
| users to approval_delegations (twice) | 1:N each | A delegator hands authority to a delegate for a date range, for example during leave. |

## 6. Compensation and payroll (Phase 12, 13, 16)

```mermaid
erDiagram
    employments ||--o{ employee_compensations : paid
    employee_compensations ||--o{ employee_compensation_items : includes
    pay_components ||--o{ employee_compensation_items : typed
    payroll_periods ||--o{ payroll_runs : processed
    approval_requests ||--o| payroll_runs : approves
    payroll_runs ||--o{ payroll_entries : produces
    employments ||--o{ payroll_entries : paid
    payroll_entries ||--o{ payroll_entry_details : itemizes
    pay_components ||--o{ payroll_entry_details : classifies
    payroll_entries ||--o| payslips : generates

    pay_components {
        number id PK
        string code UK
        string name
        string component_type
        boolean is_taxable
    }
    employee_compensations {
        number id PK
        number employment_id FK
        date effective_from
        date effective_to
        number basic_salary_amount
    }
    employee_compensation_items {
        number id PK
        number employee_compensation_id FK
        number pay_component_id FK
        number amount
    }
    payroll_periods {
        number id PK
        string period_code UK
        date start_date
        date end_date
        string status
    }
    payroll_runs {
        number id PK
        number payroll_period_id FK
        number approval_request_id FK, UK
        string run_type
        number run_number
        string status
        timestamp finalized_at
    }
    payroll_entries {
        number id PK
        number payroll_run_id FK
        number employment_id FK
        number gross_amount
        number total_deduction_amount
        number net_amount
    }
    payroll_entry_details {
        number id PK
        number payroll_entry_id FK
        number pay_component_id FK
        string component_code
        string component_name
        string category
        number amount
    }
    payslips {
        number id PK
        number payroll_entry_id FK, UK
        string payslip_number UK
        timestamp generated_at
    }
```

| Relationship | Cardinality | Business reason |
| --- | --- | --- |
| employments to employee_compensations | 1:N | Salary changes are effective-dated rows. Payroll picks the row valid for the period, and salary history is kept. |
| employee_compensations to employee_compensation_items | 1:N | Fixed allowances and deductions belong to one salary version. |
| pay_components to compensation items and payroll details | 1:N each | One catalog (basic, meal, transport, overtime, tax, BPJS) keeps naming and taxability consistent everywhere. |
| payroll_periods to payroll_runs | 1:N | A period has one regular run and later adjustment runs. A final run is never edited. Corrections are new runs. |
| approval_requests to payroll_runs | 1:0..1 | Finalizing payroll requires approval from an authorized user. |
| payroll_runs to payroll_entries | 1:N | One result row per employee per run. |
| employments to payroll_entries | 1:N | Unique per run and employment, so duplicate processing is blocked by the database. |
| payroll_entries to payroll_entry_details | 1:N | Itemized lines copied as a snapshot (code, name, amount at calculation time). |
| payroll_entries to payslips | 1:0..1 | A payslip is generated only from a finalized entry. An employee can read only their own. |

## 7. Audit (Phase 21)

```mermaid
erDiagram
    audit_logs {
        number id PK
        string actor_username
        string action
        string entity_type
        number entity_id
        string old_values
        string new_values
        string ip_address
        timestamp occurred_at
    }
```

`audit_logs` has no foreign keys on purpose (see exceptions below).

## Key business constraints

These rules are enforced by the database, not only by Java code.

| Table | Constraint | Prevents |
| --- | --- | --- |
| employees | unique `employee_number`, unique `nik` | Duplicate employee records |
| employments | function-based unique index on `employee_id` for ACTIVE rows only | Two active employments for one person |
| attendances | unique (`employment_id`, `attendance_date`) | Duplicate check-in |
| employee_schedules | unique (`employment_id`, `work_date`) | Two shifts on one day |
| leave_balances | unique (`employment_id`, `leave_type_id`, `balance_year`) | Two balances for the same leave type and year |
| user_roles, role_permissions | unique pair | Duplicate assignment |
| approval_flow_steps | unique (`approval_flow_id`, `step_order`) | Two steps at the same position |
| payroll_runs | unique (`payroll_period_id`, `run_number`) | Duplicate run numbers |
| payroll_entries | unique (`payroll_run_id`, `employment_id`) | Paying one employee twice in a run |
| payslips | unique `payroll_entry_id` | Two payslips for one result |

Rules the database cannot express (no overlapping assignment dates for one employment, approver authority, leave balance cannot go negative) are enforced in the service layer and covered by tests.

## Migration order

Tables are created in the phase where their business logic is built. A table can only reference tables created in an earlier phase.

| Phase | Tables | Depends on |
| --- | --- | --- |
| 4 | users, roles, permissions, user_roles, role_permissions, refresh_tokens, password_reset_tokens, login_histories | none |
| 5 | companies, branches, divisions, departments, job_levels, positions | none |
| 6 | employees and its four detail tables | users |
| 7 | salary_grades, employments, employment_contracts, employment_assignments, department_managers | employees, companies, branches, departments, positions |
| 8 | work_shifts, employee_schedules, attendances, attendance_corrections | employments, approval_requests (open decision 1) |
| 9 | leave_types, leave_balances, leave_balance_adjustments, leave_requests | employments, approval_requests |
| 10 | overtime_requests, overtime policy | employments, approval_requests |
| 11 | approval_flows, approval_flow_steps, approval_requests, approval_actions, approval_delegations | users, roles |
| 12 | pay_components, employee_compensations, employee_compensation_items | employments, salary_grades |
| 13 | payroll_periods, payroll_runs, payroll_entries, payroll_entry_details | employments, pay_components, approval_requests |
| 14 | tax and BPJS configuration, employee tax profile | designed after official rules are verified |
| 16 | payslips | payroll_entries |
| 21 | audit_logs | none |

## Open decisions

1. **Approval comes after the tables that need it.** Attendance corrections, leave requests and overtime requests reference `approval_requests`, but the roadmap builds the approval engine in Phase 11. Recommended: build Phase 11 before Phase 8. It only depends on users, roles and organization, and the master prompt allows ordering by business dependency. The alternative is to build requests with a plain status first and add `approval_request_id` later, which means rework. Decide when Phase 8 starts.
2. **`salary_grades` is created in Phase 7**, because contracts reference it. Its data is filled in Phase 12.
3. **Tax and BPJS tables are deferred to Phase 14.** Rates must come from official sources and must not be guessed.
4. **Leave balance starts as counters plus adjustments.** Revisit a full ledger table if auditing needs it.

## Documented exceptions to the foreign key rule

- `audit_logs.entity_type` and `entity_id`: no foreign key. The audit trail must outlive the data it describes and must cover every table.
- `created_by` and `updated_by`: text, not a foreign key (see `conventions.md`).
- `login_histories.username`: a text copy, because failed logins may use usernames that do not exist.
  '@

[System.IO.File]::WriteAllText("$PWD\docs\database\erd-overview.md", $erd, (New-Object System.Text.UTF8Encoding $false))
Get-ChildItem docs\databaseNew-Item -ItemType Directory -Force -Path "docs\database" | Out-Null

$erd = @'
# Initial ERD Overview

Status: initial design from Phase 2. Columns are refined by the migration of each module. Update this file in the same commit as the migration that changes a relationship.

Scope: identity, organization, employee and employment, time (attendance, leave, overtime), approval, compensation and payroll, audit.

Not modeled yet: recruitment, onboarding and offboarding checklists, performance, reimbursement, loan, THR, tax and BPJS configuration, reporting. They are added when their phase starts.

## How to read the diagrams

- Cardinality: `||` exactly one, `|o` zero or one, `o{` zero or many, `|{` one or many.
- Only key columns are shown. Every mutable table also has the audit columns from `conventions.md`.
- Column types are logical (number, string, date, timestamp, boolean). Real Oracle types follow `conventions.md`.
- Mermaid diagrams render on GitHub. In an editor, use a Mermaid preview extension.

## Design principles

1. A person is not a job. `employees` holds the person once. `employments` holds the work relationship, so a rehire creates a new employment and never overwrites history. Attendance, leave, overtime and payroll attach to `employments`.
2. History is effective-dated. Contracts, assignments and compensation have effective dates. A change adds a row and closes the previous one. Nothing is overwritten.
3. Approval is a real relationship. Each request table holds `approval_request_id` as a foreign key. A generic "type plus id" reference is not used, because the database cannot protect it.
4. Payroll results are snapshots. `payroll_entry_details` copies component code, name and amount at calculation time. Later configuration changes never change an old payslip.
5. Accounts and HR records are separate. A login account can exist without an employee (super admin), and an employee can exist without an account.
6. Tax and BPJS configuration has no foreign key to people. It is effective-dated and selected by date. It is designed in Phase 14, after the rules are verified from official sources.

## 1. Identity and access (Phase 4)

```mermaid
erDiagram
    users ||--o{ user_roles : has
    roles ||--o{ user_roles : assigned
    roles ||--o{ role_permissions : bundles
    permissions ||--o{ role_permissions : granted
    users ||--o{ refresh_tokens : owns
    users ||--o{ password_reset_tokens : requests
    users |o--o{ login_histories : attempts
    users |o--o| employees : account

    users {
        number id PK
        string username UK
        string email UK
        string password_hash
        string status
        number failed_login_count
        timestamp locked_until
    }
    roles {
        number id PK
        string code UK
        string name
    }
    permissions {
        number id PK
        string code UK
        string name
    }
    user_roles {
        number id PK
        number user_id FK
        number role_id FK
    }
    role_permissions {
        number id PK
        number role_id FK
        number permission_id FK
    }
    refresh_tokens {
        number id PK
        number user_id FK
        string token_hash UK
        string family_id
        timestamp expires_at
        timestamp revoked_at
    }
    password_reset_tokens {
        number id PK
        number user_id FK
        string token_hash UK
        timestamp expires_at
        timestamp used_at
    }
    login_histories {
        number id PK
        number user_id FK
        string username
        boolean is_success
        timestamp occurred_at
    }
```

| Relationship | Cardinality | Business reason |
| --- | --- | --- |
| users to user_roles | 1:N | One account can hold several roles, for example HR_MANAGER and EMPLOYEE. |
| roles to user_roles | 1:N | One role is assigned to many accounts. A unique pair keeps each assignment once. |
| roles and permissions via role_permissions | N:M | A role is a bundle of fine-grained permissions (for example PAYROLL_FINALIZE). Access is decided by permission, not by role name alone. |
| users to refresh_tokens | 1:N | Every login creates a refresh token. Rotation revokes the old token and issues a new one in the same family, so reuse of a stolen token can be detected. Only a hash is stored. |
| users to password_reset_tokens | 1:N | A reset link is single use and expires. Only a hash is stored. |
| users to login_histories | 1:N, optional | Attempts are recorded even for unknown usernames, so `user_id` is nullable and the typed username is kept as text. |
| users to employees | 0..1 : 0..1 | Login account and HR record are separate. The super admin has no employee record. A staff member may have no account. `employees.user_id` is nullable and unique. |

## 2. Organization (Phase 5)

```mermaid
erDiagram
    companies ||--o{ branches : has
    companies ||--o{ divisions : has
    companies ||--o{ departments : has
    companies ||--o{ positions : defines
    divisions |o--o{ departments : groups
    departments |o--o{ departments : parent
    job_levels ||--o{ positions : classifies

    companies {
        number id PK
        string code UK
        string legal_name
        string tax_id
    }
    branches {
        number id PK
        number company_id FK
        string code
        string name
    }
    divisions {
        number id PK
        number company_id FK
        string code
        string name
    }
    departments {
        number id PK
        number company_id FK
        number division_id FK
        number parent_department_id FK
        string code
        string name
    }
    job_levels {
        number id PK
        string code UK
        string name
        number rank_order
    }
    positions {
        number id PK
        number company_id FK
        number job_level_id FK
        string code
        string title
    }
```

| Relationship | Cardinality | Business reason |
| --- | --- | --- |
| companies to branches | 1:N | One legal entity operates several offices. Branch code is unique per company. |
| companies to divisions | 1:N | Divisions group departments inside one company. |
| companies to departments | 1:N | Every department belongs to one company, so reports and payroll can be filtered by company. |
| divisions to departments | 1:N, optional | A department may sit under a division, but small companies can skip divisions. |
| departments to departments (parent) | self, optional | Departments form a tree (organization hierarchy). The top department has no parent. |
| companies to positions | 1:N | Job titles are defined per company. |
| job_levels to positions | 1:N | Every position has a seniority level used for grading and reporting. |

## 3. Employee and employment (Phase 6 and 7)

```mermaid
erDiagram
    employees ||--o{ employee_addresses : has
    employees ||--o{ employee_emergency_contacts : has
    employees ||--o{ employee_educations : has
    employees ||--o{ employee_documents : has
    employees ||--o{ employments : works
    companies ||--o{ employments : employs
    employments ||--o{ employment_contracts : covered
    salary_grades |o--o{ employment_contracts : applies
    employments ||--o{ employment_assignments : placed
    branches ||--o{ employment_assignments : hosts
    departments ||--o{ employment_assignments : staffs
    positions ||--o{ employment_assignments : filled
    employees |o--o{ employment_assignments : supervises
    departments ||--o{ department_managers : led
    employees ||--o{ department_managers : leads

    employees {
        number id PK
        string employee_number UK
        number user_id FK, UK
        string full_name
        string nik UK
        date birth_date
        string status
    }
    employee_addresses {
        number id PK
        number employee_id FK
        string address_type
        string address_line
        string city
    }
    employee_emergency_contacts {
        number id PK
        number employee_id FK
        string contact_name
        string phone_number
        string relationship_type
    }
    employee_educations {
        number id PK
        number employee_id FK
        string education_level
        string institution_name
        number graduation_year
    }
    employee_documents {
        number id PK
        number employee_id FK
        string document_type
        string file_name
        string storage_path
    }
    employments {
        number id PK
        number employee_id FK
        number company_id FK
        date hire_date
        date end_date
        string employment_status
    }
    salary_grades {
        number id PK
        string code UK
        string name
        number min_amount
        number max_amount
    }
    employment_contracts {
        number id PK
        number employment_id FK
        number salary_grade_id FK
        string contract_type
        date start_date
        date end_date
    }
    employment_assignments {
        number id PK
        number employment_id FK
        number branch_id FK
        number department_id FK
        number position_id FK
        number manager_employee_id FK
        date effective_from
        date effective_to
    }
    department_managers {
        number id PK
        number department_id FK
        number employee_id FK
        date effective_from
        date effective_to
    }
```

| Relationship | Cardinality | Business reason |
| --- | --- | --- |
| employees to detail tables (address, emergency contact, education, document metadata) | 1:N each | A person has several addresses, contacts, education records and documents. Personal data is split so access can be limited per table. |
| employees to employments | 1:N | One person can be hired again after leaving. Each stay is a separate employment, so old attendance and payroll stay with the old stay. |
| companies to employments | 1:N | The legal employer is needed for tax and BPJS reporting. |
| employments to employment_contracts | 1:N | Contracts are renewed (probation, contract 1, contract 2, permanent). Every contract is kept as history. |
| salary_grades to employment_contracts | 1:N, optional | The contract sets the salary band. Optional because probation may not have a grade yet. |
| employments to employment_assignments | 1:N | Transfers and promotions add a row. The current placement is the row without an end date. |
| branches, departments, positions to employment_assignments | 1:N each | A placement answers three questions: which office, which team, which job. |
| employees to employment_assignments (supervisor) | 1:N, optional | The reporting line, used to route approvals. Empty for the top of the hierarchy. |
| departments to department_managers | 1:N | A department changes manager over time. History is needed to know who could approve at a given date. |
| employees to department_managers | 1:N | The manager is an employee. A separate table keeps departments (Phase 5) independent from employees (Phase 6). |

## 4. Attendance, leave and overtime (Phase 8 to 10)

```mermaid
erDiagram
    employments ||--o{ employee_schedules : scheduled
    work_shifts ||--o{ employee_schedules : defines
    employments ||--o{ attendances : records
    attendances ||--o{ attendance_corrections : corrected
    employments ||--o{ leave_balances : holds
    leave_types ||--o{ leave_balances : typed
    leave_balances ||--o{ leave_balance_adjustments : adjusted
    employments ||--o{ leave_requests : submits
    leave_types ||--o{ leave_requests : typed
    employments ||--o{ overtime_requests : submits
    approval_requests ||--o| attendance_corrections : decides
    approval_requests ||--o| leave_requests : decides
    approval_requests ||--o| overtime_requests : decides

    work_shifts {
        number id PK
        string code UK
        string start_time
        string end_time
        number break_minutes
    }
    employee_schedules {
        number id PK
        number employment_id FK
        number work_shift_id FK
        date work_date
    }
    attendances {
        number id PK
        number employment_id FK
        date attendance_date
        timestamp check_in_at
        timestamp check_out_at
        number work_minutes
        string status
    }
    attendance_corrections {
        number id PK
        number attendance_id FK
        number approval_request_id FK, UK
        timestamp requested_check_in_at
        timestamp requested_check_out_at
        string reason
    }
    leave_types {
        number id PK
        string code UK
        string name
        boolean is_paid
    }
    leave_balances {
        number id PK
        number employment_id FK
        number leave_type_id FK
        number balance_year
        number entitled_days
        number used_days
    }
    leave_balance_adjustments {
        number id PK
        number leave_balance_id FK
        number adjusted_days
        string reason
    }
    leave_requests {
        number id PK
        number employment_id FK
        number leave_type_id FK
        number approval_request_id FK, UK
        date start_date
        date end_date
        number total_days
        string status
    }
    overtime_requests {
        number id PK
        number employment_id FK
        number approval_request_id FK, UK
        date overtime_date
        number requested_hours
        number approved_hours
        string status
    }
```

| Relationship | Cardinality | Business reason |
| --- | --- | --- |
| employments to employee_schedules | 1:N | The planned shift per work date. Unique per employment and date. |
| work_shifts to employee_schedules | 1:N | One shift definition is used by many employees. |
| employments to attendances | 1:N | Actual check-in and check-out per work date. Unique per employment and date, which blocks duplicate check-in. |
| attendances to attendance_corrections | 1:N | A record can be corrected more than once. The original stays, and corrections are separate rows for audit. |
| employments to leave_balances | 1:N | A balance per leave type per year. Tied to the employment, so a rehire starts fresh. |
| leave_types to leave_balances and leave_requests | 1:N each | Annual, sick, unpaid and special leave follow different rules. |
| leave_balances to leave_balance_adjustments | 1:N | Manual HR corrections are separate rows with a reason, so every balance change can be explained. |
| employments to leave_requests | 1:N | A rejected request never reduces the balance. The service enforces this by status. |
| employments to overtime_requests | 1:N | Approved overtime hours become an income component in payroll. |
| approval_requests to attendance_corrections, leave_requests, overtime_requests | 1:0..1 each | Each request has exactly one approval request. The unique foreign key means one approval cannot decide two requests. |

## 5. Approval workflow (Phase 11)

```mermaid
erDiagram
    approval_flows ||--o{ approval_flow_steps : has
    roles ||--o{ approval_flow_steps : approves
    approval_flows ||--o{ approval_requests : followed
    users ||--o{ approval_requests : submits
    approval_requests ||--o{ approval_actions : history
    users ||--o{ approval_actions : acts
    users ||--o{ approval_delegations : delegator
    users ||--o{ approval_delegations : delegate

    approval_flows {
        number id PK
        string code UK
        string request_type
        boolean is_active
    }
    approval_flow_steps {
        number id PK
        number approval_flow_id FK
        number approver_role_id FK
        number step_order
    }
    approval_requests {
        number id PK
        number approval_flow_id FK
        number requested_by_user_id FK
        string status
        number current_step_order
    }
    approval_actions {
        number id PK
        number approval_request_id FK
        number actor_user_id FK
        number step_order
        string action
        string remarks
        timestamp acted_at
    }
    approval_delegations {
        number id PK
        number delegator_user_id FK
        number delegate_user_id FK
        date start_date
        date end_date
    }
```

| Relationship | Cardinality | Business reason |
| --- | --- | --- |
| approval_flows to approval_flow_steps | 1:N | A flow defines ordered steps, which gives multi-level approval. |
| roles to approval_flow_steps | 1:N | Each step names the role allowed to approve. The service also checks scope, for example that the approver manages the requester's department. |
| approval_flows to approval_requests | 1:N | Each request follows one flow and walks through its steps. |
| users to approval_requests | 1:N | Records who submitted the request. |
| approval_requests to approval_actions | 1:N | Every approve, reject or revision request is a row. Append-only history. |
| users to approval_actions | 1:N | Records who acted. The service blocks actions outside the user's authority. |
| users to approval_delegations (twice) | 1:N each | A delegator hands authority to a delegate for a date range, for example during leave. |

## 6. Compensation and payroll (Phase 12, 13, 16)

```mermaid
erDiagram
    employments ||--o{ employee_compensations : paid
    employee_compensations ||--o{ employee_compensation_items : includes
    pay_components ||--o{ employee_compensation_items : typed
    payroll_periods ||--o{ payroll_runs : processed
    approval_requests ||--o| payroll_runs : approves
    payroll_runs ||--o{ payroll_entries : produces
    employments ||--o{ payroll_entries : paid
    payroll_entries ||--o{ payroll_entry_details : itemizes
    pay_components ||--o{ payroll_entry_details : classifies
    payroll_entries ||--o| payslips : generates

    pay_components {
        number id PK
        string code UK
        string name
        string component_type
        boolean is_taxable
    }
    employee_compensations {
        number id PK
        number employment_id FK
        date effective_from
        date effective_to
        number basic_salary_amount
    }
    employee_compensation_items {
        number id PK
        number employee_compensation_id FK
        number pay_component_id FK
        number amount
    }
    payroll_periods {
        number id PK
        string period_code UK
        date start_date
        date end_date
        string status
    }
    payroll_runs {
        number id PK
        number payroll_period_id FK
        number approval_request_id FK, UK
        string run_type
        number run_number
        string status
        timestamp finalized_at
    }
    payroll_entries {
        number id PK
        number payroll_run_id FK
        number employment_id FK
        number gross_amount
        number total_deduction_amount
        number net_amount
    }
    payroll_entry_details {
        number id PK
        number payroll_entry_id FK
        number pay_component_id FK
        string component_code
        string component_name
        string category
        number amount
    }
    payslips {
        number id PK
        number payroll_entry_id FK, UK
        string payslip_number UK
        timestamp generated_at
    }
```

| Relationship | Cardinality | Business reason |
| --- | --- | --- |
| employments to employee_compensations | 1:N | Salary changes are effective-dated rows. Payroll picks the row valid for the period, and salary history is kept. |
| employee_compensations to employee_compensation_items | 1:N | Fixed allowances and deductions belong to one salary version. |
| pay_components to compensation items and payroll details | 1:N each | One catalog (basic, meal, transport, overtime, tax, BPJS) keeps naming and taxability consistent everywhere. |
| payroll_periods to payroll_runs | 1:N | A period has one regular run and later adjustment runs. A final run is never edited. Corrections are new runs. |
| approval_requests to payroll_runs | 1:0..1 | Finalizing payroll requires approval from an authorized user. |
| payroll_runs to payroll_entries | 1:N | One result row per employee per run. |
| employments to payroll_entries | 1:N | Unique per run and employment, so duplicate processing is blocked by the database. |
| payroll_entries to payroll_entry_details | 1:N | Itemized lines copied as a snapshot (code, name, amount at calculation time). |
| payroll_entries to payslips | 1:0..1 | A payslip is generated only from a finalized entry. An employee can read only their own. |

## 7. Audit (Phase 21)

```mermaid
erDiagram
    audit_logs {
        number id PK
        string actor_username
        string action
        string entity_type
        number entity_id
        string old_values
        string new_values
        string ip_address
        timestamp occurred_at
    }
```

`audit_logs` has no foreign keys on purpose (see exceptions below).

## Key business constraints

These rules are enforced by the database, not only by Java code.

| Table | Constraint | Prevents |
| --- | --- | --- |
| employees | unique `employee_number`, unique `nik` | Duplicate employee records |
| employments | function-based unique index on `employee_id` for ACTIVE rows only | Two active employments for one person |
| attendances | unique (`employment_id`, `attendance_date`) | Duplicate check-in |
| employee_schedules | unique (`employment_id`, `work_date`) | Two shifts on one day |
| leave_balances | unique (`employment_id`, `leave_type_id`, `balance_year`) | Two balances for the same leave type and year |
| user_roles, role_permissions | unique pair | Duplicate assignment |
| approval_flow_steps | unique (`approval_flow_id`, `step_order`) | Two steps at the same position |
| payroll_runs | unique (`payroll_period_id`, `run_number`) | Duplicate run numbers |
| payroll_entries | unique (`payroll_run_id`, `employment_id`) | Paying one employee twice in a run |
| payslips | unique `payroll_entry_id` | Two payslips for one result |

Rules the database cannot express (no overlapping assignment dates for one employment, approver authority, leave balance cannot go negative) are enforced in the service layer and covered by tests.

## Migration order

Tables are created in the phase where their business logic is built. A table can only reference tables created in an earlier phase.

| Phase | Tables | Depends on |
| --- | --- | --- |
| 4 | users, roles, permissions, user_roles, role_permissions, refresh_tokens, password_reset_tokens, login_histories | none |
| 5 | companies, branches, divisions, departments, job_levels, positions | none |
| 6 | employees and its four detail tables | users |
| 7 | salary_grades, employments, employment_contracts, employment_assignments, department_managers | employees, companies, branches, departments, positions |
| 8 | work_shifts, employee_schedules, attendances, attendance_corrections | employments, approval_requests (open decision 1) |
| 9 | leave_types, leave_balances, leave_balance_adjustments, leave_requests | employments, approval_requests |
| 10 | overtime_requests, overtime policy | employments, approval_requests |
| 11 | approval_flows, approval_flow_steps, approval_requests, approval_actions, approval_delegations | users, roles |
| 12 | pay_components, employee_compensations, employee_compensation_items | employments, salary_grades |
| 13 | payroll_periods, payroll_runs, payroll_entries, payroll_entry_details | employments, pay_components, approval_requests |
| 14 | tax and BPJS configuration, employee tax profile | designed after official rules are verified |
| 16 | payslips | payroll_entries |
| 21 | audit_logs | none |

## Open decisions

1. **Approval comes after the tables that need it.** Attendance corrections, leave requests and overtime requests reference `approval_requests`, but the roadmap builds the approval engine in Phase 11. Recommended: build Phase 11 before Phase 8. It only depends on users, roles and organization, and the master prompt allows ordering by business dependency. The alternative is to build requests with a plain status first and add `approval_request_id` later, which means rework. Decide when Phase 8 starts.
2. **`salary_grades` is created in Phase 7**, because contracts reference it. Its data is filled in Phase 12.
3. **Tax and BPJS tables are deferred to Phase 14.** Rates must come from official sources and must not be guessed.
4. **Leave balance starts as counters plus adjustments.** Revisit a full ledger table if auditing needs it.

## Documented exceptions to the foreign key rule

- `audit_logs.entity_type` and `entity_id`: no foreign key. The audit trail must outlive the data it describes and must cover every table.
- `created_by` and `updated_by`: text, not a foreign key (see `conventions.md`).
- `login_histories.username`: a text copy, because failed logins may use usernames that do not exist.
  '@
