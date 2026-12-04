/* =====================================================================
   Car Rental Database - 01_schema.sql
   Creates the database, all tables and all named constraints.
   Can be run again: it drops and recreates the whole database.
   Target: Microsoft SQL Server (T-SQL)
   ===================================================================== */

USE master;
GO

IF DB_ID(N'CarRentalDB') IS NOT NULL
BEGIN
    ALTER DATABASE CarRentalDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE CarRentalDB;
END
GO

CREATE DATABASE CarRentalDB;
GO

USE CarRentalDB;
GO

/* ---------------------------------------------------------------------
   Lookup tables
   --------------------------------------------------------------------- */

-- Car categories (Economy, SUV, ...). The daily price depends on the category.
CREATE TABLE dbo.CarCategories (
    CategoryId   INT IDENTITY(1,1) NOT NULL,
    Name         NVARCHAR(50)      NOT NULL,
    DailyPrice   DECIMAL(8,2)      NOT NULL,
    CONSTRAINT PK_CarCategories PRIMARY KEY (CategoryId),
    CONSTRAINT UQ_CarCategories_Name UNIQUE (Name),
    CONSTRAINT CK_CarCategories_DailyPrice CHECK (DailyPrice > 0)
);
GO

-- Payment methods (Cash, Card, Bank Transfer).
CREATE TABLE dbo.PaymentMethods (
    MethodId  INT IDENTITY(1,1) NOT NULL,
    Name      NVARCHAR(40)      NOT NULL,
    CONSTRAINT PK_PaymentMethods PRIMARY KEY (MethodId),
    CONSTRAINT UQ_PaymentMethods_Name UNIQUE (Name)
);
GO

/* ---------------------------------------------------------------------
   Main tables
   --------------------------------------------------------------------- */

-- Branches where cars are picked up and returned.
CREATE TABLE dbo.Branches (
    BranchId  INT IDENTITY(1,1) NOT NULL,
    Name      NVARCHAR(80)      NOT NULL,
    City      NVARCHAR(60)      NOT NULL,
    Address   NVARCHAR(120)     NOT NULL,
    Phone     NVARCHAR(20)      NOT NULL,
    IsActive  BIT               NOT NULL CONSTRAINT DF_Branches_IsActive DEFAULT 1,
    CONSTRAINT PK_Branches PRIMARY KEY (BranchId),
    CONSTRAINT UQ_Branches_Name UNIQUE (Name)
);
GO

-- Car models (brand + model name), each belongs to one category.
CREATE TABLE dbo.CarModels (
    ModelId     INT IDENTITY(1,1) NOT NULL,
    Brand       NVARCHAR(40)      NOT NULL,
    ModelName   NVARCHAR(40)      NOT NULL,
    Seats       TINYINT           NOT NULL,
    CategoryId  INT               NOT NULL,
    CONSTRAINT PK_CarModels PRIMARY KEY (ModelId),
    CONSTRAINT FK_CarModels_CarCategories FOREIGN KEY (CategoryId)
        REFERENCES dbo.CarCategories (CategoryId),
    CONSTRAINT UQ_CarModels_Brand_ModelName UNIQUE (Brand, ModelName),
    CONSTRAINT CK_CarModels_Seats CHECK (Seats BETWEEN 2 AND 9)
);
GO

-- Physical cars. Whether a car is "rented right now" is derived from Rentals,
-- so Status only stores Available / Maintenance.
CREATE TABLE dbo.Cars (
    CarId            INT IDENTITY(1,1) NOT NULL,
    LicensePlate     NVARCHAR(15)      NOT NULL,
    ModelId          INT               NOT NULL,
    BranchId         INT               NOT NULL,
    ManufactureYear  SMALLINT          NOT NULL,
    Mileage          INT               NOT NULL CONSTRAINT DF_Cars_Mileage DEFAULT 0,
    Status           NVARCHAR(15)      NOT NULL CONSTRAINT DF_Cars_Status DEFAULT N'Available',
    IsActive         BIT               NOT NULL CONSTRAINT DF_Cars_IsActive DEFAULT 1,
    CONSTRAINT PK_Cars PRIMARY KEY (CarId),
    CONSTRAINT FK_Cars_CarModels FOREIGN KEY (ModelId) REFERENCES dbo.CarModels (ModelId),
    CONSTRAINT FK_Cars_Branches  FOREIGN KEY (BranchId) REFERENCES dbo.Branches (BranchId),
    CONSTRAINT UQ_Cars_LicensePlate UNIQUE (LicensePlate),
    CONSTRAINT CK_Cars_ManufactureYear CHECK (ManufactureYear >= 2000),
    CONSTRAINT CK_Cars_Mileage CHECK (Mileage >= 0),
    CONSTRAINT CK_Cars_Status CHECK (Status IN (N'Available', N'Maintenance'))
);
GO

-- Customers who rent cars.
CREATE TABLE dbo.Customers (
    CustomerId         INT IDENTITY(1,1) NOT NULL,
    FullName           NVARCHAR(100)     NOT NULL,
    Email              NVARCHAR(120)     NOT NULL,
    Phone              NVARCHAR(20)      NOT NULL,
    DrivingLicenseNo   NVARCHAR(30)      NOT NULL,
    LicenseExpiry      DATE              NOT NULL,
    IsActive           BIT               NOT NULL CONSTRAINT DF_Customers_IsActive DEFAULT 1,
    CreatedAt          DATETIME2         NOT NULL CONSTRAINT DF_Customers_CreatedAt DEFAULT SYSDATETIME(),
    CONSTRAINT PK_Customers PRIMARY KEY (CustomerId),
    CONSTRAINT UQ_Customers_Email UNIQUE (Email),
    CONSTRAINT UQ_Customers_DrivingLicenseNo UNIQUE (DrivingLicenseNo),
    CONSTRAINT CK_Customers_Email CHECK (Email LIKE N'%_@_%._%')
);
GO

