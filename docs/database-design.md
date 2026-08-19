# EGO Database Design Specification

This document converts `diagrams/er_diagram.mermaid` and `diagrams/class_diagram.mermaid`
into a concrete PostgreSQL / SQLAlchemy implementation specification. It is an
analysis and planning document only — **no models, tables, or migrations are
created here.**

Source of truth: the two diagrams. Where they agree, that's documented as
fact. Where they disagree or say nothing, that is documented explicitly in
[Section 7](#7-conflicts--missing-information) rather than resolved silently.

> **Note on nullability**: neither diagram marks field-level `NOT NULL`
> explicitly. Primary keys are always `NOT NULL` by definition. Foreign-key
> nullability is derived from the relationship cardinality symbols in the ER
> diagram (see [Section 2](#2-relationships) for the derivation rule). For
> all other plain attributes, the "Nullable" column below is a **recommendation**
> based on the field's evident role in the entity, not a diagrammed fact —
> each one is implicitly unresolved unless stated otherwise.

---

## 1. Entities

### 1.1 USER

**Purpose**: base identity record for every person on the platform (worker or
hiring party). `WORKER` and `HIRING_PARTY` extend it via a shared primary key.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| userId | string | `UUID` | NOT NULL (PK) | See ID strategy, [7.1](#71-id-strategy-uuid-vs-opaque-string) |
| phone | string | `VARCHAR(20)` | Recommend NOT NULL | Likely the login identifier; format/country-code convention undefined — [7.2](#72-phone-format--uniqueness) |
| language | string | `VARCHAR(10)` | Recommend NOT NULL, DEFAULT | e.g. locale code; default value not specified — flagged |
| role | string | `VARCHAR(20)` or enum | Recommend NOT NULL | Discriminates worker/hiring_party; allowed values undefined — [7.3](#73-userrole-enum-values-undefined) |
| kycStatus | string | enum/`VARCHAR` | Recommend NOT NULL, DEFAULT 'pending' | Relationship to per-document `KYC.status` is unclear — [7.4](#74-userkycstatus-vs-kycstatus) |
| createdAt | date | `TIMESTAMPTZ` | NOT NULL, DEFAULT now() | Event timestamp, not a calendar date — see [4](#4-postgresql-design) |
| dob | date | `DATE` | Nullable | Calendar date, no time component needed |

**Primary key**: `userId`
**Foreign keys**: none
**Unique constraints**: `phone` should likely be UNIQUE (login identifier) — not stated in diagram, flagged in [7.2](#72-phone-format--uniqueness)
**Defaults**: none explicitly given in either diagram (recommendations noted above are inferred, not diagrammed)

---

### 1.2 WORKER

**Purpose**: worker-specific profile data, one-to-one extension of `USER`.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| userId | string (PK, FK→USER) | `UUID` | NOT NULL (PK+FK) | Shared primary key with `USER` |
| name | string | `VARCHAR(255)` | Recommend NOT NULL | |
| skills | string (ER) / `List<String>` (class) | `TEXT[]` | Recommend NOT NULL, DEFAULT '{}' | **Type conflict between diagrams** — [7.5](#75-skills--servicelocations-scalar-vs-array) |
| experience | int | `SMALLINT` | Nullable | Years of experience; CHECK `>= 0` |
| expectedWage | float | `NUMERIC(10,2)` | Nullable | Money field — avoid `FLOAT`, see [4](#4-postgresql-design) |
| availability | string | `VARCHAR(30)` or enum | Nullable | Allowed values undefined — [7.3](#73-userrole-enum-values-undefined) bucket |
| rating | float | `NUMERIC(3,2)` | Nullable, DEFAULT 0 | Aggregate rating; likely derived from `RATING` rows — [7.6](#76-derivedaggregate-fields) |
| serviceLocations | string (ER) / `List<String>` (class) | `TEXT[]` | Recommend NOT NULL, DEFAULT '{}' | **Type conflict between diagrams** — [7.5](#75-skills--servicelocations-scalar-vs-array) |
| bankDetails | string | `TEXT` (consider encryption) | Nullable | Sensitive financial data — see [7.7](#77-sensitive-data-bankdetails) |
| portfolioUrl | *(class diagram only)* | `TEXT` | Nullable | **Missing from ER diagram** — [7.8](#78-fields-present-in-only-one-diagram) |
| verifiedBadge | boolean | `BOOLEAN` | NOT NULL, DEFAULT false | |
| profileImageUrl | *(neither diagram)* | `VARCHAR(2048)` | Nullable | Firebase Storage download URL, not the image itself — added Task 20 on explicit product instruction; absent from BOTH diagrams (a step further than `portfolioUrl`, above). See docs/storage-architecture.md. |

**Primary key**: `userId` (shared with `USER`)
**Foreign keys**: `userId` → `USER.userId`
**Unique constraints**: none beyond PK

---

### 1.3 HIRING_PARTY

**Purpose**: hiring-party-specific profile data, one-to-one extension of `USER`.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| userId | string (PK, FK→USER) | `UUID` | NOT NULL (PK+FK) | Shared primary key with `USER` |
| accountType | string | `VARCHAR(20)` or enum | Recommend NOT NULL | e.g. individual/business — values undefined — [7.3](#73-userrole-enum-values-undefined) bucket |
| businessName | string | `VARCHAR(255)` | Nullable | Likely only for business accounts |
| address | string | `TEXT` | Nullable | Free text; no structured lat/lng in either diagram — [4](#4-postgresql-design) |
| rating | float | `NUMERIC(3,2)` | Nullable, DEFAULT 0 | Derived from `RATING` — [7.6](#76-derivedaggregate-fields) |
| verificationLevel | string | `VARCHAR(20)` or enum | Nullable | Values undefined |
| verifiedBadge | boolean | `BOOLEAN` | NOT NULL, DEFAULT false | |
| profileImageUrl | *(neither diagram)* | `VARCHAR(2048)` | Nullable | Firebase Storage download URL (business logo/profile image) — same rationale as `WORKER.profileImageUrl` above, added Task 20. See docs/storage-architecture.md. |

**Primary key**: `userId` (shared with `USER`)
**Foreign keys**: `userId` → `USER.userId`
**Unique constraints**: none beyond PK

---

### 1.4 JOB_CATEGORY

**Purpose**: lookup/reference table for job categories.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| categoryId | string | `UUID` | NOT NULL (PK) | |
| name | string | `VARCHAR(100)` | NOT NULL | Recommend UNIQUE — category names shouldn't duplicate, not stated in diagram |
| customFields | *(class diagram only)* `Map<String,String>` | `JSONB` | Nullable | **Missing from ER diagram** — [7.8](#78-fields-present-in-only-one-diagram) |

**Primary key**: `categoryId`
**Foreign keys**: none
**Unique constraints**: `name` recommended UNIQUE (not diagrammed, flagged)

---

### 1.5 JOB

**Purpose**: a job posting created by a hiring party.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| jobId | string | `UUID` | NOT NULL (PK) | |
| hiringPartyId | string (FK) | `UUID` | NOT NULL | Derived from `HIRING_PARTY ||--o{ JOB` — [2](#2-relationships) |
| categoryId | string (FK) | `UUID` | NOT NULL | Derived from `JOB }o--|| JOB_CATEGORY` — [2](#2-relationships) |
| title | string | `VARCHAR(255)` | Recommend NOT NULL | |
| description | string | `TEXT` | Recommend NOT NULL | |
| budget | float | `NUMERIC(10,2)` | Recommend NOT NULL | Money field — avoid `FLOAT`; currency unit unspecified — [7.9](#79-currency-not-specified) |
| duration | string | `VARCHAR(100)` | Nullable | Free text per both diagrams (e.g. "2 weeks"), not a structured interval |
| status | string | enum/`VARCHAR` | Recommend NOT NULL, DEFAULT | Allowed values undefined — [7.3](#73-userrole-enum-values-undefined) bucket |
| location | string | `TEXT` | Recommend NOT NULL | Free text; no lat/lng fields in either diagram — [4](#4-postgresql-design) |
| images | *(class diagram only)* `List<String>` | `TEXT[]` | Nullable | **Missing from ER diagram** — [7.8](#78-fields-present-in-only-one-diagram) |
| videos | *(class diagram only)* `List<String>` | `TEXT[]` | Nullable | **Missing from ER diagram** — [7.8](#78-fields-present-in-only-one-diagram) |
| createdAt | date | `TIMESTAMPTZ` | NOT NULL, DEFAULT now() | |

**Primary key**: `jobId`
**Foreign keys**: `hiringPartyId` → `HIRING_PARTY.userId`; `categoryId` → `JOB_CATEGORY.categoryId`
**Unique constraints**: none

---

### 1.6 JOB_MATCH

**Purpose**: records a candidate match between a job and a worker (e.g. a
matching-algorithm suggestion), with a score and a status.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| matchId | string | `UUID` | NOT NULL (PK) | |
| jobId | string (FK) | `UUID` | NOT NULL | Derived from `JOB ||--o{ JOB_MATCH` |
| workerId | string (FK) | `UUID` | NOT NULL | Derived from `WORKER ||--o{ JOB_MATCH` |
| matchScore | float | `NUMERIC` | Nullable | Scale (0–1? 0–100?) undefined — [7.10](#710-score-ranges-undefined) |
| status | string | enum/`VARCHAR` | Recommend NOT NULL, DEFAULT | Values undefined — [7.3](#73-userrole-enum-values-undefined) bucket |

**Primary key**: `matchId`
**Foreign keys**: `jobId` → `JOB.jobId`; `workerId` → `WORKER.userId`
**Unique constraints**: possibly `(jobId, workerId)` if only one match record per pair is intended — **not stated by either diagram**, flagged in [7.11](#711-job_match-and-connection-uniqueness-per-pair)

---

### 1.7 MESSAGE

**Purpose**: a message sent between two users in the context of a job.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| messageId | string | `UUID` | NOT NULL (PK) | |
| jobId | string (FK) | `UUID` | NOT NULL | Derived from `JOB ||--o{ MESSAGE` |
| senderId | string (FK) | `UUID` | NOT NULL | Derived from `USER ||--o{ MESSAGE : sends` |
| receiverId | string (FK) | `UUID` | Recommend NOT NULL | **FK exists in attributes but no relationship line is drawn for it** — [7.12](#712-undrawn-fk-relationships) |
| content | string | `TEXT` | NOT NULL | |
| attachments | *(class diagram only)* `List<String>` | `TEXT[]` | Nullable | **Missing from ER diagram** — [7.8](#78-fields-present-in-only-one-diagram) |
| timestamp | date | `TIMESTAMPTZ` | NOT NULL, DEFAULT now() | |

**Primary key**: `messageId`
**Foreign keys**: `jobId` → `JOB.jobId`; `senderId` → `USER.userId`; `receiverId` → `USER.userId`
**Unique constraints**: none

---

### 1.8 PAYMENT

**Purpose**: escrow/payment record for a job. Mandatory one-to-one with `JOB`.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| paymentId | string | `UUID` | NOT NULL (PK) | |
| jobId | string (FK) | `UUID` | NOT NULL, UNIQUE | Derived from `JOB ||--|| PAYMENT` (mandatory 1:1) — [2](#2-relationships) |
| amount | float | `NUMERIC(10,2)` | NOT NULL | Money field — avoid `FLOAT`; currency unspecified — [7.9](#79-currency-not-specified) |
| platformFee | float | `NUMERIC(10,2)` | Nullable | Money field |
| escrowStatus | string | enum/`VARCHAR` | Recommend NOT NULL, DEFAULT | Values undefined |
| status | string | enum/`VARCHAR` | Recommend NOT NULL, DEFAULT | Values undefined; relationship to `escrowStatus` unclear — [7.13](#713-payment-escrowstatus-vs-status) |
| releaseDate | date | `TIMESTAMPTZ` | Nullable | Event timestamp |
| paymentMethod | *(class diagram only)* | `VARCHAR(30)` | Nullable | **Missing from ER diagram** — [7.8](#78-fields-present-in-only-one-diagram) |

**Primary key**: `paymentId`
**Foreign keys**: `jobId` → `JOB.jobId`
**Unique constraints**: `jobId` UNIQUE (enforces 1:1 with `JOB`)

---

### 1.9 WITHDRAWAL

**Purpose**: a worker's request to withdraw earnings.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| withdrawalId | string | `UUID` | NOT NULL (PK) | |
| workerId | string (FK) | `UUID` | NOT NULL | Derived from `WORKER ||--o{ WITHDRAWAL` |
| amount | float | `NUMERIC(10,2)` | NOT NULL | Money field; CHECK `> 0` recommended |
| status | string | enum/`VARCHAR` | Recommend NOT NULL, DEFAULT | Values undefined |
| requestedAt | date | `TIMESTAMPTZ` | NOT NULL, DEFAULT now() | |
| type | *(class diagram only)* | `VARCHAR(30)` | Nullable | **Missing from ER diagram** — [7.8](#78-fields-present-in-only-one-diagram) |

**Primary key**: `withdrawalId`
**Foreign keys**: `workerId` → `WORKER.userId`
**Unique constraints**: none

---

### 1.10 RATING

**Purpose**: a rating/review left by one user for another, in the context of a job.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| ratingId | string | `UUID` | NOT NULL (PK) | |
| jobId | string (FK) | `UUID` | NOT NULL | Derived from `JOB ||--o{ RATING` |
| fromUserId | string (FK) | `UUID` | Recommend NOT NULL | **FK exists in attributes but no relationship line is drawn for it** — [7.12](#712-undrawn-fk-relationships) |
| toUserId | string (FK) | `UUID` | Recommend NOT NULL | **FK exists in attributes but no relationship line is drawn for it** — [7.12](#712-undrawn-fk-relationships) |
| score | int | `SMALLINT` | NOT NULL | CHECK range undefined (commonly 1–5) — [7.10](#710-score-ranges-undefined) |
| comment | string | `TEXT` | Nullable | |
| createdAt | *(class diagram only)* | `TIMESTAMPTZ` | Nullable, DEFAULT now() | **Missing from ER diagram** — [7.8](#78-fields-present-in-only-one-diagram) |

**Primary key**: `ratingId`
**Foreign keys**: `jobId` → `JOB.jobId`; `fromUserId` → `USER.userId`; `toUserId` → `USER.userId`
**Unique constraints**: possibly `(jobId, fromUserId, toUserId)` to prevent duplicate ratings for the same job direction — **not stated by either diagram**, flagged in [7.11](#711-job_match-and-connection-uniqueness-per-pair)

---

### 1.11 KYC

**Purpose**: an individual KYC document submission for a user. One user can
have many.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| kycId | string | `UUID` | NOT NULL (PK) | |
| userId | string (FK) | `UUID` | NOT NULL | Derived from `USER ||--o{ KYC` |
| documentType | string | `VARCHAR(50)` or enum | Recommend NOT NULL | Values undefined |
| status | string | enum/`VARCHAR` | Recommend NOT NULL, DEFAULT 'pending' | Values undefined; relationship to `USER.kycStatus` unclear — [7.4](#74-userkycstatus-vs-kycstatus) |
| documentNumber | *(class diagram only)* | `VARCHAR(100)` (consider encryption) | Nullable | **Missing from ER diagram**; sensitive PII — [7.8](#78-fields-present-in-only-one-diagram) |
| verifiedAt | *(class diagram only)* | `TIMESTAMPTZ` | Nullable | **Missing from ER diagram** |

**Primary key**: `kycId`
**Foreign keys**: `userId` → `USER.userId`
**Unique constraints**: none stated; possibly `(userId, documentType)` if one submission per document type is intended — flagged in [7.11](#711-job_match-and-connection-uniqueness-per-pair)

---

### 1.12 COMPLETION_VERIFICATION

**Purpose**: records how a job's completion was verified (e.g. QR/OTP,
dual confirmation). Mandatory one-to-one with `JOB`.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| verificationId | string | `UUID` | NOT NULL (PK) | |
| jobId | string (FK) | `UUID` | NOT NULL, UNIQUE | Derived from `JOB ||--|| COMPLETION_VERIFICATION` (mandatory 1:1) |
| method | string | `VARCHAR(20)` or enum | Recommend NOT NULL | Values undefined |
| qrCode | string | `TEXT` | Nullable | Presumably populated only when `method` = QR |
| workerConfirmed | boolean | `BOOLEAN` | NOT NULL, DEFAULT false | |
| hiringPartyConfirmed | boolean | `BOOLEAN` | NOT NULL, DEFAULT false | |
| otpCode | *(class diagram only)* | `VARCHAR(10)` | Nullable | **Missing from ER diagram**; presumably populated only when `method` = OTP |
| verifiedAt | *(class diagram only)* | `TIMESTAMPTZ` | Nullable | **Missing from ER diagram** |

**Primary key**: `verificationId`
**Foreign keys**: `jobId` → `JOB.jobId`
**Unique constraints**: `jobId` UNIQUE (enforces 1:1 with `JOB`)

---

### 1.13 CONNECTION

**Purpose**: junction entity resolving the many-to-many relationship between
`WORKER` and `HIRING_PARTY`, tracking their repeat-work history.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| connectionId | string | `UUID` | NOT NULL (PK) | |
| workerId | string (FK) | `UUID` | NOT NULL | Junction FK — always mandatory regardless of M:N cardinality symbols |
| hiringPartyId | string (FK) | `UUID` | NOT NULL | Junction FK |
| jobsCompleted | int | `INTEGER` | NOT NULL, DEFAULT 0 | CHECK `>= 0` recommended |
| lastHiredDate | *(class diagram only)* | `TIMESTAMPTZ` | Nullable | **Missing from ER diagram** |

**Primary key**: `connectionId`
**Foreign keys**: `workerId` → `WORKER.userId`; `hiringPartyId` → `HIRING_PARTY.userId`
**Unique constraints**: `(workerId, hiringPartyId)` recommended — a connection is conceptually one record per pair; **not explicitly stated**, flagged in [7.11](#711-job_match-and-connection-uniqueness-per-pair)

---

### 1.14 NOTIFICATION

**Purpose**: a notification sent to a user.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| notificationId | string | `UUID` | NOT NULL (PK) | |
| userId | string (FK) | `UUID` | NOT NULL | Derived from `USER ||--o{ NOTIFICATION` |
| type | string | `VARCHAR(50)` or enum | Recommend NOT NULL | Values undefined |
| isRead | boolean | `BOOLEAN` | NOT NULL, DEFAULT false | |
| message | *(class diagram only)* | `TEXT` | Nullable | **Missing from ER diagram** — the notification body text |
| createdAt | *(class diagram only)* | `TIMESTAMPTZ` | Nullable, DEFAULT now() | **Missing from ER diagram** |

**Primary key**: `notificationId`
**Foreign keys**: `userId` → `USER.userId`
**Unique constraints**: none

---

### 1.15 DISPUTE

**Purpose**: a dispute raised about a job.

| Attribute | Type (diagram) | PostgreSQL type | Nullable | Notes |
|---|---|---|---|---|
| disputeId | string | `UUID` | NOT NULL (PK) | |
| jobId | string (FK) | `UUID` | **Nullable per literal diagram notation** | `JOB \|o--o\| DISPUTE` is optional on both sides — see [7.14](#714-disputejobid-nullability-is-counter-intuitive) |
| raisedBy | string (FK) | `UUID` | Recommend NOT NULL | **FK exists in attributes but no relationship line is drawn for it** — [7.12](#712-undrawn-fk-relationships) |
| status | string | enum/`VARCHAR` | Recommend NOT NULL, DEFAULT 'open' | Values undefined |
| reason | *(class diagram only)* | `TEXT` | Nullable | **Missing from ER diagram** |
| resolution | *(class diagram only)* | `TEXT` | Nullable | **Missing from ER diagram** |

**Primary key**: `disputeId`
**Foreign keys**: `jobId` → `JOB.jobId`; `raisedBy` → `USER.userId`
**Unique constraints**: none

---

## 2. Relationships

Cardinality is read directly from the ER diagram's crow's-foot notation.
Derivation rule used throughout: in `A <sym1>--<sym2> B`, the symbol next to
the **referenced/"one" entity** determines whether the other table's foreign
key is mandatory. `||` (exactly one) next to the parent → child FK is
`NOT NULL`. `|o` (zero-or-one) next to the parent → child FK is nullable.

| # | Entity A | Entity B | Type | Cardinality | FK implementation | SQLAlchemy relationship |
|---|---|---|---|---|---|---|
| 1 | USER | WORKER | One-to-zero-or-one | 1 : 0..1 | `WORKER.userId` PK+FK → `USER.userId`, NOT NULL | `User.worker` / `Worker.user`, `uselist=False` both sides (shared-PK one-to-one) |
| 2 | USER | HIRING_PARTY | One-to-zero-or-one | 1 : 0..1 | `HIRING_PARTY.userId` PK+FK → `USER.userId`, NOT NULL | `User.hiring_party` / `HiringParty.user`, `uselist=False` |
| 3 | USER | KYC | One-to-many | 1 : 0..N | `KYC.userId` NOT NULL → `USER.userId` | `User.kyc_records` (list) / `KYC.user` |
| 4 | USER | NOTIFICATION | One-to-many | 1 : 0..N | `NOTIFICATION.userId` NOT NULL → `USER.userId` | `User.notifications` (list) / `Notification.user` |
| 5 | USER | MESSAGE (sender) | One-to-many | 1 : 0..N | `MESSAGE.senderId` NOT NULL → `USER.userId` | `User.sent_messages` / `Message.sender`, needs `foreign_keys=` (two FKs to USER on MESSAGE) |
| 6 | HIRING_PARTY | JOB | One-to-many | 1 : 0..N | `JOB.hiringPartyId` NOT NULL → `HIRING_PARTY.userId` | `HiringParty.jobs` (list) / `Job.hiring_party` |
| 7 | JOB | JOB_CATEGORY | Many-to-one | 0..N : 1 | `JOB.categoryId` NOT NULL → `JOB_CATEGORY.categoryId` | `Job.category` / `JobCategory.jobs` (list) |
| 8 | JOB | JOB_MATCH | One-to-many | 1 : 0..N | `JOB_MATCH.jobId` NOT NULL → `JOB.jobId` | `Job.matches` (list) / `JobMatch.job` |
| 9 | WORKER | JOB_MATCH | One-to-many | 1 : 0..N | `JOB_MATCH.workerId` NOT NULL → `WORKER.userId` | `Worker.matches` (list) / `JobMatch.worker` |
| 10 | JOB | MESSAGE | One-to-many | 1 : 0..N | `MESSAGE.jobId` NOT NULL → `JOB.jobId` | `Job.messages` (list) / `Message.job` |
| 11 | JOB | PAYMENT | One-to-one (mandatory) | 1 : 1 | `PAYMENT.jobId` NOT NULL, UNIQUE → `JOB.jobId` | `Job.payment` / `Payment.job`, `uselist=False`. Note: DB constraints enforce "at most one payment per job", not "job must have exactly one" — see [7.15](#715-mandatory-11-is-only-partially-enforceable) |
| 12 | JOB | COMPLETION_VERIFICATION | One-to-one (mandatory) | 1 : 1 | `COMPLETION_VERIFICATION.jobId` NOT NULL, UNIQUE → `JOB.jobId` | `Job.completion_verification` / `CompletionVerification.job`, `uselist=False`; same caveat as #11 |
| 13 | JOB | RATING | One-to-many | 1 : 0..N | `RATING.jobId` NOT NULL → `JOB.jobId` | `Job.ratings` (list) / `Rating.job` |
| 14 | JOB | DISPUTE | One-to-zero-or-one (both sides optional) | 0..1 : 0..1 | `DISPUTE.jobId` → `JOB.jobId`, nullability per [7.14](#714-disputejobid-nullability-is-counter-intuitive) | `Job.dispute` / `Dispute.job`, `uselist=False` |
| 15 | WORKER | WITHDRAWAL | One-to-many | 1 : 0..N | `WITHDRAWAL.workerId` NOT NULL → `WORKER.userId` | `Worker.withdrawals` (list) / `Withdrawal.worker` |
| 16 | WORKER | HIRING_PARTY | Many-to-many (via CONNECTION) | 0..N : 0..N | `CONNECTION.workerId` NOT NULL → `WORKER.userId`; `CONNECTION.hiringPartyId` NOT NULL → `HIRING_PARTY.userId` | Association-object pattern (not plain `secondary=`) because `CONNECTION` carries its own attributes (`jobsCompleted`, `lastHiredDate`). `Worker.connections` / `HiringParty.connections` (list of `Connection`), plus `Connection.worker` / `Connection.hiring_party` |

### Additional FK relationships implied by attributes but not drawn as explicit lines

These foreign-key columns exist in the ER diagram's entity attribute lists,
but the diagram's relationship section does not draw a separate crow's-foot
line for them (each of these entities already has one drawn relationship to
a different target, and these are the "second" FK to the same target table).
Documented here rather than silently added, per [7.12](#712-undrawn-fk-relationships).

| # | Entity A | Entity B | Type | FK implementation | SQLAlchemy relationship |
|---|---|---|---|---|---|
| 17 | USER | MESSAGE (receiver) | One-to-many | `MESSAGE.receiverId` → `USER.userId` | `User.received_messages` / `Message.receiver`, needs `foreign_keys=` |
| 18 | USER | RATING (fromUserId) | One-to-many | `RATING.fromUserId` → `USER.userId` | `User.ratings_given` / `Rating.from_user`, needs `foreign_keys=` |
| 19 | USER | RATING (toUserId) | One-to-many | `RATING.toUserId` → `USER.userId` | `User.ratings_received` / `Rating.to_user`, needs `foreign_keys=` |
| 20 | USER | DISPUTE (raisedBy) | One-to-many | `DISPUTE.raisedBy` → `USER.userId` | `User.disputes_raised` / `Dispute.raised_by_user` |

**SQLAlchemy implementation note**: `MESSAGE` and `RATING` each have two
foreign keys pointing at `USER`. SQLAlchemy cannot infer which FK a
`relationship()` should use automatically in that situation — each of these
relationships must pass an explicit `foreign_keys=[...]` argument.

---

## 3. Class Diagram Mapping

| Class | → DB entity/model | Important attributes | Relationships | Notes |
|---|---|---|---|---|
| `User` | `USER` table | userId, phone, language, role, kycStatus, dob | 1:0..1 Worker/HiringParty, 1:N KYC/Notification/Message | Methods `register()`, `login()`, `updateProfile()` are **service-layer behavior**, not columns |
| `Worker` | `WORKER` table | name, skills, expectedWage, rating, verifiedBadge | 1:1 User, 1:N JobMatch/Withdrawal, M:N HiringParty | Methods `createProfile()`, `acceptJob()`, `declineJob()`, `markJobComplete()`, `withdrawEarnings()` are **service-layer behavior** |
| `HiringParty` | `HIRING_PARTY` table | accountType, businessName, rating, verifiedBadge | 1:1 User, 1:N Job, M:N Worker | Methods `createProfile()`, `postJob()`, `confirmCompletion()` are **service-layer behavior** |
| `Job` | `JOB` table | title, budget, status, location | N:1 HiringParty/JobCategory, 1:N JobMatch/Message/Rating, 1:1 Payment/CompletionVerification, 0..1:0..1 Dispute | Methods `postJob()`, `updateStatus()` are **service-layer behavior** |
| `JobCategory` | `JOB_CATEGORY` table | categoryId, name | 1:N Job | `customFields` is class-diagram-only — [7.8](#78-fields-present-in-only-one-diagram) |
| `JobMatch` | `JOB_MATCH` table | matchScore, status | N:1 Job, N:1 Worker | Pure data class; association entity between Job and Worker |
| `Message` | `MESSAGE` table | content, timestamp | N:1 Job, N:1 User (sender), N:1 User (receiver) | `sendMessage()` is **service-layer behavior** |
| `Payment` | `PAYMENT` table | amount, platformFee, escrowStatus, status | 1:1 Job | `releasePayment()` is **service-layer behavior** |
| `Withdrawal` | `WITHDRAWAL` table | amount, status, requestedAt | N:1 Worker | Pure data class |
| `Rating` | `RATING` table | score, comment | N:1 Job, N:1 User (from), N:1 User (to) | Pure data class |
| `KYC` | `KYC` table | documentType, status | N:1 User | Pure data class |
| `CompletionVerification` | `COMPLETION_VERIFICATION` table | method, qrCode/otpCode, workerConfirmed, hiringPartyConfirmed | 1:1 Job | Pure data class |
| `Connection` | `CONNECTION` table | jobsCompleted, lastHiredDate | N:1 Worker, N:1 HiringParty | Association entity resolving the Worker↔HiringParty M:N |
| `Notification` | `NOTIFICATION` table | type, message, isRead | N:1 User | Pure data class |
| `Dispute` | `DISPUTE` table | reason, status, resolution | 0..1:0..1 Job, N:1 User (raisedBy, undrawn) | Pure data class |
| `Admin` | **No corresponding ER entity** | adminId | → User (manages), → Dispute (resolves), → JobCategory (manages) | **Application/business-actor class with no database backing in the ER diagram at all.** Whether this needs its own table, or is just `USER.role = 'admin'`, is unresolved — [7.16](#716-admin-has-no-er-representation) |

**Classes that are purely application/business-logic, not database entities**:
none of the listed classes are *purely* logic-only — every class except
`Admin` maps to an ER entity. However, **the methods attached to every
class** (`register()`, `postJob()`, `acceptJob()`, `releasePayment()`,
`verifyKYC()`, `manageDispute()`, `suspendAccount()`, `monitorTransactions()`,
`manageCategories()`, etc.) represent service-layer/business-logic behavior
and must **not** be modeled as table columns — they belong in the `services/`
layer per the existing backend structure, operating on the ORM models
documented here.

---

## 4. PostgreSQL Design

| Category | Fields | Recommended type | Rationale |
|---|---|---|---|
| IDs (all PKs/FKs) | `userId`, `jobId`, `matchId`, etc. | `UUID` | Diagrams say `string` with no further detail. UUID is the practical default for a Supabase-backed, mobile-client system (client-generatable, no auto-increment coordination needed) — but this is a recommendation, not a diagrammed fact. See [7.1](#71-id-strategy-uuid-vs-opaque-string) |
| Short strings | `name`, `title`, `documentType`, `type`, category `name` | `VARCHAR(n)` with a reasonable length cap | Bounded, indexable |
| Long/free text | `description`, `content`, `comment`, `address`, `bankDetails`, `reason`, `resolution` | `TEXT` | Unbounded length, no meaningful cap given in diagrams |
| Integers (counts) | `experience`, `jobsCompleted` | `SMALLINT` / `INTEGER` | No decimals; bounded ranges |
| Integers (score) | `RATING.score` | `SMALLINT` with `CHECK` | Small bounded range (commonly 1–5), exact bounds undefined — [7.10](#710-score-ranges-undefined) |
| Decimals/money | `budget`, `expectedWage`, `amount`, `platformFee` | `NUMERIC(10,2)` | Diagrams say `float`, but `FLOAT`/`DOUBLE` introduce binary rounding error unacceptable for money. `NUMERIC` is exact. Currency unit is unspecified — [7.9](#79-currency-not-specified) |
| Decimals/scores | `rating` (Worker/HiringParty), `matchScore` | `NUMERIC(3,2)` (rating) / `NUMERIC` (matchScore, scale TBD) | Same rounding concern as money, though lower stakes; exact scale undefined — [7.10](#710-score-ranges-undefined) |
| Timestamps (event) | `createdAt`, `timestamp`, `requestedAt`, `releaseDate`, `verifiedAt`, `lastHiredDate` | `TIMESTAMPTZ` | Diagrams say generic `date`; these are point-in-time events, so timezone-aware timestamp is correct, not a calendar date |
| Date (calendar) | `dob` | `DATE` | Date of birth has no time-of-day component |
| Boolean | `verifiedBadge`, `isRead`, `workerConfirmed`, `hiringPartyConfirmed` | `BOOLEAN` | Direct mapping |
| Coordinates/location | `WORKER.serviceLocations`, `HIRING_PARTY.address`, `JOB.location` | `TEXT` / `TEXT[]` | **Neither diagram defines a latitude/longitude or PostGIS geography field anywhere.** Location data is modeled as free text (or an array of text for `serviceLocations`, per the class-diagram/ER type conflict in [7.5](#75-skills--servicelocations-scalar-vs-array)). Not inventing geospatial columns since nothing in either diagram calls for them. |
| Enums/status fields | `role`, `kycStatus`, `availability`, `accountType`, `verificationLevel`, `JOB.status`, `JOB_MATCH.status`, `PAYMENT.escrowStatus`/`status`, `WITHDRAWAL.status`, `KYC.status`, `COMPLETION_VERIFICATION.method`, `NOTIFICATION.type`, `DISPUTE.status` | Postgres `ENUM` type (once values are known) or `VARCHAR` + `CHECK` in the meantime | **Neither diagram enumerates the actual allowed values for any of these fields.** This is the single largest gap in the spec — see [7.3](#73-userrole-enum-values-undefined) |
| Arrays | `skills`, `serviceLocations`, `images`, `videos`, `attachments` | `TEXT[]` (or a normalized child table if these need independent querying/indexing later) | Class diagram types these as `List<String>` |
| Semi-structured | `JobCategory.customFields` | `JSONB` | Class-diagram-only field described as `Map<String,String>` |

---

## 5. Constraints

**Primary keys** — one per entity, on its `*Id` column (see [Section 1](#1-entities) per entity). `WORKER.userId` and `HIRING_PARTY.userId` are PKs that are simultaneously FKs to `USER.userId` (shared-PK inheritance pattern).

**Foreign keys** — all 20 relationships listed in [Section 2](#2-relationships), each with an `ON DELETE` policy to be decided (not specified by either diagram — recommend `RESTRICT`/`NO ACTION` as the safe default for financial/audit-relevant tables like `PAYMENT`, `WITHDRAWAL`, `RATING`, `DISPUTE`, and consider `CASCADE` only for clearly dependent, non-financial child data such as `NOTIFICATION`; this choice is unresolved and needs confirmation, not asserted here).

**NOT NULL** — derived per-field in [Section 1](#1-entities)/[Section 2](#2-relationships); FK nullability follows the cardinality-derivation rule at the top of Section 2.

**UNIQUE**:
- `PAYMENT.jobId` — enforces the diagrammed 1:1 with `JOB`.
- `COMPLETION_VERIFICATION.jobId` — enforces the diagrammed 1:1 with `JOB`.
- `USER.phone` — recommended (likely login identifier) but not stated in either diagram — flagged in [7.2](#72-phone-format--uniqueness).
- `JOB_CATEGORY.name` — recommended (category names shouldn't collide) but not stated.
- `CONNECTION(workerId, hiringPartyId)` — recommended, not stated — [7.11](#711-job_match-and-connection-uniqueness-per-pair).
- `JOB_MATCH(jobId, workerId)` — possibly recommended, not stated — [7.11](#711-job_match-and-connection-uniqueness-per-pair).

**CHECK constraints** (where clearly justified by the data's evident meaning, all flagged since exact bounds are never diagrammed):
- `WORKER.experience >= 0`
- `CONNECTION.jobsCompleted >= 0`
- `WITHDRAWAL.amount > 0`
- `PAYMENT.amount >= 0`, `PAYMENT.platformFee >= 0`
- `RATING.score` within a valid range (commonly 1–5; exact bounds undefined — [7.10](#710-score-ranges-undefined))
- `WORKER.rating` / `HIRING_PARTY.rating` within a valid range (commonly 0–5; exact bounds undefined)

---

## 6. Indexes

| Index | Why |
|---|---|
| `JOB(hiringPartyId)` | Every hiring party's job list is a core, frequent query (`HiringParty → Jobs` in both diagrams) |
| `JOB(categoryId)` | Browsing/filtering jobs by category is an evident use case given `JOB_CATEGORY` exists as a lookup table |
| `JOB(status)` | Job status filtering (e.g. "open jobs") is a near-certain query pattern given a `status` field exists; becomes more precise once enum values are confirmed — [7.3](#73-userrole-enum-values-undefined) |
| `JOB_MATCH(jobId)`, `JOB_MATCH(workerId)` | Both directions of the Job↔Worker match relationship are queried independently ("matches for this job" and "matches for this worker") |
| `MESSAGE(jobId)` | Fetching a job's message thread is the primary access pattern for `Job ||--o{ Message` |
| `MESSAGE(senderId)`, `MESSAGE(receiverId)` | Fetching a user's sent/received messages independent of job context |
| `WITHDRAWAL(workerId)` | A worker's withdrawal history is a direct 1:N lookup |
| `RATING(jobId)` | Fetching all ratings for a job |
| `RATING(toUserId)` | Computing/displaying a user's received ratings (feeds the `rating` aggregate on Worker/HiringParty — [7.6](#76-derivedaggregate-fields)) |
| `KYC(userId)` | A user's KYC document history is a direct 1:N lookup |
| `NOTIFICATION(userId, isRead)` | Composite — the dominant notification query is "unread notifications for this user" |
| `CONNECTION(workerId)`, `CONNECTION(hiringPartyId)` | Both directions of the Worker↔HiringParty relationship history are queried independently |
| `DISPUTE(jobId)` | Looking up a job's dispute (0..1:0..1 relationship) |
| `WORKER(rating)`, `HIRING_PARTY(rating)` | Only worth adding once sort/filter-by-rating is a confirmed query pattern — not certain from the diagrams alone, listed here as a candidate rather than a firm recommendation |

All FK columns not listed above are still indexed implicitly by virtue of
the FK/UNIQUE constraints that create them (e.g. `PAYMENT.jobId`,
`COMPLETION_VERIFICATION.jobId`); no separate index is needed for those.

---

## 7. Conflicts / Missing Information

### 7.1 ID strategy: UUID vs. opaque string

CONFLICT: Neither — this is a **missing information** item, not a
disagreement between the diagrams (both just say `string` for every ID).
POSSIBLE INTERPRETATIONS: (a) UUID, generated client- or server-side; (b) a
custom prefixed string scheme (e.g. `usr_xxx`); (c) an opaque string from an
external identity provider.
DECISION REQUIRED: confirm UUID is acceptable before modeling primary keys.

### 7.2 Phone format & uniqueness

Neither diagram states whether `USER.phone` is unique, what format
(E.164?) is expected, or whether it's the login identifier.
DECISION REQUIRED: confirm phone's role (likely login identifier given no
email field exists anywhere) and whether it should be UNIQUE + NOT NULL.

### 7.3 USER.role Enum Values Undefined

CONFLICT: none between diagrams — this is **missing information** shared by
every "status"-shaped field: `USER.role`, `USER.kycStatus`, `WORKER.availability`,
`HIRING_PARTY.accountType`, `HIRING_PARTY.verificationLevel`, `JOB.status`,
`JOB_MATCH.status`, `PAYMENT.escrowStatus`, `PAYMENT.status`,
`WITHDRAWAL.status`, `KYC.status`, `COMPLETION_VERIFICATION.method`,
`NOTIFICATION.type`, `DISPUTE.status`.
POSSIBLE INTERPRETATIONS: each could be implemented as a Postgres `ENUM`
(fixed value set) or a plain `VARCHAR` with a `CHECK` (easier to extend
later without a migration).
DECISION REQUIRED: the actual allowed values for each field must be defined
before implementation — none are invented in this document.

### 7.4 `USER.kycStatus` vs. `KYC.status`

CONFLICT: `USER` has its own `kycStatus` field, and `USER ||--o{ KYC` means
a user can have *many* `KYC` records, each with its own `status`.
POSSIBLE INTERPRETATIONS: (a) `USER.kycStatus` is a denormalized/cached
summary of the user's overall KYC state, recomputed whenever a `KYC` record
changes; (b) the two are independently maintained and could disagree.
DECISION REQUIRED: clarify whether `USER.kycStatus` is derived or
independently writable.

### 7.5 `skills` / `serviceLocations`: scalar vs. array

CONFLICT: the ER diagram types `WORKER.skills` and `WORKER.serviceLocations`
as plain `string`. The class diagram types both as `List<String>`.
POSSIBLE INTERPRETATIONS: (a) ER diagram is just being loose with type
notation and array was always intended (class diagram is more precise on
this point); (b) ER diagram is authoritative and these are genuinely
single delimited strings (e.g. comma-separated).
DECISION REQUIRED: this document recommends `TEXT[]` (following the class
diagram), but that is a judgment call, not a resolved fact — confirm before
implementation.

### 7.6 Derived/aggregate fields

`WORKER.rating` and `HIRING_PARTY.rating` are plain float attributes on
those entities, while a separate `RATING` entity/table also exists with
individual score records tied to jobs.
POSSIBLE INTERPRETATIONS: (a) the aggregate `rating` field is a cached
average, recomputed on write or by a scheduled job; (b) it's independently
set by some other process.
DECISION REQUIRED: confirm whether `rating` is derived (and how/when it's
recomputed) — this affects whether it needs to be a real column at all vs.
a computed view/query.

### 7.7 Sensitive data: `bankDetails`

`WORKER.bankDetails` is typed as plain `string` in both diagrams, with no
guidance on structure or protection.
DECISION REQUIRED: confirm whether this should be structured (account
number, IFSC/routing code, etc. as separate fields) and whether
column-level encryption or a separate restricted-access table is required
given its sensitivity. Not resolved here — no fields invented.

### 7.8 Fields present in only one diagram

The class diagram includes several fields absent from the ER diagram:
`Worker.portfolioUrl`; `Job.images`, `Job.videos`; `Payment.paymentMethod`;
`Withdrawal.type`; `Rating.createdAt`; `KYC.documentNumber`, `KYC.verifiedAt`;
`CompletionVerification.otpCode`, `CompletionVerification.verifiedAt`;
`Connection.lastHiredDate`; `Notification.message`; `Dispute.reason`,
`Dispute.resolution`; `JobCategory.customFields`.
POSSIBLE INTERPRETATIONS: (a) the class diagram is a more complete/later
version of the design and the ER diagram simply omitted these for brevity;
(b) these fields are out of scope and the ER diagram is authoritative.
DECISION REQUIRED: confirm each field should be included before modeling —
this document lists them as candidates (marked "missing from ER diagram")
but does not treat them as settled.

### 7.9 Currency not specified

No field anywhere in either diagram records a currency code/unit for any
monetary field (`budget`, `expectedWage`, `amount`, `platformFee`).
DECISION REQUIRED: confirm whether the platform is single-currency
(and which one) or needs a `currency` column added — not invented here
since neither diagram calls for it.

### 7.10 Score ranges undefined

`RATING.score`, `WORKER.rating`/`HIRING_PARTY.rating`, and `JOB_MATCH.matchScore`
have no defined valid range in either diagram.
DECISION REQUIRED: confirm exact bounds (e.g. is `score` 1–5? is `matchScore`
0.0–1.0 or 0–100?) before writing `CHECK` constraints or picking `NUMERIC`
precision/scale.

### 7.11 `JOB_MATCH` and `CONNECTION` uniqueness per pair

Neither diagram states whether `(jobId, workerId)` on `JOB_MATCH`,
`(workerId, hiringPartyId)` on `CONNECTION`, or `(userId, documentType)` on
`KYC` should be unique (one record per pair) or can legitimately repeat
(e.g. a worker re-matched to the same job over time, or the same document
type resubmitted after rejection).
DECISION REQUIRED: confirm intended uniqueness before adding constraints.

### 7.12 Undrawn FK relationships

`MESSAGE.receiverId`, `RATING.fromUserId`, `RATING.toUserId`, and
`DISPUTE.raisedBy` are all foreign-key-shaped attributes (per their
`FK` annotation in the ER diagram's attribute lists) with **no
corresponding relationship line** drawn in the ER diagram's relationship
section (only `MESSAGE.jobId`/`senderId`, `RATING.jobId`, and
`DISPUTE.jobId` have drawn lines). They are included in this spec
(Section 2, items 17–20) because the attribute-level FK evidence is
unambiguous, but their exact cardinality/nullability was not literally
diagrammed and should be confirmed.

### 7.13 Payment escrowStatus vs status

`PAYMENT` has two separate status-shaped fields with no explanation of how
they differ.
POSSIBLE INTERPRETATIONS: (a) `escrowStatus` tracks the escrow-hold state
(held/released) while `status` tracks the payment transaction state
(pending/completed/failed) — two independent state machines; (b) redundant
overlap.
DECISION REQUIRED: define both fields' distinct value sets and meaning.

### 7.14 `DISPUTE.jobId` nullability is counter-intuitive

CONFLICT (internal to the ER diagram): the relationship `JOB |o--o| DISPUTE`
is drawn as optional on **both** sides, which — per the nullability
derivation rule in Section 2 — implies `DISPUTE.jobId` could be `NULL` (a
dispute not tied to any job). This is unusual: a dispute would normally
always be about a specific job.
POSSIBLE INTERPRETATIONS: (a) the diagram's notation is imprecise and the
intended relationship is `JOB |o--|| DISPUTE` (job optionally has a
dispute, but every dispute belongs to exactly one job — `jobId NOT NULL`);
(b) the diagram is literal and disputes can exist independent of a job.
DECISION REQUIRED: confirm before setting `DISPUTE.jobId`'s nullability —
this document does not silently pick (a) despite it being the more common
real-world pattern.

### 7.15 Mandatory 1:1 is only partially enforceable

`JOB ||--|| PAYMENT` and `JOB ||--|| COMPLETION_VERIFICATION` are drawn as
mandatory on both sides (every job has exactly one payment/verification,
and vice versa). Standard SQL constraints (`NOT NULL` + `UNIQUE` on the
child's FK) only enforce "at most one child per job" and "every child
references a job" — they cannot enforce "every job must have a child row"
without a trigger, deferred constraint, or application-level guarantee
(e.g. creating the `PAYMENT`/`COMPLETION_VERIFICATION` row transactionally
alongside the `JOB` row). Flagged here as an implementation consideration,
not resolved.

### 7.16 `Admin` has no ER representation

CONFLICT: the class diagram defines a full `Admin` class (with `adminId`
and methods `verifyKYC()`, `manageDispute()`, `suspendAccount()`,
`monitorTransactions()`, `manageCategories()`) and draws associations from
it to `User`, `Dispute`, and `JobCategory`. **The ER diagram has no `ADMIN`
entity, no `adminId` field anywhere, and no admin-related relationship at
all.**
POSSIBLE INTERPRETATIONS: (a) Admin is not a database entity — it's simply
`USER.role = 'admin'` with elevated permissions enforced at the application
layer, reusing the existing `USER` table; (b) Admin is a fully separate
table with its own `adminId`, decoupled from `USER` entirely, as the class
diagram's standalone `+String adminId` attribute suggests; (c) Admin
parallels `Worker`/`HiringParty` as a third `USER`-extension table.
DECISION REQUIRED: this is the largest structural gap between the two
diagrams and must be resolved before any admin-related table or model is
created. No admin table is planned or assumed by this document.

---

## Summary

1. **Number of entities**: 15 confirmed in the ER diagram (`USER`, `WORKER`,
   `HIRING_PARTY`, `JOB`, `JOB_CATEGORY`, `JOB_MATCH`, `MESSAGE`, `PAYMENT`,
   `WITHDRAWAL`, `RATING`, `KYC`, `COMPLETION_VERIFICATION`, `CONNECTION`,
   `NOTIFICATION`, `DISPUTE`) + 1 unresolved (`Admin`, class-diagram-only,
   [7.16](#716-admin-has-no-er-representation)).
2. **Number of relationships**: 16 explicitly drawn in the ER diagram + 4
   additional FK relationships implied by entity attributes but not drawn
   as separate lines ([7.12](#712-undrawn-fk-relationships)) = 20 total.
3. **Main tables**: `USER` (with `WORKER`/`HIRING_PARTY` as 1:1 profile
   extensions) and `JOB` are the two hubs everything else hangs off —
   `JOB` alone has 8 direct relationships (category, hiring party, matches,
   messages, payment, completion verification, ratings, dispute).
4. **Important constraints**: shared-PK/FK pattern on `WORKER.userId` /
   `HIRING_PARTY.userId`; mandatory-1:1 `UNIQUE` FKs on `PAYMENT.jobId` and
   `COMPLETION_VERIFICATION.jobId`; recommended-but-unconfirmed uniqueness
   on `USER.phone`, `JOB_CATEGORY.name`, `CONNECTION(workerId, hiringPartyId)`.
5. **Important indexes**: `JOB.hiringPartyId`/`categoryId`/`status`;
   `JOB_MATCH.jobId`/`workerId`; `MESSAGE.jobId`/`senderId`/`receiverId`;
   `NOTIFICATION(userId, isRead)`; `RATING.jobId`/`toUserId`;
   `CONNECTION.workerId`/`hiringPartyId`.
6. **Unresolved decisions** (16 total, all detailed in Section 7): ID
   strategy (UUID vs. string) · phone uniqueness/format · every enum-like
   field's allowed values (largest gap, affects 13 fields) ·
   `USER.kycStatus` vs. `KYC.status` relationship · `skills`/`serviceLocations`
   scalar-vs-array conflict · whether `rating` fields are derived ·
   `bankDetails` structure/security · 12 fields present in only the class
   diagram · missing currency unit · undefined score ranges ·
   `JOB_MATCH`/`CONNECTION`/`KYC` pair-uniqueness · 4 undrawn FK
   relationships · `PAYMENT.escrowStatus` vs. `status` · `DISPUTE.jobId`
   nullability contradiction · partial enforceability of mandatory 1:1s ·
   **`Admin`'s complete absence from the ER diagram** (the biggest one).
