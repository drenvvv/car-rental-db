# Car Rental Database

**Student:** Dren Veseli
**Course:** Software Engineering, Cacttus Education 2026–2027
**Project:** Final Project, Phase 1 (project definition and database design)

## About the project

Car Rental is a console application (Java, Phase 2) for a small car rental company with several branches. Rental agents register customers, give cars to customers for a period, record returns with automatic late fees, and register payments. This repository contains the Phase 1 work: the requirements and database design (Word document in `docs/`) and the SQL Server database (scripts in `db/`). The database prevents double bookings, rejects customers with expired licenses, and keeps the full rental and payment history.

## Repository structure

```
car-rental-db/
├── README.md
├── docs/
│   └── Phase1\_Name\_Surname.docx    requirements + database design
└── db/
    ├── 01\_schema.sql                database, tables, constraints
    ├── 02\_seed.sql                  sample data
    └── 03\_logic.sql                 views, procedures, report queries
```

## How to create the database

Requirements: Microsoft SQL Server 2016 SP1 or newer and SQL Server Management Studio (SSMS) or Azure Data Studio. No password or connection string is stored in this repository.

1. Open SSMS and connect to your SQL Server instance (an empty server is fine).
2. Open `db/01\_schema.sql` and click **Execute**. This drops `CarRentalDB` if it exists and creates it again with 10 tables.
3. Open `db/02\_seed.sql` and click **Execute**. This inserts the sample data (run it only once after step 2).
4. Open `db/03\_logic.sql` and click **Execute**. This creates 2 views and the procedures, runs the 5 report queries and ends with demo `EXEC` calls. Three calls are expected to fail; their errors are caught and printed as "Expected error ...".

To start again from zero, just run `01\_schema.sql` again and then the other two scripts.

## Database overview

Tables: `Branches`, `CarCategories`, `CarModels`, `Cars`, `Customers`, `Rentals`, `Extras`, `RentalExtras`, `Payments`, `PaymentMethods`.

All sample data is invented.