-- Extras that can be added to a rental (GPS, child seat, ...).
CREATE TABLE dbo.Extras (
    ExtraId     INT IDENTITY(1,1) NOT NULL,
    Name        NVARCHAR(50)      NOT NULL,
    PricePerDay DECIMAL(8,2)      NOT NULL,
    CONSTRAINT PK_Extras PRIMARY KEY (ExtraId),
    CONSTRAINT UQ_Extras_Name UNIQUE (Name),
    CONSTRAINT CK_Extras_PricePerDay CHECK (PricePerDay >= 0)
);
GO

-- A rental: one customer rents one car for a period.
-- DailyPrice is a deliberate snapshot of the category price at booking time,
-- so later price changes do not change old rentals.
CREATE TABLE dbo.Rentals (
    RentalId    INT IDENTITY(1,1) NOT NULL,
    CustomerId  INT               NOT NULL,
    CarId       INT               NOT NULL,
    StartDate   DATE              NOT NULL,
    EndDate     DATE              NOT NULL,
    ReturnDate  DATE              NULL,
    DailyPrice  DECIMAL(8,2)      NOT NULL,
    TotalPrice  DECIMAL(10,2)     NOT NULL,
    LateFee     DECIMAL(10,2)     NOT NULL CONSTRAINT DF_Rentals_LateFee DEFAULT 0,
    Status      NVARCHAR(15)      NOT NULL CONSTRAINT DF_Rentals_Status DEFAULT N'Active',
    CONSTRAINT PK_Rentals PRIMARY KEY (RentalId),
    CONSTRAINT FK_Rentals_Customers FOREIGN KEY (CustomerId) REFERENCES dbo.Customers (CustomerId),
    CONSTRAINT FK_Rentals_Cars      FOREIGN KEY (CarId)      REFERENCES dbo.Cars (CarId),
    CONSTRAINT CK_Rentals_Dates CHECK (EndDate > StartDate),
    CONSTRAINT CK_Rentals_ReturnDate CHECK (ReturnDate IS NULL OR ReturnDate >= StartDate),
    CONSTRAINT CK_Rentals_Prices CHECK (DailyPrice > 0 AND TotalPrice >= 0 AND LateFee >= 0),
    CONSTRAINT CK_Rentals_Status CHECK (Status IN (N'Active', N'Returned', N'Cancelled')),
    -- A rental is Returned if and only if it has a return date.
    CONSTRAINT CK_Rentals_Status_ReturnDate CHECK (
        (Status = N'Returned' AND ReturnDate IS NOT NULL)
        OR (Status <> N'Returned' AND ReturnDate IS NULL)
    )
);
GO

-- Many-to-many junction: which extras were added to which rental.
CREATE TABLE dbo.RentalExtras (
    RentalId  INT NOT NULL,
    ExtraId   INT NOT NULL,
    Quantity  INT NOT NULL CONSTRAINT DF_RentalExtras_Quantity DEFAULT 1,
    CONSTRAINT PK_RentalExtras PRIMARY KEY (RentalId, ExtraId),
    CONSTRAINT FK_RentalExtras_Rentals FOREIGN KEY (RentalId) REFERENCES dbo.Rentals (RentalId),
    CONSTRAINT FK_RentalExtras_Extras  FOREIGN KEY (ExtraId)  REFERENCES dbo.Extras (ExtraId),
    CONSTRAINT CK_RentalExtras_Quantity CHECK (Quantity > 0)
);
GO

-- Payments received for a rental (a rental can be paid in several parts).
CREATE TABLE dbo.Payments (
    PaymentId  INT IDENTITY(1,1) NOT NULL,
    RentalId   INT               NOT NULL,
    MethodId   INT               NOT NULL,
    Amount     DECIMAL(10,2)     NOT NULL,
    PaidAt     DATETIME2         NOT NULL CONSTRAINT DF_Payments_PaidAt DEFAULT SYSDATETIME(),
    CONSTRAINT PK_Payments PRIMARY KEY (PaymentId),
    CONSTRAINT FK_Payments_Rentals        FOREIGN KEY (RentalId) REFERENCES dbo.Rentals (RentalId),
    CONSTRAINT FK_Payments_PaymentMethods FOREIGN KEY (MethodId) REFERENCES dbo.PaymentMethods (MethodId),
    CONSTRAINT CK_Payments_Amount CHECK (Amount > 0)
);
GO

/* ---------------------------------------------------------------------
   Indexes on foreign keys that are used often in joins and in the
   "is the car free for these dates?" check.
   --------------------------------------------------------------------- */
CREATE INDEX IX_Rentals_CarId_Dates ON dbo.Rentals (CarId, StartDate, EndDate);
CREATE INDEX IX_Rentals_CustomerId  ON dbo.Rentals (CustomerId);
CREATE INDEX IX_Payments_RentalId   ON dbo.Payments (RentalId);
CREATE INDEX IX_Cars_BranchId       ON dbo.Cars (BranchId);
GO

PRINT N'01_schema.sql finished: CarRentalDB created with 10 tables.';
GO
