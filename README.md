# Enterprise HRIS & Payroll Management System

Backend REST API for a Human Resource Information System (HRIS) and Payroll platform,
built as a professional backend engineering portfolio project.

> **Status:** 🚧 In active development — currently at **Phase 1: Project Initialization**.
> This is a learning/portfolio project, not a certified production product.

---

## Tech Stack

| Layer | Technology |
|---|---|
| Language | Java 17 (LTS) |
| Framework | Spring Boot 4.2.0 (Spring Framework 7) |
| Web | Spring Web MVC (REST API, JSON) |
| Persistence | Spring Data JPA, Hibernate ORM 7 |
| Database | Oracle AI Database 26ai Free (container) |
| JDBC Driver | Oracle `ojdbc17` 23.9.0.25.07 |
| Migration | Flyway (with `flyway-database-oracle`) |
| Validation | Jakarta Bean Validation |
| Monitoring | Spring Boot Actuator |
| Build | Maven (via Maven Wrapper) |
| API Testing | Postman |
| Testing | JUnit 5, Mockito, Spring Boot Test |

### Architecture

Modular Monolith + Layered Architecture, organized by business domain
(`auth`, `employee`, `attendance`, `payroll`, `tax`, ...).

### Technical Decisions

- **Spring Boot 4.2 instead of 3.x** — Spring Boot 3.5 (the last 3.x line) reached end of
  open-source support in June 2026. Spring Boot 4.2 still supports Java 17 as its baseline.
- **`ojdbc17` pinned to 23.9.0.25.07** — the driver version managed by Spring Boot 4.2.0
  (23.26.4) sent an empty client identifier (`CID`) to the listener in this environment,
  causing `ORA-12564` / `TNS-01153`. Pinned until a fixed driver version is verified.
- **Hibernate `ddl-auto: validate`** — schema changes are made only through Flyway migrations.
- **UTC timestamps** — all system timestamps are stored in UTC.

---

## Prerequisites

- JDK 17
- Docker Desktop
- Git
- (Optional) DBeaver or Oracle SQL Developer
- (Optional) Postman

Maven does **not** need to be installed — the project uses the Maven Wrapper (`mvnw`).

---

## Database Setup (Oracle in Docker)

**1. Start Oracle AI Database Free**

```bash
docker run -d --name oracle-free -p 1521:1521 \
  -e ORACLE_PWD=<your-sys-password> \
  -v oracle-free-data:/opt/oracle/oradata \
  --restart unless-stopped \
  container-registry.oracle.com/database/free:latest
```

Wait until `docker ps` shows the container as `(healthy)`.

**2. Create the application schema user**

```bash
docker exec -i oracle-free sqlplus -s system/<your-sys-password>@localhost:1521/FREEPDB1 <<'SQL'
CREATE USER hris IDENTIFIED BY "<your-app-password>"
  DEFAULT TABLESPACE users QUOTA UNLIMITED ON users;
GRANT CREATE SESSION, CREATE TABLE, CREATE SEQUENCE, CREATE VIEW,
      CREATE PROCEDURE, CREATE TRIGGER TO hris;
EXIT;
SQL
```

The application connects with a least-privilege schema user, never as `SYSTEM`.

---

## Configuration

Secrets are read from environment variables — never committed to the repository.

| Variable | Required | Default |
|---|---|---|
| `DB_PASSWORD` | ✅ Yes | — |
| `DB_USERNAME` | No | `hris` |
| `DB_URL` | No | `jdbc:oracle:thin:@//localhost:1521/FREEPDB1` |

**Windows (PowerShell)**

```powershell
setx DB_PASSWORD "<your-app-password>"
```

**Linux / macOS**

```bash
export DB_PASSWORD="<your-app-password>"
```

---

## Run the Application

```bash
# Windows
.\mvnw.cmd spring-boot:run

# Linux / macOS
./mvnw spring-boot:run
```

The API starts at `http://localhost:8080`.

## Verify

```bash
curl http://localhost:8080/actuator/health
```

Expected response:

```json
{
  "status": "UP",
  "components": {
    "db": { "status": "UP" },
    "diskSpace": { "status": "UP" },
    "ping": { "status": "UP" }
  }
}
```

Only `health` and `info` actuator endpoints are exposed.

---

## Project Structure

```
src/main/java/com/enterprise/hris
├── HrisPayrollApiApplication.java   # Entry point
├── config/                          # (planned) Application configuration
├── common/                          # (planned) Response, exception, validation, audit
├── security/                        # (planned) JWT, filters, RBAC
└── modules/                         # (planned) Business modules
src/main/resources
├── application.yaml                 # Configuration (no secrets)
└── db/migration/                    # (planned) Flyway migrations V1__*.sql
```

---

## Roadmap

- [x] Phase 0 — Environment setup (JDK 17, Docker, Oracle 26ai Free)
- [ ] Phase 1 — Project initialization *(in progress)*
- [ ] Phase 2 — Database foundation (schema conventions, ERD)
- [ ] Phase 3 — Common backend infrastructure (API response, exception handling)
- [ ] Phase 4 — Authentication & authorization (JWT, refresh token rotation, RBAC)
- [ ] Phase 5–11 — Organization, Employee, Employment, Attendance, Leave, Overtime, Approval
- [ ] Phase 12–17 — Compensation, Payroll, PPh 21 & BPJS, THR, Payslip, Reimbursement & Loan
- [ ] Phase 18–21 — Recruitment, Onboarding/Offboarding, Performance, Audit & Reporting
- [ ] Phase 22–25 — Advanced backend, automated testing, API docs, Docker & CI/CD

---

## Disclaimer

Tax (PPh 21), BPJS, THR, and overtime calculations will be implemented as
effective-dated configuration based on official Indonesian government sources.
This project does not claim legal or regulatory compliance.

## Author

**Bois Yeblo** — Backend Developer (Java / Spring Boot)