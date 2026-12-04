/* =====================================================================
   Car Rental Database - 03_logic.sql
   Views, CRUD procedures, business procedures, report queries, demo calls.
   Run AFTER 01_schema.sql and 02_seed.sql.
   Requires SQL Server 2016 SP1 or newer (CREATE OR ALTER).

   Error numbers used with THROW:
     50001-50009  customer procedures
     50010-50019  usp_CreateRental
     50020-50029  usp_ReturnCar
     50030-50039  usp_RegisterPayment
   ===================================================================== */

USE CarRentalDB;
GO

/* =====================================================================
   PART 1 - VIEWS
   ===================================================================== */

-- View 1: all rentals that are still open, with the number of days overdue.
CREATE OR ALTER VIEW dbo.vw_ActiveRentals
AS
SELECT  r.RentalId,
        c.FullName                      AS Customer,
        c.Phone                         AS CustomerPhone,
        ca.LicensePlate,
        m.Brand + N' ' + m.ModelName    AS Car,
        b.Name                          AS Branch,
        r.StartDate,
        r.EndDate,
        CASE WHEN r.EndDate < CAST(GETDATE() AS DATE)
             THEN DATEDIFF(DAY, r.EndDate, CAST(GETDATE() AS DATE))
             ELSE 0 END                 AS DaysOverdue
FROM    dbo.Rentals r
        JOIN dbo.Customers  c  ON c.CustomerId = r.CustomerId
        JOIN dbo.Cars       ca ON ca.CarId     = r.CarId
        JOIN dbo.CarModels  m  ON m.ModelId    = ca.ModelId
        JOIN dbo.Branches   b  ON b.BranchId   = ca.BranchId
WHERE   r.Status = N'Active';
GO

-- View 2: cars that can be given to a customer today (active, not in
-- maintenance, and not currently out with a customer).
CREATE OR ALTER VIEW dbo.vw_AvailableCars
AS
SELECT  ca.CarId,
        ca.LicensePlate,
        m.Brand,
        m.ModelName,
        cat.Name        AS Category,
        cat.DailyPrice,
        b.Name          AS Branch
FROM    dbo.Cars ca
        JOIN dbo.CarModels     m   ON m.ModelId     = ca.ModelId
        JOIN dbo.CarCategories cat ON cat.CategoryId = m.CategoryId
        JOIN dbo.Branches      b   ON b.BranchId    = ca.BranchId
WHERE   ca.IsActive = 1
  AND   ca.Status   = N'Available'
  AND   NOT EXISTS (
            SELECT 1
            FROM   dbo.Rentals r
            WHERE  r.CarId     = ca.CarId
              AND  r.Status    = N'Active'
              AND  r.StartDate <= CAST(GETDATE() AS DATE)   -- already picked up, not returned
        );
GO

/* =====================================================================
   PART 2 - CRUD PROCEDURES FOR Customers
   ===================================================================== */

-- CREATE
CREATE OR ALTER PROCEDURE dbo.usp_Customers_Create
    @FullName          NVARCHAR(100),
    @Email             NVARCHAR(120),
    @Phone             NVARCHAR(20),
    @DrivingLicenseNo  NVARCHAR(30),
    @LicenseExpiry     DATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM dbo.Customers WHERE Email = @Email)
        THROW 50001, N'A customer with this email already exists.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Customers WHERE DrivingLicenseNo = @DrivingLicenseNo)
        THROW 50002, N'A customer with this driving license number already exists.', 1;

    IF @LicenseExpiry <= CAST(GETDATE() AS DATE)
        THROW 50003, N'The driving license is expired.', 1;

    INSERT INTO dbo.Customers (FullName, Email, Phone, DrivingLicenseNo, LicenseExpiry)
    VALUES (@FullName, @Email, @Phone, @DrivingLicenseNo, @LicenseExpiry);

    SELECT SCOPE_IDENTITY() AS NewCustomerId;
END
GO

-- READ
CREATE OR ALTER PROCEDURE dbo.usp_Customers_GetById
    @CustomerId INT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Customers WHERE CustomerId = @CustomerId)
        THROW 50004, N'Customer not found.', 1;

    SELECT CustomerId, FullName, Email, Phone, DrivingLicenseNo,
           LicenseExpiry, IsActive, CreatedAt
    FROM   dbo.Customers
    WHERE  CustomerId = @CustomerId;
END
GO

-- UPDATE
CREATE OR ALTER PROCEDURE dbo.usp_Customers_Update
    @CustomerId     INT,
    @FullName       NVARCHAR(100),
    @Email          NVARCHAR(120),
    @Phone          NVARCHAR(20),
    @LicenseExpiry  DATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Customers WHERE CustomerId = @CustomerId)
        THROW 50004, N'Customer not found.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Customers WHERE Email = @Email AND CustomerId <> @CustomerId)
        THROW 50001, N'A customer with this email already exists.', 1;

    UPDATE dbo.Customers
    SET    FullName      = @FullName,
           Email         = @Email,
           Phone         = @Phone,
           LicenseExpiry = @LicenseExpiry
    WHERE  CustomerId    = @CustomerId;

    SELECT @@ROWCOUNT AS RowsUpdated;
END
GO

-- DELETE: a customer with rental history is only deactivated (we must keep the
-- history); a customer without rentals is really deleted.
CREATE OR ALTER PROCEDURE dbo.usp_Customers_Delete
    @CustomerId INT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Customers WHERE CustomerId = @CustomerId)
        THROW 50004, N'Customer not found.', 1;

    IF EXISTS (SELECT 1 FROM dbo.Rentals WHERE CustomerId = @CustomerId)
    BEGIN
        UPDATE dbo.Customers SET IsActive = 0 WHERE CustomerId = @CustomerId;
        SELECT N'Customer has rentals: deactivated, not deleted.' AS Result;
    END
    ELSE
    BEGIN
        DELETE FROM dbo.Customers WHERE CustomerId = @CustomerId;
        SELECT N'Customer deleted.' AS Result;
    END
END
GO

/* =====================================================================
   PART 3 - BUSINESS PROCEDURES (transaction + TRY...CATCH)
   ===================================================================== */

-- UC-01: create a rental. Checks all business rules, calculates the price and
-- saves the rental (and an optional extra) in ONE transaction.
CREATE OR ALTER PROCEDURE dbo.usp_CreateRental
    @CustomerId     INT,
    @CarId          INT,
    @StartDate      DATE,
    @EndDate        DATE,
    @ExtraId        INT = NULL,
    @ExtraQuantity  INT = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Today          DATE = CAST(GETDATE() AS DATE);
    DECLARE @CustIsActive   BIT;
    DECLARE @LicenseExpiry  DATE;
    DECLARE @CarIsActive    BIT;
    DECLARE @CarStatus      NVARCHAR(15);
    DECLARE @DailyPrice     DECIMAL(8,2);
    DECLARE @ExtraPrice     DECIMAL(8,2);
    DECLARE @Days           INT;
    DECLARE @Total          DECIMAL(10,2);
    DECLARE @NewRentalId    INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @EndDate <= @StartDate
            THROW 50010, N'The end date must be after the start date.', 1;

        IF @StartDate < @Today
            THROW 50011, N'The start date cannot be in the past.', 1;

        -- Customer rules
        SELECT @CustIsActive = IsActive, @LicenseExpiry = LicenseExpiry
        FROM   dbo.Customers
        WHERE  CustomerId = @CustomerId;

        IF @CustIsActive IS NULL
            THROW 50012, N'Customer not found.', 1;
        IF @CustIsActive = 0
            THROW 50013, N'The customer is not active.', 1;
        IF @LicenseExpiry < @EndDate
            THROW 50014, N'The driving license expires before the end of the rental.', 1;

        -- Car rules (also reads the daily price from the car category)
        SELECT @CarIsActive = ca.IsActive,
               @CarStatus   = ca.Status,
               @DailyPrice  = cat.DailyPrice
        FROM   dbo.Cars ca
               JOIN dbo.CarModels     m   ON m.ModelId      = ca.ModelId
               JOIN dbo.CarCategories cat ON cat.CategoryId = m.CategoryId
        WHERE  ca.CarId = @CarId;

        IF @CarIsActive IS NULL
            THROW 50015, N'Car not found.', 1;
        IF @CarIsActive = 0 OR @CarStatus <> N'Available'
            THROW 50016, N'The car is not available for rental.', 1;

        -- Overlap rule. A car that is overdue (not returned after its end date)
        -- also blocks new rentals, because it is physically not at the branch.
        IF EXISTS (
            SELECT 1
            FROM   dbo.Rentals WITH (UPDLOCK, HOLDLOCK)
            WHERE  CarId     = @CarId
              AND  Status    = N'Active'
              AND  StartDate < @EndDate
              AND  (EndDate > @StartDate OR EndDate < @Today)
        )
            THROW 50017, N'The car is already booked for the selected dates.', 1;

        -- Optional extra
        IF @ExtraId IS NOT NULL
        BEGIN
            SELECT @ExtraPrice = PricePerDay FROM dbo.Extras WHERE ExtraId = @ExtraId;

            IF @ExtraPrice IS NULL
                THROW 50018, N'Extra not found.', 1;
            IF @ExtraQuantity < 1
                THROW 50019, N'The extra quantity must be at least 1.', 1;
        END

        -- Price = days * daily price + extras
        SET @Days  = DATEDIFF(DAY, @StartDate, @EndDate);
        SET @Total = @Days * @DailyPrice
                     + ISNULL(@ExtraPrice * @ExtraQuantity * @Days, 0);

        INSERT INTO dbo.Rentals (CustomerId, CarId, StartDate, EndDate, DailyPrice, TotalPrice)
        VALUES (@CustomerId, @CarId, @StartDate, @EndDate, @DailyPrice, @Total);

        SET @NewRentalId = SCOPE_IDENTITY();

        IF @ExtraId IS NOT NULL
            INSERT INTO dbo.RentalExtras (RentalId, ExtraId, Quantity)
            VALUES (@NewRentalId, @ExtraId, @ExtraQuantity);

        COMMIT TRANSACTION;

        SELECT @NewRentalId AS RentalId, @Days AS Days, @Total AS TotalPrice;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;   -- send the original error to the caller
    END CATCH
END
GO

-- UC-02: return a car. Calculates the late fee (150% of the daily price for
-- every day after the end date) and closes the rental.
CREATE OR ALTER PROCEDURE dbo.usp_ReturnCar
    @RentalId    INT,
    @ReturnDate  DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @StartDate  DATE;
    DECLARE @EndDate    DATE;
    DECLARE @DailyPrice DECIMAL(8,2);
    DECLARE @Status     NVARCHAR(15);
    DECLARE @LateDays   INT;
    DECLARE @LateFee    DECIMAL(10,2);

    IF @ReturnDate IS NULL
        SET @ReturnDate = CAST(GETDATE() AS DATE);

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @StartDate = StartDate, @EndDate = EndDate,
               @DailyPrice = DailyPrice, @Status = Status
        FROM   dbo.Rentals WITH (UPDLOCK)
        WHERE  RentalId = @RentalId;

        IF @Status IS NULL
            THROW 50020, N'Rental not found.', 1;
        IF @Status <> N'Active'
            THROW 50021, N'Only active rentals can be returned.', 1;
        IF @ReturnDate < @StartDate
            THROW 50022, N'The return date cannot be before the start date.', 1;

        SET @LateDays = CASE WHEN @ReturnDate > @EndDate
                             THEN DATEDIFF(DAY, @EndDate, @ReturnDate)
                             ELSE 0 END;
        SET @LateFee  = @LateDays * @DailyPrice * 1.5;

        UPDATE dbo.Rentals
        SET    ReturnDate = @ReturnDate,
               LateFee    = @LateFee,
               Status     = N'Returned'
        WHERE  RentalId   = @RentalId;

        COMMIT TRANSACTION;

        SELECT @RentalId AS RentalId, @LateDays AS LateDays, @LateFee AS LateFee;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- UC-03: register a payment. A payment can never be bigger than what is
-- still owed for the rental.
CREATE OR ALTER PROCEDURE dbo.usp_RegisterPayment
    @RentalId  INT,
    @MethodId  INT,
    @Amount    DECIMAL(10,2)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @AmountDue  DECIMAL(10,2);
    DECLARE @AlreadyPaid DECIMAL(10,2);
    DECLARE @Status     NVARCHAR(15);

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @AmountDue = TotalPrice + LateFee, @Status = Status
        FROM   dbo.Rentals WITH (UPDLOCK)
        WHERE  RentalId = @RentalId;

        IF @Status IS NULL
            THROW 50030, N'Rental not found.', 1;
        IF @Status = N'Cancelled'
            THROW 50031, N'Payments cannot be registered for a cancelled rental.', 1;
        IF @Amount <= 0
            THROW 50032, N'The payment amount must be greater than zero.', 1;
        IF NOT EXISTS (SELECT 1 FROM dbo.PaymentMethods WHERE MethodId = @MethodId)
            THROW 50033, N'Payment method not found.', 1;

        SELECT @AlreadyPaid = ISNULL(SUM(Amount), 0)
        FROM   dbo.Payments
        WHERE  RentalId = @RentalId;

        IF @AlreadyPaid + @Amount > @AmountDue
            THROW 50034, N'The payment is bigger than the remaining balance.', 1;

        INSERT INTO dbo.Payments (RentalId, MethodId, Amount)
        VALUES (@RentalId, @MethodId, @Amount);

        COMMIT TRANSACTION;

        SELECT @RentalId AS RentalId,
               @AmountDue AS AmountDue,
               @AlreadyPaid + @Amount AS TotalPaid,
               @AmountDue - (@AlreadyPaid + @Amount) AS RemainingBalance;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* =====================================================================
   PART 4 - REPORT QUERIES
   ===================================================================== */

-- REPORT 1
-- Question: Which rentals still have an unpaid balance, and how much?
-- Uses: JOIN + LEFT JOIN (rentals without any payment must still appear),
--       GROUP BY + HAVING.
SELECT  r.RentalId,
        c.FullName                                         AS Customer,
        r.TotalPrice + r.LateFee                           AS AmountDue,
        ISNULL(SUM(p.Amount), 0)                           AS Paid,
        r.TotalPrice + r.LateFee - ISNULL(SUM(p.Amount), 0) AS Balance
FROM    dbo.Rentals r
        JOIN      dbo.Customers c ON c.CustomerId = r.CustomerId
        LEFT JOIN dbo.Payments  p ON p.RentalId   = r.RentalId
WHERE   r.Status <> N'Cancelled'
GROUP BY r.RentalId, c.FullName, r.TotalPrice, r.LateFee
HAVING  r.TotalPrice + r.LateFee - ISNULL(SUM(p.Amount), 0) > 0
ORDER BY Balance DESC;
GO

-- REPORT 2
-- Question: How many rentals and how much revenue does each branch have
--           (only branches with at least 2 rentals)?
-- Uses: JOIN, GROUP BY + HAVING.
SELECT  b.Name                              AS Branch,
        COUNT(*)                            AS Rentals,
        SUM(r.TotalPrice + r.LateFee)       AS Revenue
FROM    dbo.Rentals r
        JOIN dbo.Cars     ca ON ca.CarId    = r.CarId
        JOIN dbo.Branches b  ON b.BranchId  = ca.BranchId
WHERE   r.Status <> N'Cancelled'
GROUP BY b.Name
HAVING  COUNT(*) >= 2
ORDER BY Revenue DESC;
GO

-- REPORT 3
-- Question: Which customers spent more than the average customer?
-- Uses: CTE and a subquery.
WITH CustomerSpending AS (
    SELECT  c.CustomerId,
            c.FullName,
            COUNT(*)                        AS Rentals,
            SUM(r.TotalPrice + r.LateFee)   AS TotalSpent
    FROM    dbo.Customers c
            JOIN dbo.Rentals r ON r.CustomerId = c.CustomerId
    WHERE   r.Status <> N'Cancelled'
    GROUP BY c.CustomerId, c.FullName
)
SELECT  FullName, Rentals, TotalSpent
FROM    CustomerSpending
WHERE   TotalSpent > (SELECT AVG(TotalSpent) FROM CustomerSpending)
ORDER BY TotalSpent DESC;
GO

-- REPORT 4
-- Question: Inside each category, how do the car models rank by number of rentals?
-- Uses: window function RANK() with PARTITION BY.
SELECT  cat.Name                                   AS Category,
        m.Brand + N' ' + m.ModelName               AS Model,
        COUNT(*)                                   AS TimesRented,
        RANK() OVER (PARTITION BY cat.Name
                     ORDER BY COUNT(*) DESC)       AS RankInCategory
FROM    dbo.Rentals r
        JOIN dbo.Cars          ca  ON ca.CarId       = r.CarId
        JOIN dbo.CarModels     m   ON m.ModelId      = ca.ModelId
        JOIN dbo.CarCategories cat ON cat.CategoryId = m.CategoryId
WHERE   r.Status <> N'Cancelled'
GROUP BY cat.Name, m.Brand, m.ModelName
ORDER BY cat.Name, RankInCategory;
GO

-- REPORT 5
-- Question: How many times was each extra rented, including extras that
--           were never rented?
-- Uses: LEFT JOIN through the junction table, GROUP BY.
SELECT  e.Name                          AS Extra,
        COUNT(re.RentalId)              AS TimesRented,
        ISNULL(SUM(re.Quantity), 0)     AS TotalUnits
FROM    dbo.Extras e
        LEFT JOIN dbo.RentalExtras re ON re.ExtraId = e.ExtraId
GROUP BY e.Name
ORDER BY TimesRented DESC, e.Name;
GO

/* =====================================================================
   PART 5 - DEMO CALLS
   ===================================================================== */

PRINT N'--- Views ---';
SELECT * FROM dbo.vw_ActiveRentals ORDER BY DaysOverdue DESC;
SELECT * FROM dbo.vw_AvailableCars ORDER BY Branch, Category;
GO

PRINT N'--- CRUD on Customers ---';
EXEC dbo.usp_Customers_Create
     @FullName = N'Test Customer', @Email = N'test.customer@example.com',
     @Phone = N'+383 44 999 999', @DrivingLicenseNo = N'KS-DL-999999',
     @LicenseExpiry = '2035-01-01';
GO
DECLARE @NewId INT = (SELECT CustomerId FROM dbo.Customers WHERE Email = N'test.customer@example.com');
EXEC dbo.usp_Customers_GetById @CustomerId = @NewId;
EXEC dbo.usp_Customers_Update  @CustomerId = @NewId, @FullName = N'Test Customer Updated',
     @Email = N'test.customer@example.com', @Phone = N'+383 44 888 888', @LicenseExpiry = '2036-01-01';
EXEC dbo.usp_Customers_Delete  @CustomerId = @NewId;   -- no rentals: really deleted
GO

PRINT N'--- Business procedures (success) ---';
DECLARE @Start DATE = DATEADD(DAY, 10, CAST(GETDATE() AS DATE));
DECLARE @End   DATE = DATEADD(DAY, 14, CAST(GETDATE() AS DATE));
EXEC dbo.usp_CreateRental @CustomerId = 5, @CarId = 2, @StartDate = @Start, @EndDate = @End,
                          @ExtraId = 1, @ExtraQuantity = 1;   -- 4 days * 25 + GPS 4 * 5 = 120
GO
EXEC dbo.usp_ReturnCar @RentalId = 10;                            -- overdue rental: late fee is calculated
EXEC dbo.usp_RegisterPayment @RentalId = 10, @MethodId = 2, @Amount = 490.00;   -- pays the rest
GO

PRINT N'--- Business procedures (EXPECTED TO FAIL - errors are caught and printed) ---';
-- 1) Car 1 is already rented by rental 11 for these dates.
BEGIN TRY
    DECLARE @S1 DATE = CAST(GETDATE() AS DATE);
    DECLARE @E1 DATE = DATEADD(DAY, 2, CAST(GETDATE() AS DATE));
    EXEC dbo.usp_CreateRental @CustomerId = 6, @CarId = 1, @StartDate = @S1, @EndDate = @E1;
END TRY
BEGIN CATCH
    PRINT N'Expected error 1: ' + ERROR_MESSAGE();
END CATCH
GO

-- 2) Customer 7 has an expired driving license.
BEGIN TRY
    DECLARE @S2 DATE = DATEADD(DAY, 20, CAST(GETDATE() AS DATE));
    DECLARE @E2 DATE = DATEADD(DAY, 23, CAST(GETDATE() AS DATE));
    EXEC dbo.usp_CreateRental @CustomerId = 7, @CarId = 4, @StartDate = @S2, @EndDate = @E2;
END TRY
BEGIN CATCH
    PRINT N'Expected error 2: ' + ERROR_MESSAGE();
END CATCH
GO

-- 3) Paying more than the remaining balance (rental 12 costs 140).
BEGIN TRY
    EXEC dbo.usp_RegisterPayment @RentalId = 12, @MethodId = 1, @Amount = 999.00;
END TRY
BEGIN CATCH
    PRINT N'Expected error 3: ' + ERROR_MESSAGE();
END CATCH
GO
